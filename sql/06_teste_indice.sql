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