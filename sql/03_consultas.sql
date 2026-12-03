-- Q01. Conferir os canais liberados para os clientes da base de demonstração.
-- Ana deve ter dois canais. Bruno aparece com canal nulo.
SELECT c.nome AS cliente, v.canal
FROM cliente AS c
LEFT JOIN catalogo_elegivel AS v ON v.cliente_id = c.cliente_id
ORDER BY c.nome, v.canal;
