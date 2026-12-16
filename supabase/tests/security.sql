-- Run only on an empty, disposable test database with the approved baseline installed.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '15s';

DO $preflight$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test'
       AND NOT coalesce(current_database() = 'postgres'
                      AND inet_server_addr() IS NULL
                      AND current_setting('m02.isolated_supabase', true) = 'on', false) THEN
        RAISE EXCEPTION 'Expected the disposable native fixture or isolated container socket';
    END IF;
    IF to_regclass('auth.users') IS NULL OR to_regclass('identity.accounts') IS NULL THEN
        RAISE EXCEPTION 'Install the approved isolated Supabase baseline before these tests';
    END IF;
    IF EXISTS (SELECT 1 FROM auth.users) THEN
        RAISE EXCEPTION 'The isolated database must have no users';
    END IF;
END;
$preflight$;

DO $catalog$
DECLARE rpc record;
BEGIN
    IF (SELECT count(*) FROM pg_proc f JOIN pg_namespace n ON n.oid = f.pronamespace
        WHERE n.nspname = 'public' AND left(f.proname, 3) = 'sm_') <> 24 THEN
        RAISE EXCEPTION 'Review the RPC inventory before running this baseline suite';
    END IF;
    FOR rpc IN
        SELECT f.oid, f.proname, f.proconfig, f.prosecdef, f.proacl, f.proowner
        FROM pg_proc f JOIN pg_namespace n ON n.oid = f.pronamespace
        WHERE n.nspname = 'public' AND left(f.proname, 3) = 'sm_'
    LOOP
        IF has_function_privilege('anon', rpc.oid, 'EXECUTE')
           OR EXISTS (
               SELECT 1 FROM aclexplode(coalesce(rpc.proacl, acldefault('f', rpc.proowner))) a
               WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
           ) THEN
            RAISE EXCEPTION 'Anonymous or PUBLIC execution on %', rpc.proname;
        END IF;
        IF rpc.prosecdef AND NOT coalesce('search_path=""' = ANY(rpc.proconfig), false) THEN
            RAISE EXCEPTION 'Expected explicit empty search_path on %', rpc.proname;
        END IF;
    END LOOP;
    IF (SELECT count(*) FROM storage.buckets
        WHERE id IN ('profile-media', 'verification-private') AND NOT public) <> 2 THEN
        RAISE EXCEPTION 'Expected both private buckets';
    END IF;
END;
$catalog$;

SET LOCAL ROLE anon;
DO $anonymous$
BEGIN
    PERFORM public.sm_my_account();
    RAISE EXCEPTION 'Anonymous account access was allowed';
EXCEPTION WHEN insufficient_privilege THEN
    NULL;
END;
$anonymous$;
RESET ROLE;

-- Admin fixture setup in a disposable transaction. No mail is sent.
INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
VALUES
    ('00000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'member-a@example.invalid', now()),
    ('00000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'member-b@example.invalid', now()),
    ('00000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'member-c@example.invalid', now());

DO $sync$
BEGIN
    IF (SELECT count(*) FROM identity.accounts WHERE status = 'active') <> 3 THEN
        RAISE EXCEPTION 'Auth insert did not create all three member accounts';
    END IF;
END;
$sync$;

INSERT INTO storage.objects (bucket_id, name)
VALUES ('profile-media', 'm02-test/photo.webp'), ('verification-private', 'm02-test/document.pdf');

-- SQL-level simulation of the API role and already-authenticated user.
SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000001', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $create_profile$
BEGIN
    BEGIN
        PERFORM public.sm_create_self_profile('Underage member', (current_date - interval '17 years')::date);
        RAISE EXCEPTION 'Underage profile was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_create_self_profile('   ', (current_date - interval '30 years')::date);
        RAISE EXCEPTION 'Empty profile name was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END;
$create_profile$;
SELECT set_config('m02.profile_a', public.sm_create_self_profile('Member A',
    (current_date - interval '30 years')::date)::text, true);
DO $private_objects$
BEGIN
    IF EXISTS (SELECT 1 FROM storage.objects WHERE name LIKE 'm02-test/%') THEN
        RAISE EXCEPTION 'Member could read private object metadata';
    END IF;
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$private_objects$;
DO $staff_assignment$
BEGIN
    INSERT INTO security.role_assignments (account_id, role_id)
    VALUES (auth.uid(), (SELECT id FROM security.roles WHERE code = 'owner'));
    RAISE EXCEPTION 'Member was allowed to insert a founder role assignment';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$staff_assignment$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000002', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
SELECT set_config('m02.profile_b', public.sm_create_self_profile('Member B',
    (current_date - interval '31 years')::date)::text, true);
DO $isolation$
DECLARE foreign_profile uuid := current_setting('m02.profile_a')::uuid;
BEGIN
    IF EXISTS (SELECT 1 FROM public.sm_my_profiles() AS result WHERE result->>'id' = foreign_profile::text) THEN
        RAISE EXCEPTION 'Own-profile RPC included a profile from another account';
    END IF;
    BEGIN
        PERFORM public.sm_update_draft_intro(foreign_profile, 1, 'Member B', null);
        RAISE EXCEPTION 'Cross-account update was allowed';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END;
$isolation$;
RESET ROLE;

-- Reviewed publication is simulated by the fixture owner until the staff workflow exists.
UPDATE matrimony.matrimonial_profiles SET status = 'active', published_at = now();
UPDATE matrimony.profile_privacy_settings
SET discoverable = profile_id = current_setting('m02.profile_b')::uuid;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000001', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $discovery$
DECLARE candidate jsonb;
BEGIN
    SELECT result INTO STRICT candidate
    FROM public.sm_discover(current_setting('m02.profile_a')::uuid, 10) AS result
    WHERE result->>'id' = current_setting('m02.profile_b');
    IF (SELECT array_agg(field ORDER BY field) FROM jsonb_object_keys(candidate) AS field)
       IS DISTINCT FROM ARRAY['age', 'city_id', 'display_name', 'id'] THEN
        RAISE EXCEPTION 'Unexpected discovery fields';
    END IF;
END;
$discovery$;
SELECT set_config('m02.interest', public.sm_send_interest(
    current_setting('m02.profile_a')::uuid, current_setting('m02.profile_b')::uuid,
    '00000000-0000-4000-8000-000000000010')::text, true);
DO $interest_retry$
BEGIN
    IF public.sm_send_interest(current_setting('m02.profile_a')::uuid,
        current_setting('m02.profile_b')::uuid, '00000000-0000-4000-8000-000000000010')
       IS DISTINCT FROM current_setting('m02.interest')::uuid THEN
        RAISE EXCEPTION 'Interest retry returned a different resource';
    END IF;
END;
$interest_retry$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000002', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $hidden_profile$
BEGIN
    IF EXISTS (SELECT 1 FROM public.sm_discover(current_setting('m02.profile_b')::uuid, 10)) THEN
        RAISE EXCEPTION 'An undiscoverable profile was returned';
    END IF;
END;
$hidden_profile$;
SELECT set_config('m02.conversation', public.sm_respond_interest(
    current_setting('m02.profile_b')::uuid, current_setting('m02.interest')::uuid, true)::text, true);
SELECT set_config('m02.message', public.sm_send_message(
    current_setting('m02.profile_b')::uuid, current_setting('m02.conversation')::uuid,
    '00000000-0000-4000-8000-000000000011', 'Synthetic message')::text, true);
DO $message_retry$
BEGIN
    IF public.sm_send_message(current_setting('m02.profile_b')::uuid,
        current_setting('m02.conversation')::uuid, '00000000-0000-4000-8000-000000000011',
        'Synthetic message') IS DISTINCT FROM current_setting('m02.message')::uuid THEN
        RAISE EXCEPTION 'Message retry returned a different resource';
    END IF;
END;
$message_retry$;
RESET ROLE;

DO $relationship$
BEGIN
    IF (SELECT count(*) FROM matching.connections
        WHERE interest_id = current_setting('m02.interest')::uuid) <> 1
       OR (SELECT count(*) FROM messaging.conversation_participants
           WHERE conversation_id = current_setting('m02.conversation')::uuid) <> 2
       OR (SELECT count(*) FROM messaging.messages
           WHERE conversation_id = current_setting('m02.conversation')::uuid) <> 1 THEN
        RAISE EXCEPTION 'Expected one connection, two participants and one message';
    END IF;
END;
$relationship$;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000003', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $outsider$
DECLARE outsider_profile uuid := public.sm_create_self_profile('Member C', (current_date - interval '32 years')::date);
BEGIN
    PERFORM public.sm_read_messages(outsider_profile, current_setting('m02.conversation')::uuid);
    RAISE EXCEPTION 'An unrelated member could read a conversation';
EXCEPTION
    WHEN insufficient_privilege THEN NULL;
    WHEN SQLSTATE 'P0001' THEN
        -- The hosted chat guard currently reports a nonparticipant denial with this message.
        IF SQLERRM <> 'Access denied' THEN
            RAISE;
        END IF;
END;
$outsider$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000001', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $block$
DECLARE
    viewer uuid := current_setting('m02.profile_a')::uuid;
    conversation uuid := current_setting('m02.conversation')::uuid;
BEGIN
    IF (SELECT count(*) FROM public.sm_read_messages(viewer, conversation)) <> 1 THEN
        RAISE EXCEPTION 'Expected the other participant to read the conversation before blocking';
    END IF;
    PERFORM public.sm_block_profile(viewer, current_setting('m02.profile_b')::uuid);
    IF EXISTS (SELECT 1 FROM public.sm_discover(viewer, 10)) THEN
        RAISE EXCEPTION 'A blocked member remained discoverable';
    END IF;
    BEGIN
        PERFORM public.sm_read_messages(viewer, conversation);
        RAISE EXCEPTION 'Conversation remained accessible after blocking';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END;
$block$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000002', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $reverse_block$
BEGIN
    PERFORM public.sm_send_message(current_setting('m02.profile_b')::uuid,
        current_setting('m02.conversation')::uuid, '00000000-0000-4000-8000-000000000012',
        'Blocked fixture message');
    RAISE EXCEPTION 'Sender on the other side of a block retained write access';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$reverse_block$;
RESET ROLE;

UPDATE identity.accounts SET status = 'restricted' WHERE id = '00000000-0000-4000-8000-000000000001';
UPDATE identity.accounts SET status = 'deletion_pending' WHERE id = '00000000-0000-4000-8000-000000000002';
SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000001', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $restricted$
BEGIN
    PERFORM public.sm_my_account();
    RAISE EXCEPTION 'Restricted account retained member RPC access';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$restricted$;
RESET ROLE;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000002', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
DO $pending_deletion$
BEGIN
    PERFORM public.sm_my_profiles();
    RAISE EXCEPTION 'Deletion-pending account retained member RPC access';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END;
$pending_deletion$;
RESET ROLE;

ROLLBACK;
\echo 'M02 database security assertions passed; fixtures rolled back.'
