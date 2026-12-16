\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
VALUES
    ('4b83a510-9562-4cab-a002-000000000001', 'authenticated', 'authenticated', 'draft-owner@example.test', now()),
    ('4b83a510-9562-4cab-a002-000000000002', 'authenticated', 'authenticated', 'draft-other@example.test', now()),
    ('4b83a510-9562-4cab-a002-000000000003', 'authenticated', 'authenticated', 'draft-pending@example.test', NULL),
    ('4b83a510-9562-4cab-a002-000000000004', 'authenticated', 'authenticated', 'draft-restricted@example.test', now());

UPDATE identity.accounts SET status = 'restricted'
WHERE id = '4b83a510-9562-4cab-a002-000000000004';

DO $test$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_proc p
        WHERE p.oid IN (
            'public.sm_member_drafts()'::regprocedure,
            'public.sm_save_member_draft(uuid,integer,text,date,text)'::regprocedure
        ) AND (
            NOT p.prosecdef OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
            OR has_function_privilege('anon', p.oid, 'EXECUTE')
            OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
            OR EXISTS (
                SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) acl
                WHERE acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'
            )
        )
    ) THEN
        RAISE EXCEPTION 'Unexpected draft RPC security settings';
    END IF;
END
$test$;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    draft uuid;
    persisted record;
    scenario record;
    owner uuid := '4b83a510-9562-4cab-a002-000000000001';
    birthday date := DATE '1990-05-01';
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object(
        'sub', owner, 'amr', '[{"method":"password"}]'::jsonb
    )::text, true);

    BEGIN
        PERFORM public.sm_save_member_draft(NULL, NULL, 'Underage', current_date, NULL);
        RAISE EXCEPTION 'Underage profile accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_save_member_draft(NULL, NULL, 'Invalid intro', birthday, repeat('x', 2001));
        RAISE EXCEPTION 'Invalid intro accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM public.sm_member_drafts()) THEN
        RAISE EXCEPTION 'Invalid creation left a draft';
    END IF;

    draft := public.sm_save_member_draft(NULL, NULL, ' Draft member ', birthday, 'Initial intro');
    SELECT * INTO STRICT persisted FROM public.sm_member_drafts();
    IF (persisted.profile_id, persisted.display_name, persisted.birth_date, persisted.about_me,
        persisted.profile_version, persisted.profile_status)
        IS DISTINCT FROM (draft, 'Draft member'::text, birthday, 'Initial intro'::text, 1, 'draft'::text) THEN
        RAISE EXCEPTION 'Draft creation did not persist the expected fields';
    END IF;

    BEGIN
        PERFORM public.sm_save_member_draft(NULL, NULL, 'Duplicate', birthday, NULL);
        RAISE EXCEPTION 'Duplicate self profile accepted';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_save_member_draft(draft, 1, 'Changed DOB', birthday + 1, NULL);
        RAISE EXCEPTION 'Draft birth date changed';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    IF public.sm_save_member_draft(draft, 1, 'Edited member', birthday, NULL) IS DISTINCT FROM draft THEN
        RAISE EXCEPTION 'Draft update returned the wrong ID';
    END IF;
    BEGIN
        PERFORM public.sm_save_member_draft(draft, 1, 'Stale update', birthday, NULL);
        RAISE EXCEPTION 'Stale draft update succeeded';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    SELECT * INTO STRICT persisted FROM public.sm_member_drafts();
    IF (persisted.display_name, persisted.birth_date, persisted.about_me, persisted.profile_version)
        IS DISTINCT FROM ('Edited member'::text, birthday, NULL::text, 2) THEN
        RAISE EXCEPTION 'Draft update or version guard failed';
    END IF;

    FOR scenario IN SELECT * FROM (VALUES
        (owner, 'otp'),
        (owner, NULL),
        ('4b83a510-9562-4cab-a002-000000000002'::uuid, 'password'),
        ('4b83a510-9562-4cab-a002-000000000003'::uuid, 'password'),
        ('4b83a510-9562-4cab-a002-000000000004'::uuid, 'password')
    ) AS cases(subject, method) LOOP
        PERFORM set_config('request.jwt.claims', jsonb_build_object(
            'sub', scenario.subject, 'amr', jsonb_build_array(jsonb_build_object('method', scenario.method))
        )::text, true);
        IF EXISTS (SELECT 1 FROM public.sm_member_drafts()) THEN
            RAISE EXCEPTION 'Unauthorized member draft disclosure';
        END IF;
        BEGIN
            PERFORM public.sm_save_member_draft(draft, 2, 'Denied edit', birthday, NULL);
            RAISE EXCEPTION 'Unauthorized member draft edit';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;

    -- A password session without confirmed email cannot create its own draft either.
    PERFORM set_config('request.jwt.claims',
        '{"sub":"4b83a510-9562-4cab-a002-000000000003","amr":[{"method":"password"}]}', true);
    BEGIN
        PERFORM public.sm_save_member_draft(NULL, NULL, 'Denied creation', birthday, NULL);
        RAISE EXCEPTION 'Unconfirmed member created a draft';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('test.member_draft_id', draft::text, true);
END
$test$;

RESET ROLE;
UPDATE matrimony.matrimonial_profiles SET status = 'correction_required'
WHERE id = current_setting('test.member_draft_id')::uuid;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
    '{"sub":"4b83a510-9562-4cab-a002-000000000001","amr":[{"method":"password"}]}', true);
DO $test$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.sm_member_drafts() WHERE profile_status = 'correction_required') THEN
        RAISE EXCEPTION 'Correction-required draft is unavailable';
    END IF;
    PERFORM public.sm_save_member_draft(current_setting('test.member_draft_id')::uuid, 2,
        'Correction', DATE '1990-05-01', NULL);
END
$test$;

RESET ROLE;
UPDATE matrimony.matrimonial_profiles SET status = 'submitted'
WHERE id = current_setting('test.member_draft_id')::uuid;

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    IF EXISTS (SELECT 1 FROM public.sm_member_drafts()) THEN
        RAISE EXCEPTION 'Submitted profile returned as editable';
    END IF;
    BEGIN
        PERFORM public.sm_save_member_draft(current_setting('test.member_draft_id')::uuid, 3,
            'Denied edit', DATE '1990-05-01', NULL);
        RAISE EXCEPTION 'Submitted profile edited';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
END
$test$;

ROLLBACK;
