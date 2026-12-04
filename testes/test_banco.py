import re
import unittest
from datetime import timedelta
from pathlib import Path

import psycopg
from psycopg import errors


class BancoTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        arquivo = Path(__file__).resolve().parents[1] / "sql" / "03_consultas.sql"
        partes = re.split(r"^-- (Q\d{2})\.[^\n]*\n", arquivo.read_text(encoding="utf-8"), flags=re.MULTILINE)
        identificadores = partes[1::2]
        if identificadores != [f"Q{numero:02}" for numero in range(1, 11)]:
            raise AssertionError("Esperava encontrar as consultas Q01 a Q10 em sql/03_consultas.sql.")
        cls.consultas = dict(zip(identificadores, partes[2::2]))

    def setUp(self):
        self.db = psycopg.connect()
        self.addCleanup(self.db.close)
        self.ana = self.valor("SELECT cliente_id FROM cliente WHERE email = 'ana@example.com'")
        self.bruno = self.valor("SELECT cliente_id FROM cliente WHERE email = 'bruno@example.com'")
        self.premium = self.valor("SELECT plano_id FROM plano WHERE nome = 'Plano Premium'")

    def linhas(self, sql, parametros=()):
        return self.db.execute(sql, parametros).fetchall()

    def valor(self, sql, parametros=()):
        return self.linhas(sql, parametros)[0][0]

    def contratar_bruno(self):
        self.db.execute("CALL contratar_plano(%s, %s)", (self.bruno, self.premium))

    def cancelar_bruno(self):
        self.db.execute("CALL cancelar_assinatura(%s)", (self.bruno,))

    def historico_bruno(self):
        return self.linhas(
            """
            SELECT e.tipo, e.ocorrido_em
            FROM evento_assinatura AS e
            JOIN assinatura AS a USING (assinatura_id)
            WHERE a.cliente_id = %s
            ORDER BY e.evento_id
            """,
            (self.bruno,),
        )

    def test_constraint_periodo(self):
        with self.assertRaises(errors.CheckViolation) as erro:
            self.db.execute(
                """
                INSERT INTO assinatura (cliente_id, plano_id, inicio_em, vence_em)
                VALUES (%s, %s, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
                """,
                (self.bruno, self.premium),
            )
        self.assertEqual(erro.exception.diag.constraint_name, "ck_assinatura_periodo_valido")

    def test_constraint_uma_assinatura_aberta(self):
        with self.assertRaises(errors.UniqueViolation) as erro:
            self.db.execute(
                """
                INSERT INTO assinatura (cliente_id, plano_id, vence_em)
                VALUES (%s, %s, CURRENT_TIMESTAMP + INTERVAL '1 day')
                """,
                (self.ana, self.premium),
            )
        self.assertEqual(erro.exception.diag.constraint_name, "uk_assinatura_aberta_por_cliente")

    def test_constraint_evento_duplicado(self):
        with self.assertRaises(errors.UniqueViolation) as erro:
            self.db.execute(
                """
                INSERT INTO evento_assinatura (assinatura_id, tipo, ocorrido_em)
                SELECT assinatura_id, tipo, ocorrido_em
                FROM evento_assinatura
                ORDER BY evento_id LIMIT 1
                """
            )
        self.assertEqual(erro.exception.diag.constraint_name, "uk_evento_assinatura_tipo")

    def test_contratacao_e_cancelamento_com_role_do_app(self):
        self.db.execute("SET LOCAL ROLE a3_app")
        self.assertEqual(self.catalogo_bruno(), [])
        self.contratar_bruno()
        self.assertEqual(self.catalogo_bruno(), [("Esporte Total",), ("Noticias 24h",)])
        self.cancelar_bruno()
        self.assertEqual(self.catalogo_bruno(), [])
        self.db.execute("RESET ROLE")

        estado, inicio, cancelamento = self.linhas(
            "SELECT estado, inicio_em, cancelada_em FROM assinatura WHERE cliente_id = %s",
            (self.bruno,),
        )[0]
        self.assertEqual(estado, "cancelada")
        self.assertEqual(self.historico_bruno(), [("contratacao", inicio), ("cancelamento", cancelamento)])

    def catalogo_bruno(self):
        return self.linhas(
            "SELECT canal FROM catalogo_elegivel WHERE cliente_id = %s ORDER BY canal",
            (self.bruno,),
        )

    def test_contratar_cliente_inexistente(self):
        with self.assertRaisesRegex(psycopg.DatabaseError, "Cliente -1 nao encontrado") as erro:
            self.db.execute("CALL contratar_plano(%s, %s)", (-1, self.premium))
        self.assertEqual(erro.exception.sqlstate, "P1001")

    def test_contratar_com_assinatura_aberta(self):
        with self.assertRaisesRegex(psycopg.DatabaseError, "ja tem uma assinatura aberta") as erro:
            self.db.execute("CALL contratar_plano(%s, %s)", (self.ana, self.premium))
        self.assertEqual(erro.exception.sqlstate, "P1002")

    def test_cancelar_sem_assinatura_vigente(self):
        with self.assertRaisesRegex(psycopg.DatabaseError, "sem assinatura vigente") as erro:
            self.cancelar_bruno()
        self.assertEqual(erro.exception.sqlstate, "P1003")

    def test_trigger_impede_reativacao(self):
        self.contratar_bruno()
        self.cancelar_bruno()
        with self.assertRaisesRegex(psycopg.DatabaseError, "assinatura cancelada nao pode mudar") as erro:
            self.db.execute(
                "UPDATE assinatura SET estado = 'aberta', cancelada_em = NULL WHERE cliente_id = %s",
                (self.bruno,),
            )
        self.assertEqual(erro.exception.sqlstate, "P1004")

    def inserir_cancelamento(self, deslocamento):
        return self.valor(
            """
            INSERT INTO assinatura (cliente_id, plano_id, inicio_em, vence_em, cancelada_em, estado)
            VALUES (%s, %s, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP + INTERVAL '1 day',
                    CURRENT_TIMESTAMP + %s::interval, 'cancelada')
            RETURNING cancelada_em
            """,
            (self.bruno, self.premium, deslocamento),
        )

    def test_trigger_rejeita_insert_de_cancelamento_fora_da_vigencia(self):
        for deslocamento in ("-1 second", "1 day"):
            with self.subTest(deslocamento=deslocamento):
                with self.assertRaises(errors.CheckViolation) as erro, self.db.transaction():
                    self.inserir_cancelamento(deslocamento)
                self.assertEqual(erro.exception.diag.constraint_name, "ck_assinatura_cancelamento_na_vigencia")

    def test_trigger_aceita_insert_de_cancelamento_no_inicio_da_vigencia(self):
        inicio = self.valor("SELECT CURRENT_TIMESTAMP")
        self.assertEqual(self.inserir_cancelamento("0 seconds"), inicio)

    def test_trigger_rejeita_update_de_cancelamento_fora_da_vigencia(self):
        self.inserir_cancelamento("0 seconds")
        with self.assertRaises(errors.CheckViolation) as erro:
            self.db.execute(
                "UPDATE assinatura SET cancelada_em = vence_em WHERE cliente_id = %s",
                (self.bruno,),
            )
        self.assertEqual(erro.exception.diag.constraint_name, "ck_assinatura_cancelamento_na_vigencia")

    def test_rollback_remove_assinatura_e_evento(self):
        with self.db.transaction(force_rollback=True):
            self.contratar_bruno()
            self.assertEqual(len(self.historico_bruno()), 1)
        self.assertEqual(self.catalogo_bruno(), [])
        self.assertEqual(self.historico_bruno(), [])
        self.assertEqual(self.valor("SELECT count(*) FROM assinatura WHERE cliente_id = %s", (self.bruno,)), 0)

    def test_role_do_app_sem_escrita_direta(self):
        self.db.execute("SET LOCAL ROLE a3_app")
        with self.assertRaises(errors.InsufficientPrivilege):
            self.db.execute("UPDATE assinatura SET estado = 'expirada' WHERE cliente_id = %s", (self.ana,))

    def test_q01_catalogo_por_cliente(self):
        self.assertEqual(self.linhas(self.consultas["Q01"]), [
            ("Ana", "Arena Esporte"), ("Ana", "Canal Horizonte"), ("Bruno", None),
            ("Carla", "Arena Esporte"), ("Carla", "Canal Horizonte"),
            ("Diego", "Esporte Total"), ("Diego", "Noticias 24h"),
            ("Elisa", "Esporte Total"), ("Elisa", "Noticias 24h"),
        ])

    def test_q02_canais_por_plano(self):
        self.assertEqual(self.linhas(self.consultas["Q02"]), [
            ("Plano Basico", "Arena Esporte"), ("Plano Basico", "Canal Horizonte"),
            ("Plano Essencial", None),
            ("Plano Premium", "Esporte Total"), ("Plano Premium", "Noticias 24h"),
        ])

    def test_q03_assinantes_por_plano(self):
        self.assertEqual(self.linhas(self.consultas["Q03"]), [
            ("Plano Basico", 2), ("Plano Essencial", 0), ("Plano Premium", 2),
        ])

    def test_q04_total_por_categoria(self):
        self.assertEqual(self.linhas(self.consultas["Q04"]), [
            ("Documentarios", 1), ("Esportes", 2), ("Noticias", 2),
        ])

    def test_q05_ranking_com_empate(self):
        self.assertEqual(self.linhas(self.consultas["Q05"]), [
            ("Plano Basico", 2, 1), ("Plano Premium", 2, 1), ("Plano Essencial", 0, 2),
        ])

    def test_q06_contratacoes_mensais(self):
        mes_atual = self.valor("SELECT CURRENT_DATE").replace(day=1)
        mes_anterior = (mes_atual - timedelta(days=1)).replace(day=1)
        dois_meses_atras = mes_anterior - timedelta(days=1)
        self.assertEqual(self.linhas(self.consultas["Q06"]), [
            (dois_meses_atras.strftime("%Y-%m"), 0, None),
            (mes_anterior.strftime("%Y-%m"), 0, 0),
            (mes_atual.strftime("%Y-%m"), 4, 4),
        ])

    def test_q07_vencimentos_proximos(self):
        vencimento = self.valor("SELECT vence_em FROM assinatura WHERE cliente_id = %s", (self.ana,))
        self.assertEqual(self.linhas(self.consultas["Q07"]), [("Ana", "Plano Basico", vencimento)])

    def test_q08_cancelamentos_recentes(self):
        self.assertEqual(self.linhas(self.consultas["Q08"]), [])
        self.contratar_bruno()
        self.cancelar_bruno()
        cancelamento = self.valor("SELECT cancelada_em FROM assinatura WHERE cliente_id = %s", (self.bruno,))
        self.assertEqual(self.linhas(self.consultas["Q08"]), [("Bruno", "Plano Premium", cancelamento)])

    def test_q09_clientes_sem_assinatura_vigente(self):
        self.assertEqual(self.linhas(self.consultas["Q09"]), [("Bruno",)])

    def test_q10_canais_sem_plano(self):
        self.assertEqual(self.linhas(self.consultas["Q10"]), [("Canal Ciencia", "Documentarios")])
