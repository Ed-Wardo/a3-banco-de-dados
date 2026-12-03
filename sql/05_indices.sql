CREATE INDEX IF NOT EXISTS assinatura_cliente_id_idx
    ON assinatura (cliente_id);

CREATE INDEX IF NOT EXISTS assinatura_plano_id_idx
    ON assinatura (plano_id);

CREATE INDEX IF NOT EXISTS plano_canal_canal_id_idx
    ON plano_canal (canal_id);
