-- Q01. Conferir os canais liberados para os clientes da base de demonstração.
-- Ana deve ter dois canais. Bruno aparece com canal nulo.
SELECT c.nome AS cliente, v.canal
FROM cliente AS c
LEFT JOIN catalogo_elegivel AS v ON v.cliente_id = c.cliente_id
ORDER BY c.nome, v.canal;

-- Q02. Listar os canais de cada plano.
SELECT p.nome AS plano, c.nome AS canal
FROM plano AS p
LEFT JOIN plano_canal AS pc ON pc.plano_id = p.plano_id
LEFT JOIN canal AS c ON c.canal_id = pc.canal_id
ORDER BY p.nome, c.nome;

-- Q03. Contar assinantes vigentes por plano, incluindo planos com zero.
SELECT
    p.nome AS plano,
    COUNT(a.assinatura_id) AS assinantes_vigentes
FROM plano AS p
LEFT JOIN assinatura AS a
    ON a.plano_id = p.plano_id
    AND a.estado = 'aberta'
    AND a.inicio_em <= statement_timestamp()
    AND a.vence_em > statement_timestamp()
GROUP BY p.plano_id, p.nome
ORDER BY p.nome;

-- Q04. Contar canais por categoria.
SELECT categoria, COUNT(*) AS total_canais
FROM canal
GROUP BY categoria
ORDER BY categoria;

-- Q05. Classificar os planos por total de assinantes vigentes.
SELECT
    p.nome AS plano,
    COUNT(a.assinatura_id) AS assinantes_vigentes,
    DENSE_RANK() OVER (
        ORDER BY COUNT(a.assinatura_id) DESC
    ) AS posicao
FROM plano AS p
LEFT JOIN assinatura AS a
    ON a.plano_id = p.plano_id
    AND a.estado = 'aberta'
    AND a.inicio_em <= statement_timestamp()
    AND a.vence_em > statement_timestamp()
GROUP BY p.plano_id, p.nome
ORDER BY posicao, p.nome;

-- Q06. Mostrar contratações mensais e a diferença para o mês anterior.
WITH meses AS (
    SELECT mes::date
    FROM generate_series(
        date_trunc('month', CURRENT_DATE::timestamp) - INTERVAL '2 months',
        date_trunc('month', CURRENT_DATE::timestamp),
        INTERVAL '1 month'
    ) AS serie(mes)
),
totais AS (
    SELECT
        m.mes,
        COUNT(a.assinatura_id) AS contratacoes
    FROM meses AS m
    LEFT JOIN assinatura AS a
        ON a.inicio_em >= m.mes
        AND a.inicio_em < m.mes + INTERVAL '1 month'
    GROUP BY m.mes
)
SELECT
    TO_CHAR(mes, 'YYYY-MM') AS mes,
    contratacoes,
    contratacoes - LAG(contratacoes) OVER (ORDER BY mes) AS variacao
FROM totais
ORDER BY mes;

-- Q07. Listar assinaturas vigentes que vencem nos próximos 7 dias.
SELECT
    c.nome AS cliente,
    p.nome AS plano,
    a.vence_em
FROM assinatura AS a
JOIN cliente AS c ON c.cliente_id = a.cliente_id
JOIN plano AS p ON p.plano_id = a.plano_id
WHERE a.estado = 'aberta'
  AND a.inicio_em <= statement_timestamp()
  AND a.vence_em > statement_timestamp()
  AND a.vence_em <= statement_timestamp() + INTERVAL '7 days'
ORDER BY a.vence_em, c.nome;

-- Q08. Listar cancelamentos dos últimos 30 dias.
SELECT
    c.nome AS cliente,
    p.nome AS plano,
    a.cancelada_em
FROM assinatura AS a
JOIN cliente AS c ON c.cliente_id = a.cliente_id
JOIN plano AS p ON p.plano_id = a.plano_id
WHERE a.estado = 'cancelada'
  AND a.cancelada_em >= statement_timestamp() - INTERVAL '30 days'
  AND a.cancelada_em <= statement_timestamp()
ORDER BY a.cancelada_em DESC, c.nome;

-- Q09. Listar clientes sem assinatura vigente.
SELECT c.nome AS cliente
FROM cliente AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM assinatura AS a
    WHERE a.cliente_id = c.cliente_id
      AND a.estado = 'aberta'
      AND a.inicio_em <= statement_timestamp()
      AND a.vence_em > statement_timestamp()
)
ORDER BY c.nome;

-- Q10. Listar canais que não pertencem a nenhum plano.
SELECT c.nome AS canal, c.categoria
FROM canal AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM plano_canal AS pc
    WHERE pc.canal_id = c.canal_id
)
ORDER BY c.nome;
