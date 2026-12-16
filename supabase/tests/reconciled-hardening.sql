-- Append to the hardening draft body in one transaction on the native loopback fixture.
\set ON_ERROR_STOP on

DO $guard$
BEGIN
    IF NOT coalesce((current_database() = 'shubhmangal_m02_test'
                 AND inet_server_addr() = '127.0.0.1'::inet)
                 OR (current_database() = 'postgres' AND inet_server_addr() IS NULL
                 AND current_setting('m02.isolated_supabase', true) = 'on'), false) THEN
        RAISE EXCEPTION 'Hardening tests require the dedicated fixture or isolated container socket';
    END IF;
    IF EXISTS (SELECT 1 FROM auth.users) THEN
        RAISE EXCEPTION 'Hardening tests require an empty Auth fixture';
    END IF;
END;
$guard$;

CREATE TABLE public.m02_acl_test (id serial PRIMARY KEY);
CREATE FUNCTION public.m02_acl_test_function() RETURNS integer
LANGUAGE sql AS $$ SELECT 1 $$;

DO $future_acl$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        CROSS JOIN LATERAL aclexplode(c.relacl) AS acl
        JOIN pg_roles role ON role.oid = acl.grantee
        WHERE n.nspname = 'public' AND c.relname IN ('m02_acl_test', 'm02_acl_test_id_seq')
          AND role.rolname IN ('anon', 'authenticated')
    ) OR EXISTS (
        SELECT 1
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        CROSS JOIN LATERAL aclexplode(p.proacl) AS acl
        JOIN pg_roles role ON role.oid = acl.grantee
        WHERE n.nspname = 'public' AND p.proname = 'm02_acl_test_function'
          AND role.rolname IN ('anon', 'authenticated')
    ) THEN
        RAISE EXCEPTION 'Unexpected direct default client grant on a future public object';
    END IF;
    IF NOT has_function_privilege('anon', 'public.m02_acl_test_function()', 'EXECUTE') THEN
        RAISE EXCEPTION 'The draft must preserve PostgreSQL shared PUBLIC behaviour';
    END IF;
END;
$future_acl$;

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
VALUES
    ('00000000-0000-4000-8000-000000000021', 'authenticated', 'authenticated', 'viewer@example.invalid', now()),
    ('00000000-0000-4000-8000-000000000022', 'authenticated', 'authenticated', 'candidate@example.invalid', now());

INSERT INTO matrimony.matrimonial_profiles
    (id, subject_account_id, display_name, date_of_birth, community_id, status, published_at)
VALUES
    ('00000000-0000-4000-8000-000000000031', '00000000-0000-4000-8000-000000000021', 'Fixture viewer',
     (current_date - interval '30 years')::date, (SELECT id FROM catalog.communities WHERE code = 'lingayat'), 'active', now()),
    ('00000000-0000-4000-8000-000000000032', '00000000-0000-4000-8000-000000000022', 'Fixture candidate',
     (current_date - interval '31 years')::date, (SELECT id FROM catalog.communities WHERE code = 'lingayat'), 'active', now());
INSERT INTO matrimony.profile_privacy_settings (profile_id, discoverable)
SELECT id, true FROM matrimony.matrimonial_profiles;
INSERT INTO matrimony.partner_preferences (profile_id)
SELECT id FROM matrimony.matrimonial_profiles;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000021', true);
SET LOCAL ROLE authenticated;
DO $chat_denial$
BEGIN
    PERFORM public.sm_read_messages('00000000-0000-4000-8000-000000000031',
        '00000000-0000-4000-8000-000000000099');
    RAISE EXCEPTION 'Expected a stable authorisation error for an unavailable chat';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$chat_denial$;
RESET ROLE;

CREATE FUNCTION pg_temp.expect_discovery_count(expected bigint, scenario text)
RETURNS void
LANGUAGE plpgsql
AS $fixture$
DECLARE found_count bigint;
BEGIN
    PERFORM set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000021', true);
    SET LOCAL ROLE authenticated;
    SELECT count(*) INTO found_count
    FROM public.sm_discover('00000000-0000-4000-8000-000000000031', 10);
    RESET ROLE;
    IF found_count <> expected THEN
        RAISE EXCEPTION 'Discovery fixture failed for % (expected %, got %)', scenario, expected, found_count;
    END IF;
END;
$fixture$;

SELECT pg_temp.expect_discovery_count(0, 'missing policy');

INSERT INTO compliance.policy_versions (policy_type, version, content_reference, content_hash, effective_at)
VALUES
    ('privacy', 'fixture-v1', 'fixture privacy', 'fixture hash', now() - interval '1 day'),
    ('terms', 'fixture-v1', 'fixture terms', 'fixture hash', now() - interval '1 day');

INSERT INTO compliance.consent_records (account_id, profile_id, purpose_code, policy_version_id)
SELECT profile.subject_account_id, profile.id, policy.policy_type, policy.id
FROM matrimony.matrimonial_profiles profile CROSS JOIN compliance.policy_versions policy;
SELECT pg_temp.expect_discovery_count(1, 'two adult published profiles with current consent');

SET LOCAL ROLE authenticated;
DO $contract$
DECLARE
    result jsonb;
BEGIN
    SELECT public.sm_discover(p_profile => '00000000-0000-4000-8000-000000000031')
    INTO STRICT result;
    IF (SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(result) key)
       IS DISTINCT FROM ARRAY['age', 'city_id', 'display_name', 'id'] THEN
        RAISE EXCEPTION 'Discovery response fields changed';
    END IF;
    BEGIN
        PERFORM public.sm_discover('00000000-0000-4000-8000-000000000032');
        RAISE EXCEPTION 'Discovery accepted another member''s profile';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END;
$contract$;
RESET ROLE;

UPDATE identity.accounts SET status = 'restricted'
WHERE id = '00000000-0000-4000-8000-000000000022';
SELECT pg_temp.expect_discovery_count(0, 'restricted candidate');
UPDATE identity.accounts SET status = 'active'
WHERE id = '00000000-0000-4000-8000-000000000022';

UPDATE identity.accounts SET status = 'deletion_pending'
WHERE id = '00000000-0000-4000-8000-000000000021';
DO $restricted_viewer$
BEGIN
    PERFORM pg_temp.expect_discovery_count(0, 'deletion-pending viewer');
    RAISE EXCEPTION 'Expected a denial for a deletion-pending viewer';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$restricted_viewer$;
UPDATE identity.accounts SET status = 'active'
WHERE id = '00000000-0000-4000-8000-000000000021';

INSERT INTO matching.blocks (profile_id, target_profile_id)
VALUES ('00000000-0000-4000-8000-000000000032', '00000000-0000-4000-8000-000000000031');
SELECT pg_temp.expect_discovery_count(0, 'candidate blocks viewer');
DELETE FROM matching.blocks;

UPDATE matrimony.partner_preferences SET age_mode = 'strict', minimum_age = 40, maximum_age = 50
WHERE profile_id = '00000000-0000-4000-8000-000000000032';
SELECT pg_temp.expect_discovery_count(0, 'candidate strict age preference');
UPDATE matrimony.partner_preferences SET age_mode = 'any'
WHERE profile_id = '00000000-0000-4000-8000-000000000032';

UPDATE matrimony.matrimonial_profiles SET published_at = NULL
WHERE id = '00000000-0000-4000-8000-000000000032';
SELECT pg_temp.expect_discovery_count(0, 'unpublished candidate');
UPDATE matrimony.matrimonial_profiles SET published_at = now(),
    date_of_birth = (current_date - interval '17 years')::date
WHERE id = '00000000-0000-4000-8000-000000000032';
SELECT pg_temp.expect_discovery_count(0, 'underage candidate');
UPDATE matrimony.matrimonial_profiles SET date_of_birth = (current_date - interval '31 years')::date
WHERE id = '00000000-0000-4000-8000-000000000032';

UPDATE compliance.consent_records SET withdrawn_at = now()
WHERE purpose_code = 'privacy' AND profile_id = '00000000-0000-4000-8000-000000000032';
SELECT pg_temp.expect_discovery_count(0, 'withdrawn candidate consent');
UPDATE compliance.consent_records SET withdrawn_at = NULL;

INSERT INTO compliance.policy_versions (policy_type, version, content_reference, content_hash, effective_at)
VALUES ('terms', 'fixture-tied-v1', 'fixture tied terms', 'fixture hash', now() - interval '1 day');
SELECT pg_temp.expect_discovery_count(0, 'ambiguous effective policy versions');
DELETE FROM compliance.policy_versions WHERE version = 'fixture-tied-v1';
INSERT INTO compliance.policy_versions (policy_type, version, content_reference, content_hash, effective_at)
VALUES ('terms', 'fixture-v2', 'fixture new terms', 'fixture hash', now());
SELECT pg_temp.expect_discovery_count(0, 'superseded terms consent');

ROLLBACK;
\echo 'Reconciled M02 hardening assertions passed; draft and fixtures rolled back.'
