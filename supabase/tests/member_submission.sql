\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at) VALUES
    ('4b83a510-9562-4cab-a003-000000000001', 'authenticated', 'authenticated', 'submission-owner@example.test', now()),
    ('4b83a510-9562-4cab-a003-000000000002', 'authenticated', 'authenticated', 'submission-other@example.test', now());

WITH city_state AS (
    INSERT INTO catalog.states (country_id, name)
    SELECT id, 'Fixture State' FROM catalog.countries WHERE code = 'IN' RETURNING id
), city_district AS (
    INSERT INTO catalog.districts (state_id, name)
    SELECT id, 'Fixture District' FROM city_state RETURNING id
)
INSERT INTO catalog.cities (id, district_id, name)
SELECT '4b83a510-9562-4cab-a003-000000000010', id, 'Fixture City' FROM city_district;

INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
SELECT id::uuid, kind, version, content_reference, encode(sha256(convert_to(body, 'UTF8')), 'hex'), now() + effective_offset
FROM (VALUES
    ('4b83a510-9562-4cab-a003-000000000011', 'privacy', 'local-v1', 'fixture://onboarding/privacy-v1',
        'Synthetic privacy document for isolated testing only.', interval '-1 day'),
    ('4b83a510-9562-4cab-a003-000000000012', 'terms', 'local-v1', 'fixture://onboarding/terms-v1',
        'Synthetic terms document for isolated testing only.', interval '-1 day'),
    ('4b83a510-9562-4cab-a003-000000000013', 'terms', 'old', 'fixture://onboarding/terms-old',
        'Old synthetic terms.', interval '-2 days'),
    ('4b83a510-9562-4cab-a003-000000000014', 'terms', 'future', 'fixture://onboarding/terms-future',
        'Future synthetic terms.', interval '1 day')
) AS documents(id, kind, version, content_reference, body, effective_offset);

DO $test$
BEGIN
    IF EXISTS (
        SELECT 1 FROM (VALUES
            ('public.sm_create_self_profile(text,date)'::regprocedure),
            ('public.sm_update_draft_intro(uuid,integer,text,text)'::regprocedure),
            ('public.sm_update_draft_basics(uuid,integer,text,text,uuid,uuid,integer)'::regprocedure),
            ('public.sm_record_onboarding_consent(uuid,uuid)'::regprocedure),
            ('public.sm_submit_profile(uuid)'::regprocedure)
        ) AS superseded(oid)
        WHERE has_function_privilege('authenticated', superseded.oid, 'EXECUTE')
           OR has_function_privilege('anon', superseded.oid, 'EXECUTE')
    ) THEN
        RAISE EXCEPTION 'A legacy RPC can bypass guarded onboarding';
    END IF;
    IF EXISTS (
        SELECT 1 FROM (VALUES
            ('internal.sm_lock_member_submission_profile(uuid)'::regprocedure, false),
            ('internal.sm_current_member_policies()'::regprocedure, false),
            ('public.sm_member_onboarding_catalog(text)'::regprocedure, true),
            ('public.sm_member_submission(uuid)'::regprocedure, true),
            ('public.sm_save_member_onboarding_basics(uuid,integer,text,text,uuid,uuid,integer)'::regprocedure, true),
            ('public.sm_accept_member_policy(uuid,uuid)'::regprocedure, true),
            ('public.sm_set_member_draft_privacy(uuid,integer,boolean,text,boolean,boolean,boolean)'::regprocedure, true),
            ('public.sm_submit_member_profile(uuid,integer)'::regprocedure, true)
        ) AS expected(oid, member_rpc)
        JOIN pg_proc AS p ON p.oid = expected.oid
        WHERE (expected.member_rpc AND NOT p.prosecdef)
            OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
            OR has_function_privilege('anon', p.oid, 'EXECUTE')
            OR has_function_privilege('authenticated', p.oid, 'EXECUTE') <> expected.member_rpc
            OR EXISTS (
                SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) AS acl
                WHERE acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'
            )
    ) THEN
        RAISE EXCEPTION 'Unexpected onboarding permissions';
    END IF;
END
$test$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
    '{"sub":"4b83a510-9562-4cab-a003-000000000001","amr":[{"method":"password"}]}', true);

DO $test$
DECLARE
    draft uuid;
    choices jsonb;
    state jsonb;
    language_id uuid;
    city_id uuid := '4b83a510-9562-4cab-a003-000000000010';
    privacy_id uuid := '4b83a510-9562-4cab-a003-000000000011';
    terms_id uuid := '4b83a510-9562-4cab-a003-000000000012';
    invalid_policy uuid;
BEGIN
    choices := public.sm_member_onboarding_catalog(' FIXTURE ');
    language_id := (choices #>> '{languages,0,id}')::uuid;
    IF language_id IS NULL OR (choices #>> '{cities,0,id}')::uuid IS DISTINCT FROM city_id
        OR public.sm_member_onboarding_catalog('f') -> 'cities' <> '[]'::jsonb
        OR public.sm_member_onboarding_catalog('%_') -> 'cities' <> '[]'::jsonb THEN
        RAISE EXCEPTION 'Catalog choices or literal search missing';
    END IF;
    draft := public.sm_save_member_draft(NULL, NULL, 'Fixture Member', DATE '1990-05-01', NULL);
    PERFORM set_config('test.member_submission_id', draft::text, true);
    state := public.sm_member_submission(draft);
    IF NOT (state @> '{"profile_status":"draft","profile_version":1,"basics_complete":false,
            "policies_available":true,"privacy":{"discoverable":false,"photo_visibility":"connections"}}'::jsonb)
        OR jsonb_array_length(state -> 'policies') <> 2 THEN
        RAISE EXCEPTION 'Initial submission state incorrect';
    END IF;

    BEGIN
        PERFORM public.sm_save_member_onboarding_basics(draft, 1, 'male', 'never_married', language_id, gen_random_uuid(), NULL);
        RAISE EXCEPTION 'Unknown city accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    IF public.sm_save_member_onboarding_basics(draft, 1, 'male', 'never_married', language_id, city_id, NULL) <> 2 THEN
        RAISE EXCEPTION 'Basics did not advance version';
    END IF;
    BEGIN
        PERFORM public.sm_set_member_draft_privacy(draft, 1, true, 'approved_requests', false, false, false);
        RAISE EXCEPTION 'Stale privacy update accepted';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    IF public.sm_set_member_draft_privacy(draft, 2, true, 'approved_requests', false, true, false) <> 3 THEN
        RAISE EXCEPTION 'Privacy update did not advance version';
    END IF;
    state := public.sm_member_submission(draft);
    IF NOT (state @> '{"basics_complete":true,"profile_version":3,"basics":{"city_name":"Fixture City"},
            "privacy":{"discoverable":true,"photo_visibility":"approved_requests","family_visible":true}}'::jsonb) THEN
        RAISE EXCEPTION 'Basics and privacy did not persist';
    END IF;

    FOREACH invalid_policy IN ARRAY ARRAY[
        '4b83a510-9562-4cab-a003-000000000013'::uuid, '4b83a510-9562-4cab-a003-000000000014'::uuid
    ] LOOP
        BEGIN
            PERFORM public.sm_accept_member_policy(draft, invalid_policy);
            RAISE EXCEPTION 'Out-of-date policy accepted';
        EXCEPTION WHEN invalid_parameter_value THEN NULL;
        END;
    END LOOP;
    PERFORM public.sm_accept_member_policy(draft, privacy_id);
    PERFORM public.sm_accept_member_policy(draft, privacy_id);
    BEGIN
        PERFORM public.sm_submit_member_profile(draft, 3);
        RAISE EXCEPTION 'Submission without full consent accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    PERFORM public.sm_accept_member_policy(draft, terms_id);

    PERFORM set_config('request.jwt.claims',
        '{"sub":"4b83a510-9562-4cab-a003-000000000002","amr":[{"method":"password"}]}', true);
    BEGIN
        PERFORM public.sm_member_submission(draft);
        RAISE EXCEPTION 'Other member read draft submission state';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_accept_member_policy(draft, terms_id);
        RAISE EXCEPTION 'Other member consented for draft owner';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_set_member_draft_privacy(draft, 3, false, 'connections', false, false, false);
        RAISE EXCEPTION 'Other member updated draft privacy';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_submit_member_profile(draft, 3);
        RAISE EXCEPTION 'Other member submitted draft';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    PERFORM set_config('request.jwt.claims',
        '{"sub":"4b83a510-9562-4cab-a003-000000000001","amr":[{"method":"otp"}]}', true);
    BEGIN
        PERFORM public.sm_member_onboarding_catalog(NULL);
        RAISE EXCEPTION 'Recovery session accessed member catalog';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_submit_member_profile(draft, 3);
        RAISE EXCEPTION 'Recovery session submitted draft';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
DO $test$
BEGIN
    IF (SELECT count(*) FROM compliance.consent_records
        WHERE profile_id = current_setting('test.member_submission_id')::uuid) <> 2 THEN
        RAISE EXCEPTION 'Repeated consent created duplicate records';
    END IF;
END
$test$;

UPDATE compliance.consent_records SET withdrawn_at = now()
WHERE profile_id = current_setting('test.member_submission_id')::uuid AND purpose_code = 'terms';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
    '{"sub":"4b83a510-9562-4cab-a003-000000000001","amr":[{"method":"password"}]}', true);
DO $test$
DECLARE
    draft uuid := current_setting('test.member_submission_id')::uuid;
BEGIN
    IF public.sm_member_submission(draft) #>> '{policies,1,accepted}' IS DISTINCT FROM 'false' THEN
        RAISE EXCEPTION 'Withdrawn consent still accepted';
    END IF;
    BEGIN
        PERFORM public.sm_submit_member_profile(draft, 3);
        RAISE EXCEPTION 'Submission with withdrawn consent accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    PERFORM public.sm_accept_member_policy(draft, '4b83a510-9562-4cab-a003-000000000012');
END
$test$;

RESET ROLE;
INSERT INTO compliance.policy_versions (policy_type, version, content_reference, content_hash, effective_at)
VALUES ('privacy', 'ambiguous', 'fixture://ambiguous', 'synthetic', now() - interval '1 day');

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    draft uuid := current_setting('test.member_submission_id')::uuid;
BEGIN
    IF public.sm_member_submission(draft) ->> 'policies_available' IS DISTINCT FROM 'false' THEN
        RAISE EXCEPTION 'Ambiguous policies returned as available';
    END IF;
    BEGIN
        PERFORM public.sm_submit_member_profile(draft, 3);
        RAISE EXCEPTION 'Submission with ambiguous policy accepted';
    EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
    END;
END
$test$;

RESET ROLE;
DELETE FROM compliance.policy_versions WHERE policy_type = 'privacy' AND version = 'ambiguous';

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    draft uuid := current_setting('test.member_submission_id')::uuid;
BEGIN
    IF public.sm_submit_member_profile(draft, 3) <> 4 OR public.sm_submit_member_profile(draft, 3) <> 4 THEN
        RAISE EXCEPTION 'Submission version or retry failed';
    END IF;
    IF NOT (public.sm_member_submission(draft) @> '{"profile_status":"submitted","profile_version":4}'::jsonb) THEN
        RAISE EXCEPTION 'Submitted profile status missing';
    END IF;
    BEGIN
        PERFORM public.sm_set_member_draft_privacy(draft, 4, false, 'connections', false, false, false);
        RAISE EXCEPTION 'Submitted profile privacy remained editable';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
END
$test$;

RESET ROLE;
DO $test$
BEGIN
    IF (SELECT count(*) FROM matrimony.profile_status_history
        WHERE profile_id = current_setting('test.member_submission_id')::uuid AND new_status = 'submitted') <> 1
        OR (SELECT count(*) FROM compliance.audit_events
            WHERE resource_id = current_setting('test.member_submission_id')::uuid AND action_code = 'profile_submitted') <> 1 THEN
        RAISE EXCEPTION 'Submission history or audit event missing or duplicated';
    END IF;
END
$test$;

ROLLBACK;
