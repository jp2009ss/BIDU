-- PROPOSTA: não aplicar remotamente sem autorização específica.
-- Aplicar após schema, hardening e privacy-v4; manter API fechada.
-- Executar como administrador confiável; proprietário da função não deve ser papel da API.
BEGIN;
SET LOCAL lock_timeout = '5s';
CREATE SCHEMA bidu_collection_private;
REVOKE ALL ON SCHEMA bidu_collection_private FROM PUBLIC, anon, authenticated, service_role;
CREATE TABLE bidu_collection_private.gate (
  id boolean PRIMARY KEY CHECK (id),
  opened boolean NOT NULL DEFAULT false
);
INSERT INTO bidu_collection_private.gate(id) VALUES (true);
REVOKE ALL ON bidu_collection_private.gate FROM PUBLIC, anon, authenticated, service_role;
ALTER TABLE bidu_collection_private.gate ENABLE ROW LEVEL SECURITY;
-- SECURITY DEFINER narrowly scoped to the private gate read/row lock.
-- The caller cannot change the gate; no dynamic SQL or user input.
CREATE FUNCTION bidu_collection_private.guard_insert() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $guard$
DECLARE allowed boolean;
BEGIN
  SELECT opened INTO allowed FROM bidu_collection_private.gate WHERE id=true FOR SHARE;
  IF allowed IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'collection closed' USING ERRCODE = '55000';
  END IF;
  RETURN NEW;
END $guard$;
REVOKE ALL ON FUNCTION bidu_collection_private.guard_insert() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER bidu_collection_gate BEFORE INSERT ON public.waitlist
FOR EACH ROW EXECUTE FUNCTION bidu_collection_private.guard_insert();
COMMIT;
