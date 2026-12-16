-- Minimal test doubles for the native PostgreSQL signal regression. This fixture provides no Realtime service.
\set ON_ERROR_STOP on
BEGIN;

DO $fixture$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
        OR to_regnamespace('realtime') IS NOT NULL THEN
        RAISE EXCEPTION 'The native Realtime test double requires a fresh disposable loopback database without a managed Realtime schema';
    END IF;
END
$fixture$;

CREATE SCHEMA realtime;
CREATE TABLE realtime.messages (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    topic text NOT NULL,
    extension text NOT NULL,
    private boolean DEFAULT true,
    event text,
    payload jsonb
);
ALTER TABLE realtime.messages ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA realtime TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON realtime.messages TO anon, authenticated;

CREATE FUNCTION realtime.topic() RETURNS text LANGUAGE sql STABLE SET search_path TO '' AS $fixture$
    SELECT current_setting('realtime.topic', true)
$fixture$;

CREATE FUNCTION realtime.send(payload jsonb, event text, topic text, private boolean)
RETURNS void LANGUAGE sql SET search_path TO '' AS $fixture$
    INSERT INTO realtime.messages (payload, event, topic, private, extension) VALUES ($1, $2, $3, $4, 'broadcast')
$fixture$;

COMMIT;
