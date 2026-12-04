BEGIN;

CREATE TABLE IF NOT EXISTS cliente (
    cliente_id INTEGER GENERATED ALWAYS AS IDENTITY,
    nome TEXT NOT NULL,
    email TEXT NOT NULL,
    CONSTRAINT pk_cliente PRIMARY KEY (cliente_id)
);

CREATE TABLE IF NOT EXISTS plano (
    plano_id INTEGER GENERATED ALWAYS AS IDENTITY,
    nome TEXT NOT NULL,
    preco NUMERIC(10, 2) NOT NULL,
    CONSTRAINT pk_plano PRIMARY KEY (plano_id),
    CONSTRAINT ck_plano_preco_nao_negativo CHECK (preco >= 0)
);

CREATE TABLE IF NOT EXISTS canal (
    canal_id INTEGER GENERATED ALWAYS AS IDENTITY,
    nome TEXT NOT NULL,
    categoria TEXT NOT NULL,
    CONSTRAINT pk_canal PRIMARY KEY (canal_id)
);

CREATE TABLE IF NOT EXISTS assinatura (
    assinatura_id INTEGER GENERATED ALWAYS AS IDENTITY,
    cliente_id INTEGER NOT NULL,
    plano_id INTEGER NOT NULL,
    inicio_em TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    vence_em TIMESTAMPTZ NOT NULL,
    cancelada_em TIMESTAMPTZ,
    estado TEXT NOT NULL DEFAULT 'aberta',
    CONSTRAINT pk_assinatura PRIMARY KEY (assinatura_id),
    CONSTRAINT fk_assinatura_cliente FOREIGN KEY (cliente_id)
        REFERENCES cliente (cliente_id) ON DELETE RESTRICT,
    CONSTRAINT fk_assinatura_plano FOREIGN KEY (plano_id)
        REFERENCES plano (plano_id) ON DELETE RESTRICT,
    CONSTRAINT ck_assinatura_estado_valido
        CHECK (estado IN ('aberta', 'cancelada', 'expirada')),
    CONSTRAINT ck_assinatura_periodo_valido
        CHECK (vence_em > inicio_em),
    CONSTRAINT ck_assinatura_cancelamento_coerente
        CHECK ((estado = 'cancelada') = (cancelada_em IS NOT NULL))
);

CREATE TABLE IF NOT EXISTS evento_assinatura (
    evento_id INTEGER GENERATED ALWAYS AS IDENTITY,
    assinatura_id INTEGER NOT NULL,
    tipo TEXT NOT NULL,
    ocorrido_em TIMESTAMPTZ NOT NULL,
    CONSTRAINT pk_evento_assinatura PRIMARY KEY (evento_id),
    CONSTRAINT fk_evento_assinatura_assinatura FOREIGN KEY (assinatura_id)
        REFERENCES assinatura (assinatura_id) ON DELETE RESTRICT,
    CONSTRAINT uk_evento_assinatura_tipo UNIQUE (assinatura_id, tipo),
    CONSTRAINT ck_evento_assinatura_tipo CHECK (tipo IN ('contratacao', 'cancelamento'))
);

CREATE TABLE IF NOT EXISTS plano_canal (
    plano_id INTEGER,
    canal_id INTEGER,
    CONSTRAINT pk_plano_canal PRIMARY KEY (plano_id, canal_id),
    CONSTRAINT fk_plano_canal_plano FOREIGN KEY (plano_id)
        REFERENCES plano (plano_id) ON DELETE CASCADE,
    CONSTRAINT fk_plano_canal_canal FOREIGN KEY (canal_id)
        REFERENCES canal (canal_id) ON DELETE CASCADE
);

-- Atualiza os nomes quando o esquema é reaplicado a uma instalação anterior.
DO $$
DECLARE
    ajuste RECORD;
BEGIN
    FOR ajuste IN
        SELECT *
        FROM (VALUES
            ('cliente', 'cliente_pkey', 'pk_cliente'),
            ('plano', 'plano_pkey', 'pk_plano'),
            ('plano', 'plano_preco_nao_negativo', 'ck_plano_preco_nao_negativo'),
            ('canal', 'canal_pkey', 'pk_canal'),
            ('assinatura', 'assinatura_pkey', 'pk_assinatura'),
            ('assinatura', 'assinatura_cliente_id_fkey', 'fk_assinatura_cliente'),
            ('assinatura', 'assinatura_plano_id_fkey', 'fk_assinatura_plano'),
            ('assinatura', 'assinatura_estado_valido', 'ck_assinatura_estado_valido'),
            ('assinatura', 'assinatura_periodo_valido', 'ck_assinatura_periodo_valido'),
            ('assinatura', 'assinatura_cancelamento_coerente', 'ck_assinatura_cancelamento_coerente'),
            ('plano_canal', 'plano_canal_pkey', 'pk_plano_canal'),
            ('plano_canal', 'plano_canal_plano_id_fkey', 'fk_plano_canal_plano'),
            ('plano_canal', 'plano_canal_canal_id_fkey', 'fk_plano_canal_canal')
        ) AS nomes(tabela, anterior, atual)
        JOIN pg_constraint AS restricao
            ON restricao.conname = nomes.anterior
           AND restricao.conrelid = to_regclass(format('public.%I', nomes.tabela))
    LOOP
        EXECUTE format(
            'ALTER TABLE public.%I RENAME CONSTRAINT %I TO %I',
            ajuste.tabela, ajuste.anterior, ajuste.atual
        );
    END LOOP;
END;
$$;

ALTER INDEX IF EXISTS public.assinatura_aberta_por_cliente
    RENAME TO uk_assinatura_aberta_por_cliente;

CREATE UNIQUE INDEX IF NOT EXISTS uk_assinatura_aberta_por_cliente
    ON assinatura (cliente_id)
    WHERE estado = 'aberta';

CREATE OR REPLACE VIEW catalogo_elegivel AS
SELECT
    a.cliente_id,
    c.canal_id,
    c.nome AS canal,
    c.categoria
FROM assinatura AS a
JOIN plano_canal AS pc ON pc.plano_id = a.plano_id
JOIN canal AS c ON c.canal_id = pc.canal_id
WHERE a.estado = 'aberta'
  AND a.inicio_em <= statement_timestamp()
  AND a.vence_em > statement_timestamp();

COMMIT;
