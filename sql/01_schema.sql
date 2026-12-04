CREATE TABLE IF NOT EXISTS cliente (
    cliente_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome TEXT NOT NULL,
    email TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS plano (
    plano_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome TEXT NOT NULL,
    preco NUMERIC(10, 2) NOT NULL,
    CONSTRAINT plano_preco_nao_negativo CHECK (preco >= 0)
);

CREATE TABLE IF NOT EXISTS canal (
    canal_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome TEXT NOT NULL,
    categoria TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS assinatura (
    assinatura_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cliente_id INTEGER NOT NULL REFERENCES cliente (cliente_id) ON DELETE RESTRICT,
    plano_id INTEGER NOT NULL REFERENCES plano (plano_id) ON DELETE RESTRICT,
    inicio_em TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    vence_em TIMESTAMPTZ NOT NULL,
    cancelada_em TIMESTAMPTZ,
    estado TEXT NOT NULL DEFAULT 'aberta',
    CONSTRAINT assinatura_estado_valido
        CHECK (estado IN ('aberta', 'cancelada', 'expirada')),
    CONSTRAINT assinatura_periodo_valido
        CHECK (vence_em > inicio_em),
    CONSTRAINT assinatura_cancelamento_coerente
        CHECK ((estado = 'cancelada') = (cancelada_em IS NOT NULL))
);

CREATE UNIQUE INDEX IF NOT EXISTS assinatura_aberta_por_cliente
    ON assinatura (cliente_id)
    WHERE estado = 'aberta';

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
    plano_id INTEGER REFERENCES plano (plano_id) ON DELETE CASCADE,
    canal_id INTEGER REFERENCES canal (canal_id) ON DELETE CASCADE,
    PRIMARY KEY (plano_id, canal_id)
);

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
