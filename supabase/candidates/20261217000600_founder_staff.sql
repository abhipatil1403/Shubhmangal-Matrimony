-- Isolated candidate. Founder and roster provisioning require a separately approved operator action.
BEGIN;

CREATE TABLE security.founder_operators (
    account_id uuid PRIMARY KEY REFERENCES identity.accounts(id) ON DELETE CASCADE
);
CREATE TABLE security.staff_review_roster (
    account_id uuid PRIMARY KEY REFERENCES identity.accounts(id) ON DELETE CASCADE,
    state_token uuid NOT NULL DEFAULT gen_random_uuid()
);
ALTER TABLE security.founder_operators ENABLE ROW LEVEL SECURITY;
ALTER TABLE security.staff_review_roster ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE security.founder_operators, security.staff_review_roster FROM PUBLIC, anon, authenticated;

ALTER TABLE security.profile_reviews DROP CONSTRAINT profile_reviews_decision_check;
ALTER TABLE security.profile_reviews ADD CONSTRAINT profile_reviews_decision_check
    CHECK (decision IN ('correction_required', 'approve', 'requeued'));

CREATE FUNCTION internal.sm_require_founder_operator()
RETURNS uuid
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
    founder uuid;
    claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
BEGIN
    IF claims ->> 'aal' IS DISTINCT FROM 'aal2'
        OR NOT coalesce(claims -> 'amr' @> '[{"method":"totp"}]'::jsonb, false) THEN
        RAISE EXCEPTION 'Verified TOTP session required' USING ERRCODE = '42501';
    END IF;
    SELECT member.account_id INTO founder FROM public.sm_member_entry() AS member;
    PERFORM 1 FROM security.founder_operators AS operator
    JOIN identity.accounts AS account ON account.id = operator.account_id
    WHERE operator.account_id = founder AND account.status = 'active'
      AND EXISTS (SELECT 1 FROM auth.mfa_factors AS factor WHERE factor.user_id = founder
                  AND factor.factor_type = 'totp' AND factor.status = 'verified')
    FOR SHARE OF operator, account;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Founder permission required' USING ERRCODE = '42501';
    END IF;
    RETURN founder;
END
$function$;

CREATE FUNCTION internal.sm_founder_verifier_role()
RETURNS uuid
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
    verifier uuid;
BEGIN
    SELECT role.id INTO verifier FROM security.roles AS role
    JOIN security.role_permissions AS scope ON scope.role_id = role.id
    JOIN security.permissions AS permission ON permission.id = scope.permission_id
    WHERE role.code = 'verifier' AND permission.code = 'profile_review'
      AND (SELECT count(*) FROM security.role_permissions WHERE role_id = role.id) = 1;
    IF verifier IS NULL THEN
        RAISE EXCEPTION 'Verifier role is not configured with its exact permission' USING ERRCODE = '55000';
    END IF;
    RETURN verifier;
END
$function$;

CREATE FUNCTION internal.sm_founder_review_staff_state(p_verifier uuid, p_account uuid)
RETURNS TABLE (
    account_id uuid, display_name text, email text, eligible boolean, assigned boolean,
    state_token uuid, assignment_id uuid
)
LANGUAGE plpgsql
STABLE
SET search_path TO ''
AS $function$
BEGIN
    RETURN QUERY
    SELECT account.id, account.display_name, auth_user.email::text, state.eligible, assignment.id IS NOT NULL,
           roster.state_token, assignment.id
    FROM security.staff_review_roster AS roster
    JOIN identity.accounts AS account ON account.id = roster.account_id
    JOIN auth.users AS auth_user ON auth_user.id = account.id
    CROSS JOIN LATERAL (SELECT account.status = 'active' AND auth_user.email_confirmed_at IS NOT NULL
        AND nullif(auth_user.email, '') IS NOT NULL AND nullif(auth_user.encrypted_password, '') IS NOT NULL
        AND EXISTS (SELECT 1 FROM auth.mfa_factors AS factor WHERE factor.user_id = account.id
                    AND factor.factor_type = 'totp' AND factor.status = 'verified') AS eligible) AS state
    LEFT JOIN LATERAL (
        SELECT active_assignment.id FROM security.role_assignments AS active_assignment
        WHERE active_assignment.account_id = account.id AND active_assignment.role_id = p_verifier
          AND active_assignment.revoked_at IS NULL
        ORDER BY active_assignment.id LIMIT 1
    ) AS assignment ON true
    WHERE (p_account IS NULL OR account.id = p_account)
      AND NOT EXISTS (SELECT 1 FROM security.founder_operators AS operator WHERE operator.account_id = account.id)
      AND (state.eligible OR assignment.id IS NOT NULL)
    ORDER BY lower(account.display_name), account.id;
END
$function$;

CREATE FUNCTION public.sm_founder_review_staff()
RETURNS TABLE (
    account_id uuid, display_name text, email text, eligible boolean, assigned boolean,
    state_token uuid, assignment_id uuid
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
    PERFORM internal.sm_require_founder_operator();
    RETURN QUERY SELECT * FROM internal.sm_founder_review_staff_state(internal.sm_founder_verifier_role(), NULL);
END
$function$;

CREATE FUNCTION public.sm_set_founder_review_staff(p_account uuid, p_state_token uuid, p_assignment uuid, p_grant boolean)
RETURNS TABLE (
    account_id uuid, display_name text, email text, eligible boolean, assigned boolean,
    state_token uuid, assignment_id uuid
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    founder uuid := internal.sm_require_founder_operator();
    verifier uuid;
    target record;
    former_review security.profile_reviews;
BEGIN
    IF p_account IS NULL OR p_state_token IS NULL OR p_grant IS NULL THEN
        RAISE EXCEPTION 'Account, current state and requested change are required' USING ERRCODE = '22023';
    END IF;
    IF p_account = founder OR EXISTS (SELECT 1 FROM security.founder_operators AS operator WHERE operator.account_id = p_account) THEN
        RAISE EXCEPTION 'Founder access cannot be changed here' USING ERRCODE = '42501';
    END IF;

    -- This lock also waits for in-flight staff review actions holding a share lock.
    PERFORM 1 FROM identity.accounts AS account
    JOIN security.staff_review_roster AS roster ON roster.account_id = account.id
    WHERE account.id = p_account FOR UPDATE OF account, roster;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Staff roster membership required' USING ERRCODE = '42501';
    END IF;
    LOCK TABLE security.roles, security.permissions, security.role_permissions IN SHARE MODE;
    verifier := internal.sm_founder_verifier_role();
    IF (SELECT count(*) FROM security.role_assignments AS assignment
        WHERE assignment.account_id = p_account AND assignment.role_id = verifier AND assignment.revoked_at IS NULL) > 1
        OR EXISTS (
            SELECT 1 FROM security.role_assignments AS assignment
            JOIN security.role_permissions AS scope ON scope.role_id = assignment.role_id
            JOIN security.permissions AS permission ON permission.id = scope.permission_id
            WHERE assignment.account_id = p_account AND assignment.role_id <> verifier AND assignment.revoked_at IS NULL
              AND permission.code = 'profile_review'
        ) THEN
        RAISE EXCEPTION 'Conflicting profile review assignments require operator reconciliation' USING ERRCODE = '55000';
    END IF;

    SELECT * INTO target FROM internal.sm_founder_review_staff_state(verifier, p_account);
    IF NOT FOUND OR (p_grant AND NOT target.eligible) THEN
        RAISE EXCEPTION 'Verified eligible staff account required' USING ERRCODE = '42501';
    END IF;
    IF target.state_token IS DISTINCT FROM p_state_token OR target.assignment_id IS DISTINCT FROM p_assignment THEN
        RAISE EXCEPTION 'Staff access changed; reload the roster' USING ERRCODE = '40001';
    END IF;
    IF p_grant = target.assigned THEN
        RETURN QUERY SELECT * FROM internal.sm_founder_review_staff_state(verifier, p_account);
        RETURN;
    END IF;

    IF p_grant THEN
        INSERT INTO security.role_assignments (account_id, role_id) VALUES (p_account, verifier);
    ELSE
        UPDATE security.role_assignments SET revoked_at = clock_timestamp() WHERE id = p_assignment;
        UPDATE security.profile_reviews SET decision = 'requeued', decided_at = clock_timestamp()
        WHERE reviewer_id = p_account AND decided_at IS NULL RETURNING * INTO former_review;
        IF FOUND THEN
            UPDATE matrimony.matrimonial_profiles SET status = 'submitted', version = version + 1, updated_at = now()
            WHERE id = former_review.profile_id AND status = 'under_review' AND version = former_review.claimed_version;
            IF FOUND THEN
                INSERT INTO matrimony.profile_status_history (profile_id, actor_account_id, previous_status, new_status, reason)
                VALUES (former_review.profile_id, founder, 'under_review', 'submitted', 'reviewer_access_revoked');
            END IF;
            INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id, reason_code)
            VALUES (founder, 'profile_review_released', 'profile', former_review.profile_id, 'reviewer_access_revoked');
        END IF;
    END IF;
    UPDATE security.staff_review_roster AS roster SET state_token = gen_random_uuid() WHERE roster.account_id = p_account;
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (founder, CASE WHEN p_grant THEN 'profile_review_permission_granted' ELSE 'profile_review_permission_revoked' END,
        'account', p_account);
    RETURN QUERY SELECT * FROM internal.sm_founder_review_staff_state(verifier, p_account);
END
$function$;

REVOKE ALL ON FUNCTION internal.sm_require_founder_operator(), internal.sm_founder_verifier_role(),
    internal.sm_founder_review_staff_state(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_founder_review_staff(),
    public.sm_set_founder_review_staff(uuid, uuid, uuid, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_founder_review_staff(),
    public.sm_set_founder_review_staff(uuid, uuid, uuid, boolean) TO authenticated;

COMMIT;
