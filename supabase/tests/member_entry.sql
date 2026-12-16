\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
VALUES
    ('4b83a510-9562-4cab-a001-000000000001', 'authenticated', 'authenticated', 'confirmed@example.test', now()),
    ('4b83a510-9562-4cab-a001-000000000002', 'authenticated', 'authenticated', 'unconfirmed@example.test', NULL),
    ('4b83a510-9562-4cab-a001-000000000003', 'authenticated', 'authenticated', 'restricted@example.test', now());

UPDATE identity.accounts SET status = 'restricted'
WHERE id = '4b83a510-9562-4cab-a001-000000000003';

SET LOCAL ROLE anon;
DO $test$
BEGIN
    PERFORM * FROM public.sm_member_entry();
    RAISE EXCEPTION 'Anonymous execution succeeded';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END
$test$;
RESET ROLE;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    scenario record;
    actual uuid;
BEGIN
    FOR scenario IN
        SELECT * FROM (VALUES
            ('4b83a510-9562-4cab-a001-000000000001'::uuid, 'password', true),
            ('4b83a510-9562-4cab-a001-000000000001'::uuid, 'otp', false),
            ('4b83a510-9562-4cab-a001-000000000001'::uuid, NULL, false),
            ('4b83a510-9562-4cab-a001-000000000002'::uuid, 'password', false),
            ('4b83a510-9562-4cab-a001-000000000003'::uuid, 'password', false),
            ('4b83a510-9562-4cab-a001-000000000004'::uuid, 'password', false)
        ) AS cases(subject, method, allowed)
    LOOP
        PERFORM pg_catalog.set_config('request.jwt.claims', jsonb_build_object(
            'sub', scenario.subject, 'amr', jsonb_build_array(jsonb_build_object('method', scenario.method))
        )::text, true);
        SELECT account_id INTO actual FROM public.sm_member_entry();
        IF (scenario.allowed AND actual IS DISTINCT FROM scenario.subject)
            OR (NOT scenario.allowed AND actual IS NOT NULL) THEN
            RAISE EXCEPTION 'Unexpected member-entry decision';
        END IF;
    END LOOP;
END
$test$;

ROLLBACK;
