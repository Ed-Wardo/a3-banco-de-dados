BEGIN;

INSERT INTO cliente (nome, email)
VALUES
    ('Ana', 'ana@example.com'),
    ('Bruno', 'bruno@example.com');

INSERT INTO plano (nome, preco)
VALUES ('Plano Basico', 29.90);

INSERT INTO canal (nome, categoria)
VALUES
    ('Canal Horizonte', 'Noticias'),
    ('Arena Esporte', 'Esportes');

-- Vincula os dois canais ao Plano Basico.
INSERT INTO plano_canal (plano_id, canal_id)
SELECT p.plano_id, c.canal_id
FROM plano AS p
CROSS JOIN canal AS c
WHERE p.nome = 'Plano Basico'
  AND c.nome IN ('Canal Horizonte', 'Arena Esporte');

-- Cria uma assinatura de 30 dias somente para a Ana.
INSERT INTO assinatura (cliente_id, plano_id, vence_em)
SELECT cl.cliente_id, p.plano_id, CURRENT_TIMESTAMP + INTERVAL '30 days'
FROM cliente AS cl
CROSS JOIN plano AS p
WHERE cl.email = 'ana@example.com'
  AND p.nome = 'Plano Basico';

COMMIT;
