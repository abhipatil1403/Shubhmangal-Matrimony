-- Isolated profile-photo candidate. Storage configuration and hosted execution need separate approval.
BEGIN;

CREATE TABLE media.member_photo_uploads (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL,
    account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
    request_id uuid NOT NULL,
    slot integer NOT NULL CHECK (slot BETWEEN 0 AND 5),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    expires_at timestamptz NOT NULL DEFAULT clock_timestamp() + interval '15 minutes',
    finalized_at timestamptz,
    validated_at timestamptz,
    invalid_at timestamptz,
    removed_at timestamptz,
    UNIQUE (profile_id, request_id),
    CHECK ((validated_at IS NULL AND invalid_at IS NULL) OR finalized_at IS NOT NULL),
    CHECK (validated_at IS NULL OR invalid_at IS NULL)
);
ALTER TABLE media.member_photo_uploads ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE media.member_photo_uploads FROM PUBLIC, anon, authenticated;
CREATE UNIQUE INDEX member_photo_open_slot ON media.member_photo_uploads (profile_id, slot) WHERE removed_at IS NULL;

CREATE FUNCTION internal.sm_member_photo_path(p_photo uuid, p_normalized boolean)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path TO '' AS $function$
    SELECT 'member-photo/' || p_photo || CASE WHEN p_normalized THEN '/normalized.jpg' ELSE '/incoming.jpg' END
$function$;

CREATE FUNCTION internal.sm_member_photo_bytes(p_metadata jsonb)
RETURNS integer LANGUAGE sql IMMUTABLE SET search_path TO '' AS $function$
    SELECT CASE WHEN p_metadata ->> 'mimetype' = 'image/jpeg' AND p_metadata ->> 'size' ~ '^[1-9][0-9]{0,6}$'
        AND coalesce(p_metadata ->> 'contentEncoding', 'identity') = 'identity'
        THEN CASE WHEN (p_metadata ->> 'size')::integer <= 2097152 THEN (p_metadata ->> 'size')::integer END END
$function$;

CREATE FUNCTION internal.sm_member_photo_bucket_ready()
RETURNS boolean LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT EXISTS (SELECT 1 FROM storage.buckets AS b WHERE b.id = 'profile-media' AND NOT b.public
        AND b.file_size_limit BETWEEN 1 AND 2097152 AND b.allowed_mime_types = ARRAY['image/jpeg']::text[])
$function$;

CREATE FUNCTION internal.sm_photo_storage_operation(p_operation text)
RETURNS boolean LANGUAGE plpgsql STABLE SET search_path TO '' AS $function$
DECLARE
    allowed boolean;
BEGIN
    -- Managed older releases and the native stand-in can lack the route-specific helper. Fail closed.
    IF to_regprocedure('storage.allow_only_operation(text)') IS NULL THEN
        RETURN false;
    END IF;
    EXECUTE 'SELECT storage.allow_only_operation($1)' INTO allowed USING p_operation;
    RETURN coalesce(allowed, false);
END
$function$;

CREATE FUNCTION internal.sm_may_upload_member_photo(p_path text, p_metadata jsonb)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
    SELECT internal.sm_photo_storage_operation('storage.object.upload')
        AND internal.sm_member_photo_bucket_ready() AND p_metadata ->> 'mimetype' = 'image/jpeg'
        AND EXISTS (
            SELECT 1 FROM public.sm_member_entry() AS member
            JOIN media.member_photo_uploads AS upload ON upload.account_id = member.account_id
            JOIN matrimony.matrimonial_profiles AS p ON p.id = upload.profile_id AND p.subject_account_id = member.account_id
            WHERE internal.sm_member_photo_path(upload.id, false) = p_path AND upload.removed_at IS NULL
                AND upload.finalized_at IS NULL AND upload.expires_at > statement_timestamp()
                AND p.status IN ('draft', 'correction_required')
        )
$function$;

CREATE FUNCTION internal.sm_may_download_member_photo(p_path text, p_metadata jsonb)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
    SELECT internal.sm_photo_storage_operation('storage.object.get_authenticated') AND internal.sm_member_photo_bucket_ready()
        AND EXISTS (
            SELECT 1 FROM media.member_photo_uploads AS upload
            JOIN matrimony.matrimonial_profiles AS p ON p.id = upload.profile_id AND p.subject_account_id = upload.account_id
            JOIN identity.accounts AS subject ON subject.id = upload.account_id AND subject.status = 'active'
            JOIN media.profile_photos AS photo ON photo.id = upload.id AND photo.profile_id = upload.profile_id
            JOIN media.media_assets AS asset ON asset.id = photo.media_asset_id AND asset.storage_path = p_path
            JOIN public.sm_member_entry() AS member ON true
            WHERE internal.sm_member_photo_path(upload.id, true) = p_path AND upload.validated_at IS NOT NULL
                AND upload.removed_at IS NULL AND photo.status IN ('pending', 'approved')
                AND internal.sm_member_photo_bytes(p_metadata) = asset.size_bytes
                AND (upload.account_id = member.account_id OR EXISTS (
                    SELECT 1 FROM security.profile_reviews AS review
                    JOIN security.role_assignments AS assignment ON assignment.account_id = review.reviewer_id
                    JOIN security.role_permissions AS scope ON scope.role_id = assignment.role_id
                    JOIN security.permissions AS permission ON permission.id = scope.permission_id
                    CROSS JOIN LATERAL (SELECT nullif(current_setting('request.jwt.claims', true), '')::jsonb AS claims) AS jwt
                    WHERE review.profile_id = upload.profile_id AND review.reviewer_id = member.account_id
                        AND review.decided_at IS NULL AND p.status = 'under_review' AND p.version = review.claimed_version
                        AND assignment.revoked_at IS NULL AND assignment.granted_at <= now() AND permission.code = 'profile_review'
                        AND jwt.claims ->> 'aal' = 'aal2' AND jwt.claims -> 'amr' @> '[{"method":"totp"}]'::jsonb
                ))
        )
$function$;

-- Keep restrictive guards even when managed deployments add permissive policies later.
ALTER POLICY sm_private_bucket_guard ON storage.objects TO anon;
CREATE POLICY sm_profile_photo_upload_guard ON storage.objects AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (bucket_id NOT IN ('profile-media', 'verification-private')
    OR (bucket_id = 'profile-media' AND internal.sm_may_upload_member_photo(name, to_jsonb(objects) -> 'metadata')));
CREATE POLICY sm_profile_photo_upload ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'profile-media' AND internal.sm_may_upload_member_photo(name, to_jsonb(objects) -> 'metadata'));
CREATE POLICY sm_profile_photo_download_guard ON storage.objects AS RESTRICTIVE FOR SELECT TO authenticated
USING (bucket_id NOT IN ('profile-media', 'verification-private')
    OR (bucket_id = 'profile-media' AND internal.sm_may_download_member_photo(name, to_jsonb(objects) -> 'metadata')));
CREATE POLICY sm_profile_photo_download ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'profile-media' AND internal.sm_may_download_member_photo(name, to_jsonb(objects) -> 'metadata'));
CREATE POLICY sm_profile_photo_update_guard ON storage.objects AS RESTRICTIVE FOR UPDATE TO authenticated
USING (bucket_id NOT IN ('profile-media', 'verification-private'))
WITH CHECK (bucket_id NOT IN ('profile-media', 'verification-private'));
CREATE POLICY sm_profile_photo_delete_guard ON storage.objects AS RESTRICTIVE FOR DELETE TO authenticated
USING (bucket_id NOT IN ('profile-media', 'verification-private'));

CREATE FUNCTION public.sm_reserve_member_photo(p_profile uuid, p_slot integer, p_request uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    profile record;
    photo media.member_photo_uploads;
BEGIN
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(p_profile);
    IF profile.profile_status NOT IN ('draft', 'correction_required') THEN
        RAISE EXCEPTION 'Profile not editable' USING ERRCODE = '40001';
    END IF;
    IF p_slot IS NULL OR p_slot NOT BETWEEN 0 AND 5 OR p_request IS NULL THEN
        RAISE EXCEPTION 'Invalid photo reservation' USING ERRCODE = '22023';
    END IF;
    IF NOT internal.sm_member_photo_bucket_ready() OR to_regprocedure('storage.allow_only_operation(text)') IS NULL THEN
        RAISE EXCEPTION 'Private photo upload is unavailable' USING ERRCODE = '55000';
    END IF;
    UPDATE media.member_photo_uploads SET removed_at = clock_timestamp()
    WHERE profile_id = p_profile AND finalized_at IS NULL AND removed_at IS NULL AND expires_at <= clock_timestamp();
    SELECT * INTO photo FROM media.member_photo_uploads WHERE profile_id = p_profile AND request_id = p_request;
    IF FOUND THEN
        IF photo.slot IS DISTINCT FROM p_slot OR photo.removed_at IS NOT NULL THEN
            RAISE EXCEPTION 'Photo reservation expired or changed' USING ERRCODE = '40001';
        END IF;
    ELSE
        IF EXISTS (SELECT 1 FROM media.profile_photos WHERE profile_id = p_profile AND display_order = p_slot) THEN
            RAISE EXCEPTION 'Photo slot already in use' USING ERRCODE = '23505';
        END IF;
        IF (SELECT count(*) FROM media.member_photo_uploads
            WHERE profile_id = p_profile AND created_at > clock_timestamp() - interval '1 day') >= 24 THEN
            RAISE EXCEPTION 'Photo upload limit reached' USING ERRCODE = '54000';
        END IF;
        INSERT INTO media.member_photo_uploads (profile_id, account_id, request_id, slot)
        VALUES (p_profile, profile.member_id, p_request, p_slot) RETURNING * INTO photo;
    END IF;
    RETURN jsonb_build_object('photo_id', photo.id, 'bucket', 'profile-media',
        'upload_path', internal.sm_member_photo_path(photo.id, false), 'expires_at', photo.expires_at);
END
$function$;

CREATE FUNCTION internal.sm_member_photo_summary(p_upload media.member_photo_uploads, p_status text)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT jsonb_build_object('photo_id', p_upload.id, 'slot', p_upload.slot, 'status',
        CASE WHEN p_upload.validated_at IS NOT NULL THEN p_status WHEN p_upload.invalid_at IS NOT NULL THEN 'rejected'
             WHEN p_upload.finalized_at IS NOT NULL THEN 'processing' ELSE 'reserved' END,
        'download_path', CASE WHEN p_upload.validated_at IS NOT NULL AND p_status IN ('pending', 'approved')
                             THEN internal.sm_member_photo_path(p_upload.id, true) END)
$function$;

CREATE FUNCTION public.sm_finalize_member_photo(p_photo uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    upload media.member_photo_uploads;
    profile record;
    status text;
BEGIN
    SELECT u.* INTO upload FROM media.member_photo_uploads AS u JOIN public.sm_member_entry() AS member
        ON member.account_id = u.account_id WHERE u.id = p_photo;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Photo reservation required' USING ERRCODE = '42501';
    END IF;
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(upload.profile_id);
    SELECT * INTO STRICT upload FROM media.member_photo_uploads WHERE id = p_photo FOR UPDATE;
    IF upload.removed_at IS NOT NULL THEN
        RAISE EXCEPTION 'Photo reservation unavailable' USING ERRCODE = '40001';
    END IF;
    IF upload.finalized_at IS NULL THEN
        IF profile.profile_status NOT IN ('draft', 'correction_required') OR upload.expires_at <= clock_timestamp() THEN
            RAISE EXCEPTION 'Profile or photo reservation unavailable' USING ERRCODE = '40001';
        END IF;
        IF NOT internal.sm_member_photo_bucket_ready() OR NOT EXISTS (
            SELECT 1 FROM storage.objects AS object
            WHERE object.bucket_id = 'profile-media' AND object.name = internal.sm_member_photo_path(upload.id, false)
              AND internal.sm_member_photo_bytes(to_jsonb(object) -> 'metadata') IS NOT NULL
        ) THEN
            RAISE EXCEPTION 'A stored JPEG of at most 2 MiB is required' USING ERRCODE = '22023';
        END IF;
        UPDATE media.member_photo_uploads SET finalized_at = clock_timestamp() WHERE id = p_photo RETURNING * INTO upload;
        INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
        VALUES (upload.account_id, 'profile_photo_uploaded', 'profile_photo', upload.id);
    END IF;
    SELECT photo.status INTO status FROM media.profile_photos AS photo WHERE photo.id = p_photo;
    RETURN internal.sm_member_photo_summary(upload, status) - 'download_path';
END
$function$;

CREATE FUNCTION public.sm_member_photos(p_profile uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.sm_member_entry() AS member JOIN matrimony.matrimonial_profiles AS p
        ON p.subject_account_id = member.account_id WHERE p.id = p_profile) THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;
    RETURN (SELECT coalesce(jsonb_agg(internal.sm_member_photo_summary(upload, photo.status) ORDER BY upload.slot), '[]'::jsonb)
        FROM media.member_photo_uploads AS upload LEFT JOIN media.profile_photos AS photo ON photo.id = upload.id
        WHERE upload.profile_id = p_profile AND upload.removed_at IS NULL
          AND (upload.finalized_at IS NOT NULL OR upload.expires_at > statement_timestamp()));
END
$function$;

CREATE FUNCTION public.sm_remove_member_photo(p_photo uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    upload media.member_photo_uploads;
    profile record;
BEGIN
    SELECT u.* INTO upload FROM media.member_photo_uploads AS u JOIN public.sm_member_entry() AS member
        ON member.account_id = u.account_id WHERE u.id = p_photo;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Photo reservation required' USING ERRCODE = '42501';
    END IF;
    SELECT * INTO STRICT profile FROM internal.sm_lock_member_submission_profile(upload.profile_id);
    SELECT * INTO STRICT upload FROM media.member_photo_uploads WHERE id = p_photo FOR UPDATE;
    IF upload.removed_at IS NOT NULL THEN
        RETURN;
    END IF;
    IF profile.profile_status NOT IN ('draft', 'correction_required') THEN
        RAISE EXCEPTION 'Profile not editable' USING ERRCODE = '40001';
    END IF;
    UPDATE media.member_photo_uploads SET removed_at = clock_timestamp() WHERE id = p_photo;
    UPDATE media.media_assets SET moderation_status = 'revoked' WHERE id = p_photo;
    DELETE FROM media.profile_photos WHERE id = p_photo;
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (upload.account_id, 'profile_photo_removed', 'profile_photo', upload.id);
END
$function$;

CREATE FUNCTION public.sm_register_validated_profile_photo(p_photo uuid, p_sha256 text, p_width integer, p_height integer)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    upload media.member_photo_uploads;
    normalized_bytes integer;
    normalized_path text := internal.sm_member_photo_path(p_photo, true);
BEGIN
    -- A trusted worker must decode, strip metadata and re-encode before inserting the separate normalized object.
    IF p_sha256 IS NULL OR p_sha256 !~ '^[0-9a-f]{64}$' OR p_width IS NULL OR p_height IS NULL
        OR p_width NOT BETWEEN 1 AND 1600 OR p_height NOT BETWEEN 1 AND 1600 THEN
        RAISE EXCEPTION 'Invalid normalized photo attestation' USING ERRCODE = '22023';
    END IF;
    SELECT * INTO upload FROM media.member_photo_uploads WHERE id = p_photo FOR UPDATE;
    IF NOT FOUND OR upload.finalized_at IS NULL OR upload.removed_at IS NOT NULL OR upload.invalid_at IS NOT NULL
        OR upload.profile_id IS NULL OR upload.account_id IS NULL THEN
        RAISE EXCEPTION 'Finalized photo reservation required' USING ERRCODE = '40001';
    END IF;
    IF upload.validated_at IS NOT NULL THEN
        IF EXISTS (SELECT 1 FROM media.media_assets WHERE id = p_photo AND (checksum, width, height) = (p_sha256, p_width, p_height)) THEN
            RETURN;
        END IF;
        RAISE EXCEPTION 'Photo attestation has changed' USING ERRCODE = '40001';
    END IF;
    SELECT internal.sm_member_photo_bytes(to_jsonb(object) -> 'metadata') INTO normalized_bytes
    FROM storage.objects AS object WHERE object.bucket_id = 'profile-media' AND object.name = normalized_path;
    IF normalized_bytes IS NULL OR NOT internal.sm_member_photo_bucket_ready() OR NOT EXISTS (
        SELECT 1 FROM storage.objects AS object WHERE object.bucket_id = 'profile-media'
            AND object.name = internal.sm_member_photo_path(p_photo, false)
            AND internal.sm_member_photo_bytes(to_jsonb(object) -> 'metadata') IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'Normalized private JPEG required' USING ERRCODE = '22023';
    END IF;
    INSERT INTO media.media_assets (id, owner_account_id, bucket_id, storage_path, mime_type, size_bytes, width, height, checksum)
    VALUES (p_photo, upload.account_id, 'profile-media', normalized_path, 'image/jpeg', normalized_bytes, p_width, p_height, p_sha256);
    INSERT INTO media.profile_photos (id, profile_id, media_asset_id, display_order, is_primary)
    VALUES (p_photo, upload.profile_id, p_photo, upload.slot, upload.slot = 0);
    UPDATE media.member_photo_uploads SET validated_at = clock_timestamp() WHERE id = p_photo;
    INSERT INTO compliance.audit_events (action_code, resource_type, resource_id)
    VALUES ('profile_photo_validated', 'profile_photo', p_photo);
END
$function$;

CREATE FUNCTION public.sm_reject_unprocessable_profile_photo(p_photo uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    upload media.member_photo_uploads;
BEGIN
    SELECT * INTO upload FROM media.member_photo_uploads WHERE id = p_photo FOR UPDATE;
    IF NOT FOUND OR upload.finalized_at IS NULL OR upload.removed_at IS NOT NULL OR upload.validated_at IS NOT NULL
        OR upload.profile_id IS NULL OR upload.account_id IS NULL THEN
        RAISE EXCEPTION 'Finalized photo reservation required' USING ERRCODE = '40001';
    END IF;
    IF upload.invalid_at IS NULL THEN
        UPDATE media.member_photo_uploads SET invalid_at = clock_timestamp() WHERE id = p_photo;
        INSERT INTO compliance.audit_events (action_code, resource_type, resource_id)
        VALUES ('profile_photo_processing_rejected', 'profile_photo', p_photo);
    END IF;
END
$function$;

CREATE FUNCTION public.sm_profile_photo_processing_jobs(p_limit integer DEFAULT 25)
RETURNS TABLE (photo_id uuid, bucket text, input_path text, normalized_path text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
    SELECT upload.id, object.bucket_id, object.name, internal.sm_member_photo_path(upload.id, true)
    FROM media.member_photo_uploads AS upload
    JOIN storage.objects AS object ON object.bucket_id = 'profile-media' AND object.name = internal.sm_member_photo_path(upload.id, false)
    WHERE upload.finalized_at IS NOT NULL AND upload.validated_at IS NULL AND upload.invalid_at IS NULL
        AND upload.removed_at IS NULL AND upload.profile_id IS NOT NULL AND upload.account_id IS NOT NULL
        AND internal.sm_member_photo_bucket_ready() AND internal.sm_member_photo_bytes(to_jsonb(object) -> 'metadata') IS NOT NULL
    ORDER BY upload.finalized_at, upload.id LIMIT greatest(1, least(coalesce(p_limit, 25), 50))
$function$;

CREATE FUNCTION public.sm_profile_photo_cleanup_jobs(p_limit integer DEFAULT 50)
RETURNS TABLE (bucket text, path text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
    SELECT object.bucket_id, object.name
    FROM media.member_photo_uploads AS upload
    JOIN storage.objects AS object ON object.bucket_id = 'profile-media' AND (
        ((upload.removed_at IS NOT NULL OR upload.invalid_at IS NOT NULL OR upload.profile_id IS NULL OR upload.account_id IS NULL)
            AND object.name IN (internal.sm_member_photo_path(upload.id, false), internal.sm_member_photo_path(upload.id, true)))
        OR (object.name = internal.sm_member_photo_path(upload.id, false) AND (
            upload.validated_at IS NOT NULL OR (upload.finalized_at IS NULL AND upload.expires_at <= statement_timestamp())))
    )
    ORDER BY upload.created_at, object.name LIMIT greatest(1, least(coalesce(p_limit, 50), 100))
$function$;

CREATE FUNCTION public.sm_staff_review_photos(p_review uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    reviewer uuid := internal.sm_require_profile_reviewer();
    assigned_profile uuid;
BEGIN
    SELECT p.id INTO assigned_profile FROM security.profile_reviews AS review
    JOIN matrimony.matrimonial_profiles AS p ON p.id = review.profile_id
    JOIN identity.accounts AS subject ON subject.id = p.subject_account_id AND subject.status = 'active'
    WHERE review.id = p_review AND review.reviewer_id = reviewer AND review.decided_at IS NULL
      AND p.status = 'under_review' AND p.version = review.claimed_version;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review assignment required' USING ERRCODE = '42501';
    END IF;
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (reviewer, 'profile_review_photos_read', 'profile', assigned_profile);
    RETURN (SELECT coalesce(jsonb_agg(internal.sm_member_photo_summary(upload, photo.status) ORDER BY upload.slot), '[]'::jsonb)
        FROM media.member_photo_uploads AS upload LEFT JOIN media.profile_photos AS photo ON photo.id = upload.id
        WHERE upload.profile_id = assigned_profile AND upload.removed_at IS NULL AND upload.finalized_at IS NOT NULL);
END
$function$;

CREATE FUNCTION public.sm_moderate_staff_review_photo(p_review uuid, p_photo uuid, p_decision text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    reviewer uuid := internal.sm_require_profile_reviewer();
    review security.profile_reviews;
    upload media.member_photo_uploads;
    previous_status text;
    new_status text;
BEGIN
    IF p_decision = 'approve' THEN new_status := 'approved';
    ELSIF p_decision = 'reject' THEN new_status := 'rejected';
    ELSE RAISE EXCEPTION 'Invalid photo decision' USING ERRCODE = '22023';
    END IF;
    SELECT r.* INTO review FROM security.profile_reviews AS r
    WHERE r.id = p_review AND r.reviewer_id = reviewer AND r.decided_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review assignment required' USING ERRCODE = '42501';
    END IF;
    PERFORM 1 FROM matrimony.matrimonial_profiles AS profile
    JOIN identity.accounts AS subject ON subject.id = profile.subject_account_id AND subject.status = 'active'
    WHERE profile.id = review.profile_id AND profile.status = 'under_review' AND profile.version = review.claimed_version
    FOR UPDATE OF profile;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review version conflict' USING ERRCODE = '40001';
    END IF;
    SELECT u.* INTO upload FROM media.member_photo_uploads AS u
    WHERE u.id = p_photo AND u.profile_id = review.profile_id AND u.removed_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Assigned photo required' USING ERRCODE = '42501';
    END IF;
    IF upload.validated_at IS NULL OR NOT internal.sm_member_photo_bucket_ready() OR NOT EXISTS (
        SELECT 1 FROM storage.objects AS object
        WHERE object.bucket_id = 'profile-media' AND object.name = internal.sm_member_photo_path(p_photo, true)
          AND internal.sm_member_photo_bytes(to_jsonb(object) -> 'metadata') IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'Trusted normalized photo required' USING ERRCODE = '55000';
    END IF;
    SELECT status INTO STRICT previous_status FROM media.profile_photos WHERE id = p_photo FOR UPDATE;
    IF previous_status = new_status THEN
        RETURN internal.sm_member_photo_summary(upload, previous_status);
    END IF;
    IF previous_status <> 'pending' THEN
        RAISE EXCEPTION 'Photo was already moderated' USING ERRCODE = '40001';
    END IF;
    UPDATE media.profile_photos SET status = new_status WHERE id = p_photo;
    UPDATE media.media_assets SET moderation_status = new_status WHERE id = p_photo;
    INSERT INTO media.media_moderation_events (media_asset_id, reviewer_account_id, decision)
    VALUES (p_photo, reviewer, new_status);
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (reviewer, 'profile_photo_' || new_status, 'profile_photo', p_photo);
    RETURN internal.sm_member_photo_summary(upload, new_status);
END
$function$;

CREATE FUNCTION internal.sm_require_validated_primary_photo()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
BEGIN
    IF NOT internal.sm_member_photo_bucket_ready() THEN
        RAISE EXCEPTION 'Private photo storage is unavailable' USING ERRCODE = '55000';
    END IF;
    PERFORM 1 FROM media.member_photo_uploads AS upload
    JOIN media.profile_photos AS photo ON photo.id = upload.id AND photo.profile_id = upload.profile_id
    JOIN media.media_assets AS asset ON asset.id = photo.media_asset_id AND asset.storage_path = internal.sm_member_photo_path(upload.id, true)
    JOIN storage.objects AS object ON object.bucket_id = asset.bucket_id AND object.name = asset.storage_path
    WHERE upload.profile_id = NEW.id AND upload.account_id = NEW.subject_account_id AND upload.slot = 0
        AND upload.removed_at IS NULL AND upload.validated_at IS NOT NULL AND photo.is_primary AND photo.status = 'approved'
        AND asset.moderation_status = 'approved' AND internal.sm_member_photo_bytes(to_jsonb(object) -> 'metadata') = asset.size_bytes
    FOR SHARE OF upload, photo, asset, object;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Approved trusted primary photo required' USING ERRCODE = '22023';
    END IF;
    RETURN NEW;
END
$function$;

CREATE TRIGGER sm_validated_primary_photo BEFORE UPDATE OF status ON matrimony.matrimonial_profiles
FOR EACH ROW WHEN (OLD.status = 'under_review' AND NEW.status = 'active') EXECUTE FUNCTION internal.sm_require_validated_primary_photo();

REVOKE ALL ON FUNCTION internal.sm_member_photo_path(uuid,boolean), internal.sm_member_photo_bytes(jsonb),
    internal.sm_member_photo_bucket_ready(), internal.sm_photo_storage_operation(text), internal.sm_may_upload_member_photo(text,jsonb),
    internal.sm_may_download_member_photo(text,jsonb), internal.sm_member_photo_summary(media.member_photo_uploads,text),
    internal.sm_require_validated_primary_photo() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.sm_may_upload_member_photo(text,jsonb), internal.sm_may_download_member_photo(text,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.sm_reserve_member_photo(uuid,integer,uuid), public.sm_finalize_member_photo(uuid),
    public.sm_member_photos(uuid), public.sm_remove_member_photo(uuid), public.sm_register_validated_profile_photo(uuid,text,integer,integer),
    public.sm_reject_unprocessable_profile_photo(uuid), public.sm_profile_photo_processing_jobs(integer), public.sm_profile_photo_cleanup_jobs(integer),
    public.sm_staff_review_photos(uuid), public.sm_moderate_staff_review_photo(uuid,uuid,text)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_reserve_member_photo(uuid,integer,uuid), public.sm_finalize_member_photo(uuid), public.sm_member_photos(uuid),
    public.sm_remove_member_photo(uuid), public.sm_staff_review_photos(uuid), public.sm_moderate_staff_review_photo(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sm_register_validated_profile_photo(uuid,text,integer,integer),
    public.sm_reject_unprocessable_profile_photo(uuid), public.sm_profile_photo_processing_jobs(integer),
    public.sm_profile_photo_cleanup_jobs(integer) TO service_role;

COMMIT;
