CREATE OR REPLACE PROCEDURE cancelar_assinatura(p_cliente_id INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    momento TIMESTAMPTZ := statement_timestamp();
BEGIN
    UPDATE assinatura
    SET estado = 'cancelada',
        cancelada_em = momento
    WHERE cliente_id = p_cliente_id
      AND estado = 'aberta'
      AND inicio_em <= momento
      AND vence_em > momento;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cliente % sem assinatura vigente.', p_cliente_id;
    END IF;
END;
$$;

CREATE OR REPLACE PROCEDURE contratar_plano(
    p_cliente_id INTEGER,
    p_plano_id INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    momento TIMESTAMPTZ;
BEGIN
    PERFORM 1
    FROM cliente
    WHERE cliente_id = p_cliente_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cliente % nao encontrado.', p_cliente_id;
    END IF;

    momento := clock_timestamp();

    UPDATE assinatura
    SET estado = 'expirada'
    WHERE cliente_id = p_cliente_id
      AND estado = 'aberta'
      AND vence_em <= momento;

    IF EXISTS (
        SELECT 1
        FROM assinatura
        WHERE cliente_id = p_cliente_id
          AND estado = 'aberta'
    ) THEN
        RAISE EXCEPTION 'Cliente % ja tem uma assinatura aberta.', p_cliente_id;
    END IF;

    INSERT INTO assinatura (cliente_id, plano_id, inicio_em, vence_em)
    VALUES (p_cliente_id, p_plano_id, momento, momento + INTERVAL '30 days');
END;
$$;

CREATE OR REPLACE FUNCTION impedir_reativacao_assinatura()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.estado = 'cancelada' AND NEW.estado <> 'cancelada' THEN
        RAISE EXCEPTION 'Uma assinatura cancelada nao pode mudar de estado.';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER impedir_reativacao_assinatura
BEFORE UPDATE OF estado ON assinatura
FOR EACH ROW
EXECUTE FUNCTION impedir_reativacao_assinatura();

