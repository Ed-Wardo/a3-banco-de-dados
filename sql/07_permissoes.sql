BEGIN;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'a3_app') THEN
        CREATE ROLE a3_app LOGIN;
    END IF;
END;
$$;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;

GRANT CONNECT ON DATABASE a3_iptv TO a3_app;
GRANT USAGE ON SCHEMA public TO a3_app;
GRANT SELECT ON public.cliente, public.plano, public.catalogo_elegivel TO a3_app;

ALTER PROCEDURE public.contratar_plano(INTEGER, INTEGER)
    SECURITY DEFINER;
ALTER PROCEDURE public.contratar_plano(INTEGER, INTEGER)
    SET search_path TO pg_catalog, public, pg_temp;

ALTER PROCEDURE public.cancelar_assinatura(INTEGER)
    SECURITY DEFINER;
ALTER PROCEDURE public.cancelar_assinatura(INTEGER)
    SET search_path TO pg_catalog, public, pg_temp;

REVOKE EXECUTE ON PROCEDURE
    public.contratar_plano(INTEGER, INTEGER),
    public.cancelar_assinatura(INTEGER)
FROM PUBLIC;

GRANT EXECUTE ON PROCEDURE
    public.contratar_plano(INTEGER, INTEGER),
    public.cancelar_assinatura(INTEGER)
TO a3_app;

-- No Compose, a senha da conta de demonstração vem do ambiente.
\getenv senha_app A3_APP_PASSWORD
\if :{?senha_app}
ALTER ROLE a3_app PASSWORD :'senha_app';
\endif

COMMIT;
