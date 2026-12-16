\set ON_ERROR_STOP on
BEGIN;

DO $test$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The staff review regression requires its disposable loopback database';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_proc AS p WHERE p.oid IN (
            'public.sm_staff_review_access()'::regprocedure,
            'public.sm_claim_staff_profile_review()'::regprocedure,
            'public.sm_staff_profile_reviews()'::regprocedure,
            'public.sm_staff_profile_review(uuid)'::regprocedure,
            'public.sm_decide_staff_profile_review(uuid,integer,text,text)'::regprocedure,
            'public.sm_member_review_outcome(uuid)'::regprocedure
        ) AND (NOT p.prosecdef OR NOT coalesce('search_path=""' = ANY (p.proconfig), false)
            OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
            OR has_function_privilege('anon', p.oid, 'EXECUTE')
            OR EXISTS (SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) AS grant_entry
                       WHERE grant_entry.grantee = 0 AND grant_entry.privilege_type = 'EXECUTE'))
    ) OR has_table_privilege('authenticated', 'security.profile_reviews', 'SELECT, INSERT, UPDATE, DELETE') THEN
        RAISE EXCEPTION 'Unexpected staff review access surface';
    END IF;
END
$test$;

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
SELECT id, 'authenticated', 'authenticated', id || '@example.test', now()
FROM (VALUES ('59170000-0000-4000-a000-000000000001'::uuid), ('59170000-0000-4000-a000-000000000002'::uuid),
             ('59170000-0000-4000-a000-000000000003'::uuid), ('59170000-0000-4000-a000-000000000004'::uuid)) AS users(id);
INSERT INTO security.permissions (code) VALUES ('profile_review');
INSERT INTO security.role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM security.roles AS r CROSS JOIN security.permissions AS p
WHERE p.code = 'profile_review' AND r.code = 'verifier';
INSERT INTO security.role_assignments (account_id, role_id)
SELECT actor.id, r.id FROM security.roles AS r
JOIN (VALUES ('59170000-0000-4000-a000-000000000002'::uuid, 'verifier'),
             ('59170000-0000-4000-a000-000000000003'::uuid, 'verifier'),
             ('59170000-0000-4000-a000-000000000004'::uuid, 'support')) AS actor(id, role_code) ON actor.role_code = r.code;
INSERT INTO catalog.states (id, country_id, name)
SELECT '59170000-0000-4000-a000-000000000011', id, 'Staff review fixture state' FROM catalog.countries WHERE code = 'IN';
INSERT INTO catalog.districts (id, state_id, name)
VALUES ('59170000-0000-4000-a000-000000000012', '59170000-0000-4000-a000-000000000011', 'Staff review fixture district');
INSERT INTO catalog.cities (id, district_id, name)
VALUES ('59170000-0000-4000-a000-000000000013', '59170000-0000-4000-a000-000000000012', 'Staff review fixture city');
INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
VALUES ('59170000-0000-4000-a000-000000000021', 'terms', 'review-test', 'https://example.test/terms', repeat('a', 64), now() - interval '1 day'),
       ('59170000-0000-4000-a000-000000000022', 'privacy', 'review-test', 'https://example.test/privacy', repeat('a', 64), now() - interval '1 day');

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    member uuid := '59170000-0000-4000-a000-000000000001';
    verifier uuid := '59170000-0000-4000-a000-000000000002';
    other_verifier uuid := '59170000-0000-4000-a000-000000000003';
    support uuid := '59170000-0000-4000-a000-000000000004';
    password_auth jsonb := '[{"method":"password"}]';
    totp_auth jsonb := '[{"method":"password"},{"method":"totp"}]';
    attempt record;
    profile uuid;
    version integer;
    claim jsonb;
    review uuid;
    details jsonb;
    result jsonb;
BEGIN
    FOR attempt IN SELECT * FROM (VALUES (verifier, 'aal1', totp_auth), (verifier, 'aal2', password_auth),
        (verifier, 'aal2', '[{"method":"otp"},{"method":"totp"}]'::jsonb),
        (member, 'aal2', totp_auth), (support, 'aal2', totp_auth)) AS denial(subject, assurance, methods) LOOP
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', attempt.subject, 'aal', attempt.assurance, 'amr', attempt.methods)::text, true);
        BEGIN
            PERFORM public.sm_claim_staff_profile_review();
            RAISE EXCEPTION 'Unauthorised reviewer reached the queue';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', member, 'amr', password_auth)::text, true);
    profile := public.sm_save_member_draft(NULL, NULL, 'Review fixture member', DATE '1990-02-02', 'Review fixture intro');
    version := public.sm_save_member_onboarding_basics(profile, 1, 'female', 'never_married',
        (SELECT id FROM catalog.languages WHERE code = 'mr'), '59170000-0000-4000-a000-000000000013', NULL);
    PERFORM public.sm_accept_member_policy(profile, '59170000-0000-4000-a000-000000000021');
    PERFORM public.sm_accept_member_policy(profile, '59170000-0000-4000-a000-000000000022');
    version := public.sm_submit_member_profile(profile, version);
    IF public.sm_member_review_outcome() ->> 'profile_status' IS DISTINCT FROM 'submitted' THEN
        RAISE EXCEPTION 'Member could not observe own submitted status';
    END IF;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', verifier, 'aal', 'aal2', 'amr', totp_auth)::text, true);
    IF public.sm_staff_review_access() IS DISTINCT FROM '{"can_review":true}'::jsonb THEN
        RAISE EXCEPTION 'Reviewer access check failed';
    END IF;
    claim := public.sm_claim_staff_profile_review();
    review := (claim ->> 'review_id')::uuid;
    IF review IS NULL OR (claim ->> 'profile_id')::uuid IS DISTINCT FROM profile
        OR claim ->> 'profile_status' IS DISTINCT FROM 'under_review' OR (claim ->> 'profile_version')::integer IS DISTINCT FROM version + 1
        OR public.sm_claim_staff_profile_review() IS DISTINCT FROM claim
        OR public.sm_staff_profile_reviews() IS DISTINCT FROM jsonb_build_array(claim) THEN
        RAISE EXCEPTION 'Claim did not create or restore the scoped assignment';
    END IF;
    version := version + 1;
    details := public.sm_staff_profile_review(review);
    IF details ->> 'about' IS DISTINCT FROM 'Review fixture intro' OR details ->> 'city' IS DISTINCT FROM 'Staff review fixture city'
        OR details ->> 'approved_primary_photo' IS DISTINCT FROM 'false'
        OR details ?| ARRAY['birth_date', 'date_of_birth', 'storage_path', 'email', 'phone', 'account_id'] THEN
        RAISE EXCEPTION 'Review details were missing or exceeded the permitted scope';
    END IF;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', other_verifier, 'aal', 'aal2', 'amr', totp_auth)::text, true);
    IF public.sm_staff_profile_reviews() IS DISTINCT FROM '[]'::jsonb OR public.sm_claim_staff_profile_review() IS NOT NULL THEN
        RAISE EXCEPTION 'Another reviewer could see or claim the same submission';
    END IF;
    BEGIN
        PERFORM public.sm_staff_profile_review(review);
        RAISE EXCEPTION 'Another reviewer disclosed assigned details';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_decide_staff_profile_review(review, version, 'approve', NULL);
        RAISE EXCEPTION 'Another reviewer decided an unassigned review';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', verifier, 'aal', 'aal2', 'amr', totp_auth)::text, true);
    BEGIN
        PERFORM public.sm_decide_staff_profile_review(review, version - 1, 'correction_required', 'profile_photograph');
        RAISE EXCEPTION 'Stale review decision accepted';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_decide_staff_profile_review(review, version, 'approve', NULL);
        RAISE EXCEPTION 'Publication approved without a private photograph';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    result := public.sm_decide_staff_profile_review(review, version, 'correction_required', 'profile_photograph');
    IF result ->> 'profile_status' IS DISTINCT FROM 'correction_required'
        OR public.sm_decide_staff_profile_review(review, version, 'correction_required', 'profile_photograph') IS DISTINCT FROM result
        OR public.sm_staff_profile_reviews() IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'Correction transition or exact decision retry did not match';
    END IF;
    BEGIN
        PERFORM public.sm_decide_staff_profile_review(review, version, 'correction_required', 'profile_information');
        RAISE EXCEPTION 'Conflicting review retry succeeded';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', support, 'amr', password_auth)::text, true);
    IF public.sm_member_review_outcome(profile) IS NOT NULL THEN
        RAISE EXCEPTION 'Another member read the review outcome';
    END IF;
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', member, 'amr', password_auth)::text, true);
    IF public.sm_member_review_outcome(profile) ->> 'reason' IS DISTINCT FROM 'profile_photograph' THEN
        RAISE EXCEPTION 'Member could not see own correction reason';
    END IF;
    version := public.sm_submit_member_profile(profile, (result ->> 'profile_version')::integer);

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', verifier, 'aal', 'aal2', 'amr', totp_auth)::text, true);
    claim := public.sm_claim_staff_profile_review();
    IF claim ->> 'review_id' IS NULL OR (claim ->> 'review_id')::uuid = review THEN
        RAISE EXCEPTION 'Resubmission did not result in a fresh claim';
    END IF;
    PERFORM set_config('test.staff_review_id', claim ->> 'review_id', true);
    PERFORM set_config('test.staff_review_version', claim ->> 'profile_version', true);
    PERFORM set_config('test.staff_review_profile', profile::text, true);
END
$test$;

RESET ROLE;
INSERT INTO media.media_assets (id, owner_account_id, bucket_id, storage_path, mime_type, size_bytes, moderation_status)
VALUES ('59170000-0000-4000-a000-000000000031', '59170000-0000-4000-a000-000000000001', 'profile-media',
        'synthetic/staff-test.jpg', 'image/jpeg', 40, 'approved');
INSERT INTO media.profile_photos (profile_id, media_asset_id, display_order, is_primary, status)
VALUES (current_setting('test.staff_review_profile')::uuid, '59170000-0000-4000-a000-000000000031', 1, true, 'approved');

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    BEGIN
        PERFORM public.sm_decide_staff_profile_review(current_setting('test.staff_review_id')::uuid,
            current_setting('test.staff_review_version')::integer, 'approve', NULL);
        RAISE EXCEPTION 'Publication accepted an approved metadata row without a stored object';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END
$test$;

RESET ROLE;
INSERT INTO storage.objects (bucket_id, name) VALUES ('profile-media', 'synthetic/staff-test.jpg');
UPDATE compliance.consent_records SET withdrawn_at = now()
WHERE profile_id = current_setting('test.staff_review_profile')::uuid AND purpose_code = 'privacy';

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    BEGIN
        PERFORM public.sm_decide_staff_profile_review(current_setting('test.staff_review_id')::uuid,
            current_setting('test.staff_review_version')::integer, 'approve', NULL);
        RAISE EXCEPTION 'Publication accepted withdrawn consent';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END
$test$;

RESET ROLE;
UPDATE compliance.consent_records SET withdrawn_at = NULL
WHERE profile_id = current_setting('test.staff_review_profile')::uuid AND purpose_code = 'privacy';

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    review uuid := current_setting('test.staff_review_id')::uuid;
    version integer := current_setting('test.staff_review_version')::integer;
    result jsonb;
BEGIN
    result := public.sm_decide_staff_profile_review(review, version, 'approve', NULL);
    IF result ->> 'profile_status' IS DISTINCT FROM 'active' OR (result ->> 'profile_version')::integer IS DISTINCT FROM version + 1
        OR public.sm_decide_staff_profile_review(review, version, 'approve', NULL) IS DISTINCT FROM result THEN
        RAISE EXCEPTION 'Approval or exact retry was not recorded correctly';
    END IF;
END
$test$;

RESET ROLE;
UPDATE security.role_assignments SET revoked_at = now() WHERE account_id = '59170000-0000-4000-a000-000000000002';
DO $test$
DECLARE
    profile uuid := current_setting('test.staff_review_profile')::uuid;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM matrimony.matrimonial_profiles WHERE id = profile AND status = 'active' AND published_at IS NOT NULL)
        OR NOT EXISTS (SELECT 1 FROM matrimony.profile_privacy_settings WHERE profile_id = profile AND NOT discoverable)
        OR (SELECT count(*) FROM compliance.audit_events WHERE resource_id = profile AND action_code LIKE 'profile_review_%') <> 5
        OR (SELECT count(*) FROM notification.notifications WHERE resource_id = profile AND event_code IN ('profile_activated', 'profile_correction_required')) <> 2
        OR (SELECT count(*) FROM matrimony.profile_status_history WHERE profile_id = profile AND new_status IN ('approved', 'active')) <> 2 THEN
        RAISE EXCEPTION 'Publication, privacy, audit or notification state is incomplete or duplicated';
    END IF;
END
$test$;

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    BEGIN
        PERFORM public.sm_staff_review_access();
        RAISE EXCEPTION 'Revoked role retained staff access';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

ROLLBACK;
