\set ON_ERROR_STOP on
BEGIN;

-- The native fixture omits managed Auth relations used by this candidate.
ALTER TABLE auth.users ADD COLUMN IF NOT EXISTS encrypted_password text;
CREATE TABLE IF NOT EXISTS auth.mfa_factors (
    user_id uuid NOT NULL REFERENCES auth.users(id),
    factor_type text NOT NULL,
    status text NOT NULL
);

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at, encrypted_password) VALUES
    ('59170000-0000-4000-a006-000000000001', 'authenticated', 'authenticated', 'founder@example.test', now(), 'synthetic'),
    ('59170000-0000-4000-a006-000000000002', 'authenticated', 'authenticated', 'reviewer@example.test', now(), 'synthetic'),
    ('59170000-0000-4000-a006-000000000003', 'authenticated', 'authenticated', 'member@example.test', now(), 'synthetic'),
    ('59170000-0000-4000-a006-000000000004', 'authenticated', 'authenticated', 'unenrolled@example.test', now(), 'synthetic');

INSERT INTO auth.mfa_factors (user_id, factor_type, status) VALUES
    ('59170000-0000-4000-a006-000000000001', 'totp', 'verified'),
    ('59170000-0000-4000-a006-000000000002', 'totp', 'verified'),
    ('59170000-0000-4000-a006-000000000003', 'totp', 'verified');

INSERT INTO security.founder_operators (account_id) VALUES ('59170000-0000-4000-a006-000000000001');
INSERT INTO security.staff_review_roster (account_id) VALUES
    ('59170000-0000-4000-a006-000000000001'),
    ('59170000-0000-4000-a006-000000000002'),
    ('59170000-0000-4000-a006-000000000004');
INSERT INTO security.roles (code) VALUES ('verifier') ON CONFLICT (code) DO NOTHING;
INSERT INTO security.permissions (code) VALUES ('profile_review') ON CONFLICT (code) DO NOTHING;
INSERT INTO security.role_permissions (role_id, permission_id)
SELECT role.id, permission.id FROM security.roles AS role CROSS JOIN security.permissions AS permission
WHERE role.code = 'verifier' AND permission.code = 'profile_review' ON CONFLICT DO NOTHING;

INSERT INTO matrimony.matrimonial_profiles (subject_account_id, created_by_account_id, display_name, date_of_birth, community_id, status)
SELECT '59170000-0000-4000-a006-000000000003', '59170000-0000-4000-a006-000000000003',
    'Synthetic Member', DATE '1990-01-01', id, 'submitted'
FROM catalog.communities WHERE code = 'lingayat';

DO $test$
BEGIN
    IF has_table_privilege('authenticated', 'security.founder_operators', 'SELECT,INSERT,UPDATE,DELETE')
        OR has_table_privilege('authenticated', 'security.staff_review_roster', 'SELECT,INSERT,UPDATE,DELETE')
        OR has_function_privilege('anon', 'public.sm_founder_review_staff()', 'EXECUTE')
        OR has_function_privilege('anon', 'public.sm_set_founder_review_staff(uuid,uuid,uuid,boolean)', 'EXECUTE')
        OR has_function_privilege('authenticated', 'internal.sm_require_founder_operator()', 'EXECUTE') THEN
        RAISE EXCEPTION 'Unexpected founder workspace privileges';
    END IF;
END
$test$;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    subject uuid;
    method jsonb;
    assurance text;
    founder uuid := '59170000-0000-4000-a006-000000000001';
    reviewer uuid := '59170000-0000-4000-a006-000000000002';
    member uuid := '59170000-0000-4000-a006-000000000003';
    unenrolled uuid := '59170000-0000-4000-a006-000000000004';
    roster record;
    original_token uuid;
BEGIN
    FOR subject, method, assurance IN SELECT * FROM (VALUES
        (founder, '[{"method":"password"}]'::jsonb, 'aal1'),
        (founder, '[{"method":"password"}]'::jsonb, 'aal2'),
        (founder, '[{"method":"otp"},{"method":"totp"}]'::jsonb, 'aal2'),
        (reviewer, '[{"method":"password"},{"method":"totp"}]'::jsonb, 'aal2')
    ) AS cases(account, amr, aal) LOOP
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', subject, 'aal', assurance, 'amr', method)::text, true);
        BEGIN
            PERFORM * FROM public.sm_founder_review_staff();
            RAISE EXCEPTION 'Unauthorized founder roster read';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;

    PERFORM set_config('test.founder_claims', jsonb_build_object('sub', founder, 'aal', 'aal2',
        'amr', '[{"method":"password"},{"method":"totp"}]'::jsonb)::text, true);
    PERFORM set_config('test.reviewer_claims', replace(current_setting('test.founder_claims'), founder::text, reviewer::text), true);
    PERFORM set_config('request.jwt.claims', current_setting('test.founder_claims'), true);
    SELECT * INTO STRICT roster FROM public.sm_founder_review_staff();
    IF roster.account_id IS DISTINCT FROM reviewer OR roster.email IS DISTINCT FROM 'reviewer@example.test'
        OR roster.assigned OR NOT roster.eligible THEN
        RAISE EXCEPTION 'Roster exposed an ineligible account or missed reviewer';
    END IF;
    original_token := roster.state_token;
    FOREACH subject IN ARRAY ARRAY[founder, member, unenrolled] LOOP
        BEGIN
            PERFORM * FROM public.sm_set_founder_review_staff(subject, original_token, NULL, true);
            RAISE EXCEPTION 'Invalid staff account was granted review access';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;

    SELECT * INTO STRICT roster FROM public.sm_set_founder_review_staff(reviewer, original_token, NULL, true);
    IF NOT roster.assigned OR roster.assignment_id IS NULL OR roster.state_token = original_token THEN
        RAISE EXCEPTION 'Staff access grant did not rotate assignment state';
    END IF;
    PERFORM set_config('request.jwt.claims', current_setting('test.reviewer_claims'), true);
    IF public.sm_staff_review_access() ->> 'can_review' IS DISTINCT FROM 'true'
        OR public.sm_claim_staff_profile_review() ->> 'profile_status' IS DISTINCT FROM 'under_review' THEN
        RAISE EXCEPTION 'Existing verified staff session did not receive grant';
    END IF;
    BEGIN
        PERFORM * FROM public.sm_set_founder_review_staff(reviewer, roster.state_token, roster.assignment_id, true);
        RAISE EXCEPTION 'Reviewer modified its own access';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claims', current_setting('test.founder_claims'), true);
    BEGIN
        PERFORM * FROM public.sm_set_founder_review_staff(reviewer, original_token, roster.assignment_id, false);
        RAISE EXCEPTION 'Stale access change succeeded';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    SELECT * INTO STRICT roster FROM public.sm_set_founder_review_staff(reviewer, roster.state_token, roster.assignment_id, false);
    IF roster.assigned OR roster.assignment_id IS NOT NULL THEN
        RAISE EXCEPTION 'Staff access not revoked';
    END IF;
    BEGIN
        PERFORM * FROM public.sm_set_founder_review_staff(reviewer, original_token, NULL, true);
        RAISE EXCEPTION 'Old state replayed after grant and revoke';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    PERFORM set_config('request.jwt.claims', current_setting('test.reviewer_claims'), true);
    BEGIN
        PERFORM public.sm_staff_review_access();
        RAISE EXCEPTION 'The same staff token retained review access after revocation';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
DO $test$
BEGIN
    IF (SELECT count(*) FROM compliance.audit_events WHERE action_code IN (
        'profile_review_permission_granted', 'profile_review_permission_revoked', 'profile_review_released'
    )) <> 3 OR NOT EXISTS (
        SELECT 1 FROM security.profile_reviews AS review
        JOIN matrimony.matrimonial_profiles AS profile ON profile.id = review.profile_id
        WHERE review.decision = 'requeued' AND profile.status = 'submitted' AND profile.version = review.claimed_version + 1
    ) THEN
        RAISE EXCEPTION 'Revocation audit or review queue state incorrect';
    END IF;
END
$test$;

ROLLBACK;
