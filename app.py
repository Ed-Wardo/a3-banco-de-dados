from getpass import getpass
from os import getenv

import psycopg


def executar_menu(conexao, cliente_id):
    while True:
        print("\n1 - Listar canais")
        print("2 - Contratar plano")
        print("3 - Cancelar assinatura")
        print("0 - Sair")
        opcao = input("Escolhe uma opção: ").strip()

        try:
            if opcao == "1":
                canais = conexao.execute(
                    """
                    SELECT canal, categoria
                    FROM catalogo_elegivel
                    WHERE cliente_id = %s
                    ORDER BY canal
                    """,
                    (cliente_id,),
                ).fetchall()
                conexao.commit()

                if canais:
                    for canal, categoria in canais:
                        print(f"{canal} | {categoria}")
                else:
                    print("Nenhum canal liberado.")

            elif opcao == "2":
                planos = conexao.execute(
                    "SELECT plano_id, nome, preco FROM plano ORDER BY plano_id"
                ).fetchall()
                conexao.commit()

                for plano_id, nome, preco in planos:
                    print(f"{plano_id} - {nome} | R$ {preco:.2f}")

                plano_id = int(input("ID do plano: "))
                conexao.execute(
                    "CALL contratar_plano(%s, %s)", (cliente_id, plano_id)
                )
                conexao.commit()
                print("Plano contratado.")

            elif opcao == "3":
                conexao.execute("CALL cancelar_assinatura(%s)", (cliente_id,))
                conexao.commit()
                print("Assinatura cancelada.")

            elif opcao == "0":
                return

            else:
                print("Opção inválida.")

        except ValueError:
            print("Digita um ID numérico.")
        except psycopg.Error as erro:
            conexao.rollback()
            print(erro.diag.message_primary or str(erro))


def main():
    email = input("E-mail do cliente: ").strip()
    senha = getenv("PGPASSWORD") or getpass("Senha do banco: ")

    try:
        with psycopg.connect(
            host=getenv("PGHOST", "127.0.0.1"),
            port=getenv("PGPORT", "5433"),
            dbname=getenv("PGDATABASE", "a3_iptv"),
            user=getenv("PGUSER", "a3_app"),
            password=senha,
        ) as conexao:
            clientes = conexao.execute(
                "SELECT cliente_id, nome FROM cliente WHERE email = %s LIMIT 2",
                (email,),
            ).fetchall()
            conexao.commit()

            if len(clientes) != 1:
                print("O e-mail precisa identificar um único cliente.")
                return

            cliente_id, nome = clientes[0]
            print(f"Cliente selecionado: {nome}")
            executar_menu(conexao, cliente_id)

    except psycopg.Error as erro:
        print(f"Erro de banco: {erro.diag.message_primary or erro}")


if __name__ == "__main__":
    main()
