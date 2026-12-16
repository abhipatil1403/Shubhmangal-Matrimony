\set ON_ERROR_STOP on
BEGIN;

DO $test$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'Community declaration regression requires its disposable loopback database';
    END IF;
    IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'compliance.community_declarations'::regclass)
        OR has_table_privilege('authenticated', 'compliance.community_declarations', 'SELECT, INSERT, UPDATE, DELETE')
        OR has_function_privilege('authenticated', 'public.sm_submit_profile(uuid)', 'EXECUTE')
        OR has_function_privilege('authenticated', 'internal.sm_submit_member_profile_after_declaration(uuid,integer)', 'EXECUTE')
        OR EXISTS (
            SELECT 1 FROM pg_proc AS p WHERE p.oid IN (
                'public.sm_member_community_declaration(uuid)'::regprocedure,
                'public.sm_record_member_community_declaration(uuid,integer,boolean)'::regprocedure,
                'public.sm_submit_member_profile(uuid,integer)'::regprocedure
            ) AND (NOT p.prosecdef OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
                OR has_function_privilege('anon', p.oid, 'EXECUTE')
                OR has_function_privilege('service_role', p.oid, 'EXECUTE')
                OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
                OR EXISTS (SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) AS acl
                           WHERE acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'))
        ) THEN
        RAISE EXCEPTION 'Unexpected community declaration access surface';
    END IF;
END
$test$;

CREATE FUNCTION pg_temp.declaration_actor(p_id uuid, p_method text DEFAULT 'password', p_staff boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql AS $fixture$
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', p_id,
        'aal', CASE WHEN p_staff THEN 'aal2' ELSE 'aal1' END,
        'amr', jsonb_build_array(jsonb_build_object('method', p_method))
            || CASE WHEN p_staff THEN '[{"method":"totp"}]'::jsonb ELSE '[]'::jsonb END)::text, true);
END
$fixture$;

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at) VALUES
    ('59170000-0000-4000-a013-000000000001', 'authenticated', 'authenticated', 'owner-community@example.test', now()),
    ('59170000-0000-4000-a013-000000000002', 'authenticated', 'authenticated', 'reviewer-community@example.test', now()),
    ('59170000-0000-4000-a013-000000000003', 'authenticated', 'authenticated', 'pending-community@example.test', NULL),
    ('59170000-0000-4000-a013-000000000004', 'authenticated', 'authenticated', 'restricted-community@example.test', now());
UPDATE identity.accounts SET status = 'restricted' WHERE id = '59170000-0000-4000-a013-000000000004';

INSERT INTO matrimony.matrimonial_profiles (id, subject_account_id, display_name, date_of_birth, community_id)
SELECT seed.profile, seed.owner, 'Unconfirmed or restricted fixture', DATE '1990-01-01', community.id
FROM catalog.communities AS community CROSS JOIN (VALUES
    ('59170000-0000-4000-a013-000000000013'::uuid, '59170000-0000-4000-a013-000000000003'::uuid),
    ('59170000-0000-4000-a013-000000000014'::uuid, '59170000-0000-4000-a013-000000000004'::uuid)
) AS seed(profile, owner) WHERE community.code = 'lingayat';

INSERT INTO security.permissions (code) VALUES ('profile_review');
INSERT INTO security.role_permissions (role_id, permission_id)
SELECT role.id, permission.id FROM security.roles AS role CROSS JOIN security.permissions AS permission
WHERE role.code = 'verifier' AND permission.code = 'profile_review';
INSERT INTO security.role_assignments (account_id, role_id)
SELECT '59170000-0000-4000-a013-000000000002', id FROM security.roles WHERE code = 'verifier';

WITH fixture_state AS (
    INSERT INTO catalog.states (country_id, name) SELECT id, 'Declaration fixture state' FROM catalog.countries WHERE code = 'IN'
    RETURNING id
), fixture_district AS (
    INSERT INTO catalog.districts (state_id, name) SELECT id, 'Declaration fixture district' FROM fixture_state RETURNING id
)
INSERT INTO catalog.cities (id, district_id, name)
SELECT '59170000-0000-4000-a013-000000000020', id, 'Declaration fixture city' FROM fixture_district;
INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
VALUES ('59170000-0000-4000-a013-000000000021', 'terms', 'declaration-fixture', 'fixture://terms', repeat('a', 64), now() - interval '1 day'),
       ('59170000-0000-4000-a013-000000000022', 'privacy', 'declaration-fixture', 'fixture://privacy', repeat('b', 64), now() - interval '1 day');

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    owner uuid := '59170000-0000-4000-a013-000000000001';
    draft uuid;
    attempt record;
    version integer;
BEGIN
    PERFORM pg_temp.declaration_actor(owner);
    draft := public.sm_save_member_draft(NULL, NULL, 'Declaration fixture member', DATE '1990-01-01', NULL);
    version := public.sm_save_member_onboarding_basics(draft, 1, 'female', 'never_married',
        (SELECT id FROM catalog.languages WHERE code = 'mr'), '59170000-0000-4000-a013-000000000020', NULL);
    PERFORM public.sm_accept_member_policy(draft, '59170000-0000-4000-a013-000000000021');
    PERFORM public.sm_accept_member_policy(draft, '59170000-0000-4000-a013-000000000022');
    IF public.sm_member_community_declaration(draft) IS DISTINCT FROM '{"declaration_version":1,"declared":false}'::jsonb THEN
        RAISE EXCEPTION 'Creating a Lingayat profile implicitly recorded a declaration';
    END IF;
    BEGIN
        PERFORM public.sm_submit_member_profile(draft, version);
        RAISE EXCEPTION 'Submission without declaration succeeded';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Current community declaration required' THEN RAISE; END IF;
    END;
    BEGIN
        PERFORM public.sm_record_member_community_declaration(draft, 1, false);
        RAISE EXCEPTION 'A false declaration was recorded';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_record_member_community_declaration(draft, 99, true);
        RAISE EXCEPTION 'An invalid declaration version was accepted';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;

    FOR attempt IN SELECT * FROM (VALUES
        (owner, draft, 'otp'),
        ('59170000-0000-4000-a013-000000000002'::uuid, draft, 'password'),
        ('59170000-0000-4000-a013-000000000003'::uuid, '59170000-0000-4000-a013-000000000013'::uuid, 'password'),
        ('59170000-0000-4000-a013-000000000004'::uuid, '59170000-0000-4000-a013-000000000014'::uuid, 'password')
    ) AS cases(actor, profile, method) LOOP
        PERFORM pg_temp.declaration_actor(attempt.actor, attempt.method);
        BEGIN
            PERFORM public.sm_member_community_declaration(attempt.profile);
            RAISE EXCEPTION 'Unauthorised declaration read succeeded';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
        BEGIN
            PERFORM public.sm_record_member_community_declaration(attempt.profile, 1, true);
            RAISE EXCEPTION 'Unauthorised declaration succeeded';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;
    PERFORM set_config('test.declaration_profile', draft::text, true);
    PERFORM set_config('test.declaration_draft_version', version::text, true);
END
$test$;

RESET ROLE;
DO $test$
BEGIN
    BEGIN
        UPDATE matrimony.matrimonial_profiles SET status = 'submitted'
        WHERE id = current_setting('test.declaration_profile')::uuid;
        RAISE EXCEPTION 'Direct submission bypassed the declaration';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Current community declaration required' THEN RAISE; END IF;
    END;
END
$test$;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    draft uuid := current_setting('test.declaration_profile')::uuid;
    version integer := current_setting('test.declaration_draft_version')::integer;
    declared jsonb := '{"declaration_version":1,"declared":true}';
    recorded jsonb;
    replayed jsonb;
    readback jsonb;
BEGIN
    PERFORM pg_temp.declaration_actor('59170000-0000-4000-a013-000000000001');
    recorded := public.sm_record_member_community_declaration(draft, 1, true);
    replayed := public.sm_record_member_community_declaration(draft, 1, true);
    readback := public.sm_member_community_declaration(draft);
    IF recorded IS DISTINCT FROM declared OR replayed IS DISTINCT FROM declared OR readback IS DISTINCT FROM declared THEN
        RAISE EXCEPTION 'Explicit declaration was not stable across exact retries';
    END IF;
    IF public.sm_submit_member_profile(draft, version) <> version + 1
        OR public.sm_submit_member_profile(draft, version) <> version + 1 THEN
        RAISE EXCEPTION 'Declared profile could not submit or retry';
    END IF;
    BEGIN
        PERFORM public.sm_record_member_community_declaration(draft, 1, true);
        RAISE EXCEPTION 'Declaration could change on a submitted profile';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
END
$test$;

RESET ROLE;
-- Mark the declaration stale to simulate a newer release requirement on existing review data.
UPDATE compliance.community_declarations SET declaration_version = 99
WHERE profile_id = current_setting('test.declaration_profile')::uuid;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    draft uuid := current_setting('test.declaration_profile')::uuid;
    claim jsonb;
BEGIN
    PERFORM pg_temp.declaration_actor('59170000-0000-4000-a013-000000000001');
    BEGIN
        PERFORM public.sm_submit_member_profile(draft, current_setting('test.declaration_draft_version')::integer);
        RAISE EXCEPTION 'A legacy submission retry bypassed the current declaration';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Current community declaration required' THEN RAISE; END IF;
    END;
    PERFORM pg_temp.declaration_actor('59170000-0000-4000-a013-000000000002', p_staff => true);
    claim := public.sm_claim_staff_profile_review();
    IF claim ->> 'profile_id' IS DISTINCT FROM draft::text THEN
        RAISE EXCEPTION 'Reviewer fixture could not claim submitted profile';
    END IF;
    PERFORM set_config('test.declaration_review', claim ->> 'review_id', true);
    PERFORM set_config('test.declaration_review_version', claim ->> 'profile_version', true);
END
$test$;

RESET ROLE;
-- Isolated Storage stand-in for a completed photo that satisfies the earlier publication guards.
ALTER TABLE storage.objects ADD COLUMN IF NOT EXISTS metadata jsonb;
DO $fixture$
DECLARE
    asset uuid := '59170000-0000-4000-a013-000000000030';
    owner uuid := '59170000-0000-4000-a013-000000000001';
    draft uuid := current_setting('test.declaration_profile')::uuid;
    object_path text := 'synthetic/declaration-test.jpg';
BEGIN
    IF to_regclass('media.member_photo_uploads') IS NOT NULL THEN
        UPDATE storage.buckets SET file_size_limit = 2097152, allowed_mime_types = ARRAY['image/jpeg'] WHERE id = 'profile-media';
        object_path := internal.sm_member_photo_path(asset, true);
        INSERT INTO media.member_photo_uploads (id, profile_id, account_id, request_id, slot, finalized_at, validated_at)
        VALUES (asset, draft, owner, gen_random_uuid(), 0, now(), now());
    END IF;
    INSERT INTO media.media_assets (id, owner_account_id, bucket_id, storage_path, mime_type, size_bytes, moderation_status)
    VALUES (asset, owner, 'profile-media', object_path, 'image/jpeg', 128, 'approved');
    INSERT INTO media.profile_photos (id, profile_id, media_asset_id, display_order, is_primary, status)
    VALUES (asset, draft, asset, 0, true, 'approved');
    INSERT INTO storage.objects (bucket_id, name, metadata)
    VALUES ('profile-media', object_path, '{"mimetype":"image/jpeg","size":128}'::jsonb);
END
$fixture$;

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    BEGIN
        PERFORM public.sm_decide_staff_profile_review(current_setting('test.declaration_review')::uuid,
            current_setting('test.declaration_review_version')::integer, 'approve', NULL);
        RAISE EXCEPTION 'Staff published without the current declaration';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Current community declaration required' THEN RAISE; END IF;
    END;
END
$test$;

RESET ROLE;
SAVEPOINT legacy_review_requeue;
DO $test$
DECLARE
    draft uuid := current_setting('test.declaration_profile')::uuid;
BEGIN
    IF to_regprocedure('public.sm_set_founder_review_staff(uuid,uuid,uuid,boolean)') IS NOT NULL THEN
        UPDATE security.profile_reviews SET decision = 'requeued', decided_at = now()
        WHERE id = current_setting('test.declaration_review')::uuid;
        UPDATE matrimony.matrimonial_profiles SET status = 'submitted', version = version + 1 WHERE id = draft;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Access revocation could not requeue an existing legacy review';
        END IF;
    END IF;
END
$test$;
ROLLBACK TO SAVEPOINT legacy_review_requeue;

UPDATE compliance.community_declarations SET declaration_version = 1 WHERE profile_id = current_setting('test.declaration_profile')::uuid;

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    IF public.sm_decide_staff_profile_review(current_setting('test.declaration_review')::uuid,
        current_setting('test.declaration_review_version')::integer, 'approve', NULL) ->> 'profile_status' IS DISTINCT FROM 'active' THEN
        RAISE EXCEPTION 'Current declared profile could not be published';
    END IF;
END
$test$;

RESET ROLE;
DO $test$
DECLARE
    draft uuid := current_setting('test.declaration_profile')::uuid;
BEGIN
    IF (SELECT count(*) FROM compliance.community_declarations WHERE profile_id = draft) <> 1
        OR (SELECT count(*) FROM compliance.audit_events WHERE resource_id = draft AND action_code = 'profile_community_declared'
            AND actor_account_id = '59170000-0000-4000-a013-000000000001' AND reason_code IS NULL) <> 1 THEN
        RAISE EXCEPTION 'Declaration replay changed state or created excess audit records';
    END IF;
END
$test$;

ROLLBACK;
