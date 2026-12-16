-- Isolated staff review candidate. Hosted execution requires separate founder approval.
BEGIN;

CREATE TABLE security.profile_reviews (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE,
    reviewer_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
    claimed_version integer NOT NULL,
    claimed_at timestamptz NOT NULL DEFAULT now(),
    decision text CHECK (decision IN ('correction_required', 'approve')),
    reason text CHECK (reason IN ('profile_information', 'profile_photograph', 'policy_consent')),
    decided_at timestamptz,
    UNIQUE (profile_id, claimed_version),
    CHECK ((decision IS NULL) = (decided_at IS NULL)),
    CHECK ((decision IS NOT DISTINCT FROM 'correction_required') = (reason IS NOT NULL))
);
ALTER TABLE security.profile_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE security.profile_reviews FROM PUBLIC, anon, authenticated;
CREATE UNIQUE INDEX profile_reviews_open_profile ON security.profile_reviews (profile_id) WHERE decided_at IS NULL;
CREATE UNIQUE INDEX profile_reviews_open_reviewer ON security.profile_reviews (reviewer_id) WHERE decided_at IS NULL;

CREATE FUNCTION internal.sm_require_profile_reviewer()
RETURNS uuid
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
    reviewer uuid;
    claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
BEGIN
    IF claims ->> 'aal' IS DISTINCT FROM 'aal2'
        OR NOT coalesce(claims -> 'amr' @> '[{"method":"totp"}]'::jsonb, false) THEN
        RAISE EXCEPTION 'Verified TOTP session required' USING ERRCODE = '42501';
    END IF;
    SELECT account_id INTO reviewer FROM public.sm_member_entry();
    PERFORM 1 FROM identity.accounts WHERE id = reviewer AND status = 'active' FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active reviewer required' USING ERRCODE = '42501';
    END IF;
    PERFORM 1
    FROM security.role_assignments AS assignment
    JOIN security.roles AS role ON role.id = assignment.role_id
    JOIN security.role_permissions AS scope ON scope.role_id = role.id
    JOIN security.permissions AS permission ON permission.id = scope.permission_id
    WHERE assignment.account_id = reviewer AND assignment.revoked_at IS NULL
      AND assignment.granted_at <= now() AND permission.code = 'profile_review'
    ORDER BY assignment.id LIMIT 1
    FOR SHARE OF assignment, role, scope, permission;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Profile review permission required' USING ERRCODE = '42501';
    END IF;
    RETURN reviewer;
END
$function$;

CREATE FUNCTION internal.sm_staff_review_summary(p_review security.profile_reviews, p_profile matrimony.matrimonial_profiles)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path TO ''
AS $function$
    SELECT jsonb_build_object('review_id', p_review.id, 'profile_id', p_profile.id,
        'profile_version', p_profile.version, 'profile_status', p_profile.status,
        'display_name', p_profile.display_name, 'claimed_at', p_review.claimed_at)
$function$;

CREATE FUNCTION public.sm_staff_review_access()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
    PERFORM internal.sm_require_profile_reviewer();
    RETURN '{"can_review":true}'::jsonb;
END
$function$;

CREATE FUNCTION public.sm_claim_staff_profile_review()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    reviewer uuid := internal.sm_require_profile_reviewer();
    profile matrimony.matrimonial_profiles;
    review security.profile_reviews;
BEGIN
    -- Serialize claims by this reviewer before testing for an existing open assignment.
    PERFORM pg_advisory_xact_lock(hashtextextended(reviewer::text, 394893));
    SELECT r.* INTO review FROM security.profile_reviews AS r
    WHERE r.reviewer_id = reviewer AND r.decided_at IS NULL;
    IF FOUND THEN
        SELECT p.* INTO STRICT profile FROM matrimony.matrimonial_profiles AS p WHERE p.id = review.profile_id;
        RETURN internal.sm_staff_review_summary(review, profile);
    END IF;

    SELECT p.* INTO profile FROM matrimony.matrimonial_profiles AS p
    JOIN identity.accounts AS subject ON subject.id = p.subject_account_id
    WHERE p.status = 'submitted' AND subject.status = 'active' AND subject.id <> reviewer
    ORDER BY p.updated_at, p.id LIMIT 1 FOR UPDATE OF p SKIP LOCKED;
    IF NOT FOUND THEN
        RETURN NULL;
    END IF;
    UPDATE matrimony.matrimonial_profiles
    SET status = 'under_review', version = version + 1, updated_at = now()
    WHERE id = profile.id RETURNING * INTO profile;
    INSERT INTO security.profile_reviews AS r (profile_id, reviewer_id, claimed_version)
    VALUES (profile.id, reviewer, profile.version) RETURNING r.* INTO review;
    INSERT INTO matrimony.profile_status_history (profile_id, actor_account_id, previous_status, new_status)
    VALUES (profile.id, reviewer, 'submitted', 'under_review');
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (reviewer, 'profile_review_claimed', 'profile', profile.id);
    RETURN internal.sm_staff_review_summary(review, profile);
END
$function$;

CREATE FUNCTION public.sm_staff_profile_reviews()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    reviewer uuid := internal.sm_require_profile_reviewer();
BEGIN
    RETURN (
        SELECT coalesce(jsonb_agg(internal.sm_staff_review_summary(r, p) ORDER BY r.claimed_at), '[]'::jsonb)
        FROM security.profile_reviews AS r
        JOIN matrimony.matrimonial_profiles AS p ON p.id = r.profile_id
        WHERE r.reviewer_id = reviewer AND r.decided_at IS NULL AND p.status = 'under_review'
    );
END
$function$;

CREATE FUNCTION public.sm_staff_profile_review(p_review uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    reviewer uuid := internal.sm_require_profile_reviewer();
    result jsonb;
    reviewed_profile uuid;
BEGIN
    SELECT p.id, internal.sm_staff_review_summary(r, p) || jsonb_build_object(
        'age', extract(year FROM age(p.date_of_birth)), 'gender', p.gender_code,
        'marital_status', p.marital_status, 'mother_tongue', language.name, 'city', city.name, 'about', p.about_me,
        'approved_primary_photo', EXISTS (
            SELECT 1 FROM media.profile_photos AS photo
            JOIN media.media_assets AS asset ON asset.id = photo.media_asset_id AND asset.bucket_id = photo.bucket_id
            JOIN storage.buckets AS bucket ON bucket.id = asset.bucket_id AND NOT bucket.public
            JOIN storage.objects AS object ON object.bucket_id = asset.bucket_id AND object.name = asset.storage_path
            WHERE photo.profile_id = p.id AND photo.is_primary AND photo.status = 'approved'
              AND asset.owner_account_id = p.subject_account_id AND asset.moderation_status = 'approved'
        )) INTO reviewed_profile, result
    FROM security.profile_reviews AS r
    JOIN matrimony.matrimonial_profiles AS p ON p.id = r.profile_id
    LEFT JOIN catalog.languages AS language ON language.id = p.mother_tongue_id
    LEFT JOIN catalog.cities AS city ON city.id = p.current_city_id
    WHERE r.id = p_review AND r.reviewer_id = reviewer AND r.decided_at IS NULL AND p.status = 'under_review';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review assignment required' USING ERRCODE = '42501';
    END IF;
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (reviewer, 'profile_review_read', 'profile', reviewed_profile);
    RETURN result;
END
$function$;

CREATE FUNCTION public.sm_decide_staff_profile_review(p_review uuid, p_version integer, p_decision text, p_reason text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    reviewer uuid := internal.sm_require_profile_reviewer();
    review security.profile_reviews;
    profile matrimony.matrimonial_profiles;
    subject uuid;
    current_policies integer;
    policy record;
    new_status text;
BEGIN
    IF p_decision = 'approve' AND p_reason IS NULL THEN
        new_status := 'active';
    ELSIF p_decision = 'correction_required' AND p_reason IN ('profile_information', 'profile_photograph', 'policy_consent') THEN
        new_status := 'correction_required';
    ELSE
        RAISE EXCEPTION 'Invalid review decision' USING ERRCODE = '22023';
    END IF;

    PERFORM pg_advisory_xact_lock(hashtextextended(reviewer::text, 394893));

    SELECT r.* INTO review FROM security.profile_reviews AS r
    WHERE r.id = p_review AND r.reviewer_id = reviewer FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review assignment required' USING ERRCODE = '42501';
    END IF;
    IF review.claimed_version IS DISTINCT FROM p_version OR (review.decided_at IS NOT NULL AND
        (review.decision IS DISTINCT FROM p_decision OR review.reason IS DISTINCT FROM p_reason)) THEN
        RAISE EXCEPTION 'Review version conflict' USING ERRCODE = '40001';
    END IF;
    IF review.decided_at IS NOT NULL THEN
        RETURN jsonb_build_object('profile_id', review.profile_id, 'profile_version', p_version + 1, 'profile_status', new_status);
    END IF;

    SELECT p.subject_account_id INTO subject FROM matrimony.matrimonial_profiles AS p WHERE p.id = review.profile_id;
    PERFORM 1 FROM identity.accounts AS a WHERE a.id = subject AND a.status = 'active' AND a.id <> reviewer FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active subject account required' USING ERRCODE = '42501';
    END IF;
    SELECT p.* INTO profile FROM matrimony.matrimonial_profiles AS p WHERE p.id = review.profile_id FOR UPDATE;
    IF profile.status IS DISTINCT FROM 'under_review' OR profile.version IS DISTINCT FROM p_version
        OR profile.subject_account_id IS DISTINCT FROM subject THEN
        RAISE EXCEPTION 'Profile changed since claim' USING ERRCODE = '40001';
    END IF;

    IF new_status = 'active' THEN
        IF profile.date_of_birth > (current_date - interval '18 years')::date OR profile.gender_code IS NULL
            OR profile.marital_status IS NULL OR profile.mother_tongue_id IS NULL OR profile.current_city_id IS NULL THEN
            RAISE EXCEPTION 'Incomplete adult profile' USING ERRCODE = '22023';
        END IF;
        PERFORM 1 FROM auth.users WHERE id = subject AND email_confirmed_at IS NOT NULL FOR SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Verified subject required' USING ERRCODE = '42501';
        END IF;
        PERFORM 1 FROM catalog.communities WHERE id = profile.community_id AND code = 'lingayat' AND is_active FOR SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Active community required' USING ERRCODE = '22023';
        END IF;
        PERFORM 1 FROM matrimony.profile_privacy_settings AS privacy
        JOIN matrimony.partner_preferences AS preference ON preference.profile_id = privacy.profile_id
        WHERE privacy.profile_id = profile.id FOR SHARE OF privacy, preference;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Profile privacy and preferences required' USING ERRCODE = '22023';
        END IF;
        LOCK TABLE compliance.policy_versions IN SHARE MODE;
        current_policies := 0;
        FOR policy IN SELECT * FROM internal.sm_current_member_policies() LOOP
            PERFORM 1 FROM compliance.consent_records AS c
            WHERE c.profile_id = profile.id AND c.account_id = subject AND c.policy_version_id = policy.id
              AND c.purpose_code = policy.policy_type AND c.withdrawn_at IS NULL FOR SHARE;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'Current consent required' USING ERRCODE = '22023';
            END IF;
            current_policies := current_policies + 1;
        END LOOP;
        IF current_policies <> 2 THEN
            RAISE EXCEPTION 'Current policy documents unavailable' USING ERRCODE = '55000';
        END IF;
        PERFORM 1 FROM media.profile_photos AS photo
        JOIN media.media_assets AS asset ON asset.id = photo.media_asset_id AND asset.bucket_id = photo.bucket_id
        JOIN storage.buckets AS bucket ON bucket.id = asset.bucket_id AND NOT bucket.public
        JOIN storage.objects AS object ON object.bucket_id = asset.bucket_id AND object.name = asset.storage_path
        WHERE photo.profile_id = profile.id AND photo.is_primary AND photo.status = 'approved'
          AND asset.owner_account_id = subject AND asset.moderation_status = 'approved'
        FOR SHARE OF photo, asset, bucket, object;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Approved private primary photograph required' USING ERRCODE = '22023';
        END IF;
    END IF;

    UPDATE matrimony.matrimonial_profiles SET status = new_status, version = version + 1, updated_at = now(),
        published_at = CASE WHEN new_status = 'active' THEN now() ELSE NULL END
    WHERE id = profile.id;
    UPDATE security.profile_reviews SET decision = p_decision, reason = p_reason, decided_at = now() WHERE id = review.id;
    IF new_status = 'active' THEN
        INSERT INTO matrimony.profile_status_history (profile_id, actor_account_id, previous_status, new_status)
        VALUES (profile.id, reviewer, 'under_review', 'approved'), (profile.id, reviewer, 'approved', 'active');
    ELSE
        INSERT INTO matrimony.profile_status_history (profile_id, actor_account_id, previous_status, new_status, reason)
        VALUES (profile.id, reviewer, 'under_review', new_status, p_reason);
    END IF;
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id, reason_code)
    VALUES (reviewer, CASE WHEN new_status = 'active' THEN 'profile_review_published' ELSE 'profile_review_correction' END,
            'profile', profile.id, p_reason);
    INSERT INTO notification.notifications (account_id, event_code, resource_id)
    VALUES (subject, CASE WHEN new_status = 'active' THEN 'profile_activated' ELSE 'profile_correction_required' END, profile.id);
    RETURN jsonb_build_object('profile_id', profile.id, 'profile_version', p_version + 1, 'profile_status', new_status);
END
$function$;

CREATE FUNCTION public.sm_member_review_outcome(p_profile uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
    SELECT jsonb_build_object('profile_id', p.id, 'profile_version', p.version, 'profile_status', p.status,
        'reason', CASE WHEN p.status = 'correction_required' THEN review.reason END)
    FROM public.sm_member_entry() AS member
    JOIN matrimony.matrimonial_profiles AS p ON p.subject_account_id = member.account_id
    LEFT JOIN LATERAL (
        SELECT r.reason FROM security.profile_reviews AS r
        WHERE r.profile_id = p.id AND r.decided_at IS NOT NULL
        ORDER BY r.claimed_version DESC LIMIT 1
    ) AS review ON true
    WHERE (p_profile IS NULL OR p.id = p_profile)
      AND p.status IN ('submitted', 'under_review', 'correction_required', 'active')
    ORDER BY p.updated_at DESC, p.id LIMIT 1
$function$;

REVOKE ALL ON FUNCTION internal.sm_require_profile_reviewer() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.sm_staff_review_summary(security.profile_reviews, matrimony.matrimonial_profiles) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_staff_review_access() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_claim_staff_profile_review() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_staff_profile_reviews() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_staff_profile_review(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_decide_staff_profile_review(uuid, integer, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_member_review_outcome(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_staff_review_access() TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_claim_staff_profile_review() TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_staff_profile_reviews() TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_staff_profile_review(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_decide_staff_profile_review(uuid, integer, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_member_review_outcome(uuid) TO authenticated;

COMMIT;
