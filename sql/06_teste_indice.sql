CREATE TEMP TABLE assinatura_teste AS
SELECT
    n AS assinatura_id,
    ((n - 1) % 5000) + 1 AS cliente_id
FROM generate_series(1, 50000) AS numeros(n);

ANALYZE assinatura_teste;

\echo ANTES DO INDICE
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM assinatura_teste WHERE cliente_id = 2;

CREATE INDEX ON assinatura_teste (cliente_id);

\echo DEPOIS DO INDICE
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM assinatura_teste WHERE cliente_id = 2;

\echo ASSINATURAS POR PLANO - ANTES
CREATE TEMP TABLE assinatura_plano_teste AS
SELECT
    n AS assinatura_id,
    ((n - 1) % 500) + 1 AS plano_id
FROM generate_series(1, 50000) AS numeros(n);

ANALYZE assinatura_plano_teste;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM assinatura_plano_teste WHERE plano_id = 2;

CREATE INDEX ON assinatura_plano_teste (plano_id);

\echo ASSINATURAS POR PLANO - DEPOIS
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM assinatura_plano_teste WHERE plano_id = 2;

\echo PLANOS POR CANAL - ANTES
CREATE TEMP TABLE plano_canal_teste AS
SELECT
    ((n - 1) / 500) + 1 AS plano_id,
    ((n - 1) % 500) + 1 AS canal_id
FROM generate_series(1, 50000) AS numeros(n);

ALTER TABLE plano_canal_teste ADD PRIMARY KEY (plano_id, canal_id);

ANALYZE plano_canal_teste;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM plano_canal_teste WHERE canal_id = 2;

CREATE INDEX ON plano_canal_teste (canal_id);

\echo PLANOS POR CANAL - DEPOIS
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM plano_canal_teste WHERE canal_id = 2;
