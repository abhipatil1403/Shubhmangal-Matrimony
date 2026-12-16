-- Stand-ins for native PostgreSQL tests only. Use an empty disposable loopback database.
\set ON_ERROR_STOP on

DO $fixture$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test'
       OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The M02 fixture requires its dedicated loopback database';
    END IF;
    IF to_regnamespace('auth') IS NOT NULL OR to_regnamespace('storage') IS NOT NULL THEN
        RAISE EXCEPTION 'The M02 fixture requires an empty database without Supabase-managed schemas';
    END IF;
END;
$fixture$;

CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE SCHEMA auth;
CREATE SCHEMA storage;

CREATE TABLE auth.users (
    id uuid PRIMARY KEY,
    aud text,
    role text,
    email text,
    email_confirmed_at timestamp with time zone
);

CREATE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
SET search_path = ''
AS $fixture$
    SELECT coalesce(
        nullif(current_setting('request.jwt.claim.sub', true), ''),
        nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'sub'
    )::uuid;
$fixture$;

CREATE TABLE storage.buckets (
    id text PRIMARY KEY,
    name text NOT NULL,
    public boolean NOT NULL DEFAULT false,
    file_size_limit bigint,
    allowed_mime_types text[]
);

CREATE TABLE storage.objects (
    bucket_id text REFERENCES storage.buckets (id),
    name text NOT NULL,
    PRIMARY KEY (bucket_id, name)
);

ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA auth, storage TO anon, authenticated;
GRANT SELECT ON storage.objects TO anon, authenticated;

-- Positive control. The imported restrictive guard must still hide protected buckets.
CREATE POLICY fixture_generic_object_read ON storage.objects
    FOR SELECT TO anon, authenticated USING (true);
