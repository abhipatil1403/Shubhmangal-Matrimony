-- M02 review draft. Promote only after live reconciliation and founder approval.
-- Tests must cover the meaning of published_at and the two preference rows first.
BEGIN;

CREATE OR REPLACE FUNCTION public.sm_discover(p_profile uuid, p_limit integer DEFAULT 20)
RETURNS SETOF jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
    IF NOT internal.sm_owns_profile(p_profile) THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM matrimony.matrimonial_profiles viewer
        WHERE viewer.id = p_profile
          AND viewer.status = 'active'
          AND viewer.published_at <= now()
          AND viewer.date_of_birth <= (current_date - interval '18 years')::date
    ) THEN
        RAISE EXCEPTION 'Active adult profile required' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    SELECT jsonb_build_object(
        'id', candidate.id,
        'display_name', candidate.display_name,
        'age', ages.candidate_years,
        'city_id', candidate.current_city_id
    )
    FROM matrimony.matrimonial_profiles viewer
    JOIN matrimony.matrimonial_profiles candidate
      ON candidate.community_id = viewer.community_id
     AND candidate.subject_account_id <> viewer.subject_account_id
    JOIN identity.accounts candidate_account ON candidate_account.id = candidate.subject_account_id
    JOIN matrimony.profile_privacy_settings privacy ON privacy.profile_id = candidate.id
    JOIN matrimony.partner_preferences viewer_preferences ON viewer_preferences.profile_id = viewer.id
    JOIN matrimony.partner_preferences candidate_preferences ON candidate_preferences.profile_id = candidate.id
    CROSS JOIN LATERAL (
        SELECT date_part('year', age(candidate.date_of_birth)) AS candidate_years,
               date_part('year', age(viewer.date_of_birth)) AS viewer_years
    ) ages
    WHERE viewer.id = p_profile
      AND candidate_account.status = 'active'
      AND candidate.status = 'active'
      AND candidate.published_at <= now()
      AND candidate.date_of_birth <= (current_date - interval '18 years')::date
      AND privacy.discoverable
      AND (viewer_preferences.age_mode <> 'strict'
           OR ages.candidate_years BETWEEN viewer_preferences.minimum_age AND viewer_preferences.maximum_age)
      AND (candidate_preferences.age_mode <> 'strict'
           OR ages.viewer_years BETWEEN candidate_preferences.minimum_age AND candidate_preferences.maximum_age)
      AND NOT EXISTS (
          SELECT 1
          FROM matching.blocks block
          WHERE (block.profile_id = viewer.id AND block.target_profile_id = candidate.id)
             OR (block.profile_id = candidate.id AND block.target_profile_id = viewer.id)
      )
    ORDER BY candidate.published_at DESC, candidate.id
    LIMIT greatest(1, least(coalesce(p_limit, 20), 50));
END;
$function$;

REVOKE ALL ON FUNCTION public.sm_discover(uuid, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_discover(uuid, integer) TO authenticated;

-- A review run rolls back. A reviewed forward migration needs its own commit boundary.
ROLLBACK;
