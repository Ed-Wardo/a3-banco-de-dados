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

-- Cria uma assinatura de 5 dias para testar vencimentos próximos.
INSERT INTO assinatura (cliente_id, plano_id, vence_em)
SELECT cl.cliente_id, p.plano_id, CURRENT_TIMESTAMP + INTERVAL '5 days'
FROM cliente AS cl
CROSS JOIN plano AS p
WHERE cl.email = 'ana@example.com'
  AND p.nome = 'Plano Basico';

INSERT INTO plano (nome, preco) VALUES ('Plano Premium', 49.90);

INSERT INTO cliente (nome, email)
VALUES
    ('Carla', 'carla@example.com'),
    ('Diego', 'diego@example.com'),
    ('Elisa', 'elisa@example.com');

INSERT INTO plano (nome, preco)
VALUES ('Plano Essencial', 19.90);

INSERT INTO canal (nome, categoria)
VALUES
    ('Esporte Total', 'Esportes'),
    ('Noticias 24h', 'Noticias'),
    ('Canal Ciencia', 'Documentarios');

INSERT INTO plano_canal (plano_id, canal_id)
SELECT p.plano_id, c.canal_id
FROM plano AS p
CROSS JOIN canal AS c
WHERE p.nome = 'Plano Premium'
  AND c.nome IN ('Esporte Total', 'Noticias 24h');

INSERT INTO assinatura (cliente_id, plano_id, vence_em)
SELECT cl.cliente_id, p.plano_id, CURRENT_TIMESTAMP + INTERVAL '30 days'
FROM (VALUES
    ('carla@example.com', 'Plano Basico'),
    ('diego@example.com', 'Plano Premium'),
    ('elisa@example.com', 'Plano Premium')
) AS dados (email, plano)
JOIN cliente AS cl ON cl.email = dados.email
JOIN plano AS p ON p.nome = dados.plano;

-- Registra a contratação das assinaturas fictícias da carga inicial.
INSERT INTO evento_assinatura (assinatura_id, tipo, ocorrido_em)
SELECT assinatura_id, 'contratacao', inicio_em
FROM assinatura;

COMMIT;
