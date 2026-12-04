BEGIN;

-- Encerra a assinatura vigente e registra o cancelamento na mesma transação.
CREATE OR REPLACE PROCEDURE cancelar_assinatura(p_cliente_id INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $$
DECLARE
    momento TIMESTAMPTZ := statement_timestamp();
    id_assinatura INTEGER;
BEGIN
    UPDATE assinatura
    SET estado = 'cancelada',
        cancelada_em = momento
    WHERE cliente_id = p_cliente_id
      AND estado = 'aberta'
      AND inicio_em <= momento
      AND vence_em > momento
    RETURNING assinatura_id INTO id_assinatura;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cliente % sem assinatura vigente.', p_cliente_id
            USING ERRCODE = 'P1003';
    END IF;

    INSERT INTO evento_assinatura (assinatura_id, tipo, ocorrido_em)
    VALUES (id_assinatura, 'cancelamento', momento);
END;
$$;

-- Garante uma única assinatura aberta e registra a nova contratação.
CREATE OR REPLACE PROCEDURE contratar_plano(
    p_cliente_id INTEGER,
    p_plano_id INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $$
DECLARE
    momento TIMESTAMPTZ;
    id_assinatura INTEGER;
BEGIN
    PERFORM 1
    FROM cliente
    WHERE cliente_id = p_cliente_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cliente % nao encontrado.', p_cliente_id
            USING ERRCODE = 'P1001';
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
        RAISE EXCEPTION 'Cliente % ja tem uma assinatura aberta.', p_cliente_id
            USING ERRCODE = 'P1002';
    END IF;

    INSERT INTO assinatura (cliente_id, plano_id, inicio_em, vence_em)
    VALUES (p_cliente_id, p_plano_id, momento, momento + INTERVAL '30 days')
    RETURNING assinatura_id INTO id_assinatura;

    INSERT INTO evento_assinatura (assinatura_id, tipo, ocorrido_em)
    VALUES (id_assinatura, 'contratacao', momento);
END;
$$;

REVOKE EXECUTE ON PROCEDURE
    public.contratar_plano(INTEGER, INTEGER),
    public.cancelar_assinatura(INTEGER)
FROM PUBLIC;

-- Uma assinatura cancelada não volta a outro estado.
CREATE OR REPLACE FUNCTION impedir_reativacao_assinatura()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.estado = 'cancelada' AND NEW.estado <> 'cancelada' THEN
        RAISE EXCEPTION 'Uma assinatura cancelada nao pode mudar de estado.'
            USING ERRCODE = 'P1004';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER impedir_reativacao_assinatura
BEFORE UPDATE OF estado ON assinatura
FOR EACH ROW
EXECUTE FUNCTION impedir_reativacao_assinatura();

-- O cancelamento precisa ocorrer entre o início e o vencimento da assinatura.
CREATE OR REPLACE FUNCTION validar_data_cancelamento_assinatura()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.cancelada_em < NEW.inicio_em OR NEW.cancelada_em >= NEW.vence_em THEN
        RAISE EXCEPTION 'A data de cancelamento deve estar dentro da vigencia da assinatura.'
            USING ERRCODE = '23514',
                  CONSTRAINT = 'ck_assinatura_cancelamento_na_vigencia';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER validar_data_cancelamento_assinatura
BEFORE INSERT OR UPDATE OF inicio_em, vence_em, cancelada_em ON assinatura
FOR EACH ROW
EXECUTE FUNCTION validar_data_cancelamento_assinatura();

COMMIT;

