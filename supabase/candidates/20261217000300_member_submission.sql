-- Isolated member submission candidate. Apply only after separate founder approval.
BEGIN;

CREATE FUNCTION internal.sm_lock_member_submission_profile(p_profile uuid)
RETURNS TABLE (member_id uuid, profile_version integer, profile_status text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
    SELECT account_id INTO member_id FROM public.sm_member_entry();
    IF member_id IS NULL THEN
        RAISE EXCEPTION 'Verified active member required' USING ERRCODE = '42501';
    END IF;
    PERFORM 1 FROM identity.accounts WHERE id = member_id AND status = 'active' FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active account required' USING ERRCODE = '42501';
    END IF;
    SELECT p.version, p.status INTO profile_version, profile_status
    FROM matrimony.matrimonial_profiles AS p
    WHERE p.id = p_profile AND p.subject_account_id = member_id
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;
    RETURN NEXT;
END
$function$;

CREATE FUNCTION internal.sm_current_member_policies()
RETURNS TABLE (id uuid, policy_type text, version text, content_reference text, content_hash text)
LANGUAGE sql
STABLE
SET search_path TO ''
AS $function$
    SELECT latest.id, required.kind, latest.version, latest.content_reference, latest.content_hash
    FROM (VALUES ('privacy'), ('terms')) AS required(kind)
    CROSS JOIN LATERAL (
        SELECT p.id, p.version, p.content_reference, p.content_hash,
               count(*) OVER (PARTITION BY p.effective_at) AS version_count
        FROM compliance.policy_versions AS p
        WHERE p.policy_type = required.kind AND p.effective_at <= now()
        ORDER BY p.effective_at DESC
        LIMIT 1
    ) AS latest
    WHERE latest.version_count = 1
$function$;

CREATE FUNCTION public.sm_member_onboarding_catalog(p_city_query text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    city_query text := lower(btrim(coalesce(p_city_query, '')));
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.sm_member_entry()) THEN
        RAISE EXCEPTION 'Verified active member required' USING ERRCODE = '42501';
    END IF;
    IF length(city_query) > 80 THEN
        RAISE EXCEPTION 'City search is too long' USING ERRCODE = '22023';
    END IF;
    RETURN jsonb_build_object(
        'languages', (
            SELECT coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'name', l.name)
                                    ORDER BY l.name, l.id), '[]'::jsonb)
            FROM catalog.languages AS l
        ),
        'cities', (
            SELECT coalesce(jsonb_agg(to_jsonb(result) ORDER BY result.name, result.district, result.state, result.id), '[]'::jsonb)
            FROM (
                SELECT c.id, c.name, d.name AS district, s.name AS state
                FROM catalog.cities AS c
                JOIN catalog.districts AS d ON d.id = c.district_id
                JOIN catalog.states AS s ON s.id = d.state_id
                JOIN catalog.countries AS n ON n.id = s.country_id
                WHERE n.code = 'IN' AND length(city_query) >= 2 AND strpos(lower(c.name), city_query) > 0
                ORDER BY c.name, d.name, s.name, c.id
                LIMIT 30
            ) AS result
        )
    );
END
$function$;

CREATE FUNCTION public.sm_member_submission(p_profile uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    result jsonb;
BEGIN
    SELECT jsonb_build_object(
        'profile_status', p.status,
        'profile_version', p.version,
        'basics_complete', p.gender_code IS NOT NULL AND p.marital_status IS NOT NULL
            AND p.mother_tongue_id IS NOT NULL AND p.current_city_id IS NOT NULL,
        'basics', jsonb_build_object(
            'gender', p.gender_code, 'marital_status', p.marital_status,
            'mother_tongue_id', p.mother_tongue_id, 'mother_tongue_name', language.name,
            'city_id', p.current_city_id, 'city_name', city.name, 'height_cm', p.height_cm
        ),
        'privacy', jsonb_build_object(
            'discoverable', coalesce(privacy.discoverable, false),
            'photo_visibility', coalesce(privacy.photo_visibility, 'connections'),
            'income_visible', coalesce(privacy.income_visible, false),
            'family_visible', coalesce(privacy.family_visible, false),
            'activity_visible', coalesce(privacy.activity_visible, false)
        ),
        'policies_available', policy.available,
        'policies', policy.items
    ) INTO result
    FROM public.sm_member_entry() AS member
    JOIN matrimony.matrimonial_profiles AS p ON p.subject_account_id = member.account_id
    LEFT JOIN matrimony.profile_privacy_settings AS privacy ON privacy.profile_id = p.id
    LEFT JOIN catalog.languages AS language ON language.id = p.mother_tongue_id
    LEFT JOIN catalog.cities AS city ON city.id = p.current_city_id
    CROSS JOIN LATERAL (
        SELECT count(*) = 2 AS available,
               coalesce(jsonb_agg(jsonb_build_object(
                   'policy_id', current_policy.id, 'policy_type', current_policy.policy_type,
                   'version', current_policy.version, 'content_reference', current_policy.content_reference,
                   'content_hash', current_policy.content_hash,
                   'accepted', EXISTS (
                       SELECT 1 FROM compliance.consent_records AS c
                       WHERE c.account_id = member.account_id AND c.profile_id = p.id
                         AND c.policy_version_id = current_policy.id AND c.purpose_code = current_policy.policy_type
                         AND c.withdrawn_at IS NULL
                   )
               ) ORDER BY current_policy.policy_type), '[]'::jsonb) AS items
        FROM internal.sm_current_member_policies() AS current_policy
    ) AS policy
    WHERE p.id = p_profile AND p.status IN ('draft', 'correction_required', 'submitted');
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;
    RETURN result;
END
$function$;

CREATE FUNCTION public.sm_save_member_onboarding_basics(
    p_profile uuid, p_version integer, p_gender text, p_marital text,
    p_language uuid, p_city uuid, p_height integer
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    profile record;
BEGIN
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(p_profile);
    IF profile.profile_status NOT IN ('draft', 'correction_required') OR profile.profile_version IS DISTINCT FROM p_version THEN
        RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE = '40001';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM catalog.languages WHERE id = p_language) OR NOT EXISTS (
        SELECT 1 FROM catalog.cities AS c
        JOIN catalog.districts AS d ON d.id = c.district_id
        JOIN catalog.states AS s ON s.id = d.state_id
        JOIN catalog.countries AS n ON n.id = s.country_id
        WHERE c.id = p_city AND n.code = 'IN'
    ) THEN
        RAISE EXCEPTION 'Invalid catalog choice' USING ERRCODE = '22023';
    END IF;
    RETURN public.sm_update_draft_basics(p_profile, p_version, p_gender, p_marital, p_language, p_city, p_height);
END
$function$;

CREATE FUNCTION public.sm_accept_member_policy(p_profile uuid, p_policy uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    profile record;
BEGIN
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(p_profile);
    IF profile.profile_status NOT IN ('draft', 'correction_required') THEN
        RAISE EXCEPTION 'Profile not editable' USING ERRCODE = '40001';
    END IF;
    -- Keep policy publication from changing the current version between validation and recording.
    LOCK TABLE compliance.policy_versions IN SHARE MODE;
    IF NOT EXISTS (SELECT 1 FROM internal.sm_current_member_policies() WHERE id = p_policy) THEN
        RAISE EXCEPTION 'Policy version is not current' USING ERRCODE = '22023';
    END IF;
    PERFORM public.sm_record_onboarding_consent(p_profile, p_policy);
END
$function$;

CREATE FUNCTION public.sm_set_member_draft_privacy(
    p_profile uuid, p_version integer, p_discoverable boolean, p_photo_visibility text,
    p_income_visible boolean, p_family_visible boolean, p_activity_visible boolean
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    profile record;
    updated_version integer;
BEGIN
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(p_profile);
    IF profile.profile_status NOT IN ('draft', 'correction_required') OR profile.profile_version IS DISTINCT FROM p_version THEN
        RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE = '40001';
    END IF;
    IF p_discoverable IS NULL OR p_income_visible IS NULL OR p_family_visible IS NULL OR p_activity_visible IS NULL
        OR p_photo_visibility IS NULL OR p_photo_visibility NOT IN ('eligible', 'connections', 'approved_requests') THEN
        RAISE EXCEPTION 'Invalid privacy settings' USING ERRCODE = '22023';
    END IF;

    INSERT INTO matrimony.profile_privacy_settings
        (profile_id, discoverable, photo_visibility, income_visible, family_visible, activity_visible)
    VALUES (p_profile, p_discoverable, p_photo_visibility, p_income_visible, p_family_visible, p_activity_visible)
    ON CONFLICT (profile_id) DO UPDATE SET
        discoverable = excluded.discoverable, photo_visibility = excluded.photo_visibility,
        income_visible = excluded.income_visible, family_visible = excluded.family_visible,
        activity_visible = excluded.activity_visible;
    UPDATE matrimony.matrimonial_profiles SET version = version + 1, updated_at = now()
    WHERE id = p_profile RETURNING version INTO updated_version;
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (profile.member_id, 'profile_privacy_updated', 'profile', p_profile);
    RETURN updated_version;
END
$function$;

CREATE FUNCTION public.sm_submit_member_profile(p_profile uuid, p_version integer)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    profile record;
    updated_version integer;
BEGIN
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(p_profile);
    IF profile.profile_status = 'submitted' AND profile.profile_version::bigint = p_version::bigint + 1 THEN
        RETURN profile.profile_version;
    END IF;
    IF profile.profile_status NOT IN ('draft', 'correction_required') OR profile.profile_version IS DISTINCT FROM p_version THEN
        RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE = '40001';
    END IF;

    LOCK TABLE compliance.policy_versions IN SHARE MODE;
    IF (SELECT count(*) FROM internal.sm_current_member_policies()) <> 2 THEN
        RAISE EXCEPTION 'Current policy documents unavailable' USING ERRCODE = '55000';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM matrimony.matrimonial_profiles AS p
        WHERE p.id = p_profile AND p.date_of_birth <= (current_date - interval '18 years')::date
          AND p.gender_code IS NOT NULL AND p.marital_status IS NOT NULL
          AND p.current_city_id IS NOT NULL AND p.mother_tongue_id IS NOT NULL
    ) OR EXISTS (
        SELECT 1 FROM internal.sm_current_member_policies() AS policy
        WHERE NOT EXISTS (
            SELECT 1 FROM compliance.consent_records AS c
            WHERE c.profile_id = p_profile AND c.account_id = profile.member_id
              AND c.policy_version_id = policy.id AND c.purpose_code = policy.policy_type AND c.withdrawn_at IS NULL
        )
    ) THEN
        RAISE EXCEPTION 'Incomplete adult profile or consent' USING ERRCODE = '22023';
    END IF;

    PERFORM public.sm_submit_profile(p_profile);
    INSERT INTO matrimony.profile_status_history (profile_id, actor_account_id, previous_status, new_status)
    VALUES (p_profile, profile.member_id, profile.profile_status, 'submitted');
    SELECT p.version INTO STRICT updated_version FROM matrimony.matrimonial_profiles AS p WHERE p.id = p_profile;
    RETURN updated_version;
END
$function$;

REVOKE ALL ON FUNCTION internal.sm_lock_member_submission_profile(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.sm_current_member_policies() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_member_onboarding_catalog(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_member_submission(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_save_member_onboarding_basics(uuid, integer, text, text, uuid, uuid, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_accept_member_policy(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_set_member_draft_privacy(uuid, integer, boolean, text, boolean, boolean, boolean) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_submit_member_profile(uuid, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_member_onboarding_catalog(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_member_submission(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_save_member_onboarding_basics(uuid, integer, text, text, uuid, uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_accept_member_policy(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_set_member_draft_privacy(uuid, integer, boolean, text, boolean, boolean, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_submit_member_profile(uuid, integer) TO authenticated;

-- Superseded writes remain callable by the definer-owned wrappers. Direct access would
-- let a member skip the password-session, ownership, version or current-consent checks.
REVOKE EXECUTE ON FUNCTION public.sm_create_self_profile(text, date) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sm_update_draft_intro(uuid, integer, text, text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sm_update_draft_basics(uuid, integer, text, text, uuid, uuid, integer) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sm_record_onboarding_consent(uuid, uuid) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sm_submit_profile(uuid) FROM authenticated;

COMMIT;
