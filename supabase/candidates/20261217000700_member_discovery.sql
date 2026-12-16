-- Isolated discovery candidate. Hosted execution requires separate founder approval.
BEGIN;

CREATE INDEX consent_records_current_member_lookup
ON compliance.consent_records (profile_id, account_id, policy_version_id, purpose_code)
WHERE withdrawn_at IS NULL;

CREATE FUNCTION internal.sm_discovery_has_current_consent(p_profile uuid, p_account uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT count(*) = 2 AND coalesce(bool_and(EXISTS (
        SELECT 1 FROM compliance.consent_records AS consent
        WHERE consent.profile_id = p_profile AND consent.account_id = p_account
          AND consent.policy_version_id = policy.id AND consent.purpose_code = policy.policy_type
          AND consent.withdrawn_at IS NULL
    )), false)
    FROM internal.sm_current_member_policies() AS policy
$function$;

CREATE FUNCTION internal.sm_discovery_has_trusted_primary(p_profile uuid, p_account uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT internal.sm_member_photo_bucket_ready() AND EXISTS (
        SELECT 1 FROM media.member_photo_uploads AS upload
        JOIN media.profile_photos AS photo ON photo.id = upload.id AND photo.profile_id = upload.profile_id
        JOIN media.media_assets AS asset ON asset.id = photo.media_asset_id AND asset.owner_account_id = p_account
            AND asset.storage_path = internal.sm_member_photo_path(upload.id, true) AND asset.bucket_id = 'profile-media'
        JOIN storage.objects AS object ON object.bucket_id = asset.bucket_id AND object.name = asset.storage_path
        WHERE upload.profile_id = p_profile AND upload.account_id = p_account AND upload.slot = 0
            AND upload.validated_at IS NOT NULL AND upload.removed_at IS NULL
            AND photo.is_primary AND photo.status = 'approved' AND asset.moderation_status = 'approved'
            AND internal.sm_member_photo_bytes(to_jsonb(object) -> 'metadata') = asset.size_bytes
    )
$function$;

CREATE FUNCTION internal.sm_require_discovery_viewer(p_profile uuid)
RETURNS void LANGUAGE plpgsql STABLE SET search_path TO '' AS $function$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM public.sm_member_entry() AS member
        JOIN matrimony.matrimonial_profiles AS viewer ON viewer.subject_account_id = member.account_id
        JOIN matrimony.partner_preferences AS preference ON preference.profile_id = viewer.id
        JOIN catalog.communities AS community ON community.id = viewer.community_id AND community.code = 'lingayat' AND community.is_active
        WHERE viewer.id = p_profile AND viewer.status = 'active' AND viewer.published_at <= now()
            AND viewer.date_of_birth <= (current_date - interval '18 years')::date
            AND internal.sm_discovery_has_current_consent(viewer.id, viewer.subject_account_id)
            AND internal.sm_discovery_has_trusted_primary(viewer.id, viewer.subject_account_id)
    ) THEN
        RAISE EXCEPTION 'Eligible owned profile required' USING ERRCODE = '42501';
    END IF;
END
$function$;

CREATE FUNCTION internal.sm_discovery_eligible_page(p_profile uuid, p_after uuid, p_size integer, p_city uuid, p_recent_first boolean)
RETURNS TABLE (id uuid, display_name text, age integer, city_id uuid, city_name text, published_at timestamptz)
LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT candidate.id, candidate.display_name, ages.candidate_years, candidate.current_city_id, city.name, candidate.published_at
    FROM matrimony.matrimonial_profiles AS viewer
    JOIN matrimony.partner_preferences AS viewer_preferences ON viewer_preferences.profile_id = viewer.id
    JOIN matrimony.matrimonial_profiles AS candidate ON candidate.community_id = viewer.community_id
        AND candidate.subject_account_id <> viewer.subject_account_id
    JOIN matrimony.partner_preferences AS candidate_preferences ON candidate_preferences.profile_id = candidate.id
    JOIN matrimony.profile_privacy_settings AS privacy ON privacy.profile_id = candidate.id AND privacy.discoverable
    JOIN identity.accounts AS candidate_account ON candidate_account.id = candidate.subject_account_id AND candidate_account.status = 'active'
    JOIN auth.users AS candidate_identity ON candidate_identity.id = candidate.subject_account_id AND candidate_identity.email_confirmed_at IS NOT NULL
    LEFT JOIN catalog.cities AS city ON city.id = candidate.current_city_id
    CROSS JOIN LATERAL (SELECT extract(year FROM age(candidate.date_of_birth))::integer AS candidate_years,
                              extract(year FROM age(viewer.date_of_birth))::integer AS viewer_years) AS ages
    WHERE viewer.id = p_profile AND candidate.status = 'active' AND candidate.published_at <= now()
        AND candidate.date_of_birth <= (current_date - interval '18 years')::date
        AND (p_after IS NULL OR candidate.id > p_after)
        AND (p_city IS NULL OR candidate.current_city_id = p_city)
        AND (viewer_preferences.age_mode <> 'strict'
             OR ages.candidate_years BETWEEN viewer_preferences.minimum_age AND viewer_preferences.maximum_age)
        AND (candidate_preferences.age_mode <> 'strict'
             OR ages.viewer_years BETWEEN candidate_preferences.minimum_age AND candidate_preferences.maximum_age)
        AND internal.sm_discovery_has_current_consent(candidate.id, candidate.subject_account_id)
        AND internal.sm_discovery_has_trusted_primary(candidate.id, candidate.subject_account_id)
        AND NOT EXISTS (SELECT 1 FROM matching.blocks AS block
            WHERE (block.profile_id = viewer.id AND block.target_profile_id = candidate.id)
               OR (block.profile_id = candidate.id AND block.target_profile_id = viewer.id))
    ORDER BY CASE WHEN p_recent_first THEN candidate.published_at END DESC, candidate.id
    LIMIT p_size
$function$;

CREATE FUNCTION public.sm_member_discover(p_profile uuid, p_after uuid DEFAULT NULL, p_limit integer DEFAULT 20, p_city uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    page_size integer := coalesce(p_limit, 20);
BEGIN
    PERFORM internal.sm_require_discovery_viewer(p_profile);
    IF page_size NOT BETWEEN 1 AND 50 THEN
        RAISE EXCEPTION 'Discovery page size must be between 1 and 50' USING ERRCODE = '22023';
    END IF;
    RETURN (
        WITH page AS MATERIALIZED (
            SELECT * FROM internal.sm_discovery_eligible_page(p_profile, p_after, page_size + 1, p_city, false)
        ), visible AS (
            SELECT * FROM page ORDER BY id LIMIT page_size
        )
        SELECT jsonb_build_object(
            'profiles', coalesce(jsonb_agg(jsonb_build_object('id', id, 'display_name', display_name,
                'age', age, 'city_id', city_id, 'city_name', city_name) ORDER BY id), '[]'::jsonb),
            'next_cursor', CASE WHEN (SELECT count(*) FROM page) > page_size THEN (SELECT id FROM visible ORDER BY id DESC LIMIT 1) END
        ) FROM visible
    );
END
$function$;

-- Preserve the legacy signature, grants, projection and newest-first order while enforcing the same session and safety checks.
CREATE OR REPLACE FUNCTION public.sm_discover(p_profile uuid, p_limit integer DEFAULT 20)
RETURNS SETOF jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
BEGIN
    PERFORM internal.sm_require_discovery_viewer(p_profile);
    RETURN QUERY
        SELECT jsonb_build_object('id', eligible.id, 'display_name', eligible.display_name, 'age', eligible.age, 'city_id', eligible.city_id)
        FROM internal.sm_discovery_eligible_page(p_profile, NULL, greatest(1, least(coalesce(p_limit, 20), 50)), NULL, true) AS eligible
        ORDER BY eligible.published_at DESC, eligible.id;
END
$function$;

REVOKE ALL ON FUNCTION internal.sm_discovery_has_current_consent(uuid,uuid), internal.sm_discovery_has_trusted_primary(uuid,uuid),
    internal.sm_require_discovery_viewer(uuid), internal.sm_discovery_eligible_page(uuid,uuid,integer,uuid,boolean)
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_member_discover(uuid,uuid,integer,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_member_discover(uuid,uuid,integer,uuid) TO authenticated;

COMMIT;
