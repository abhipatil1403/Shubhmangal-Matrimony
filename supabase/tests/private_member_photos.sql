\set ON_ERROR_STOP on
BEGIN;

DO $test$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The member photo regression requires a disposable loopback database';
    END IF;
    IF has_function_privilege('authenticated', 'public.sm_register_validated_profile_photo(uuid,text,integer,integer)', 'EXECUTE')
        OR has_function_privilege('authenticated', 'public.sm_profile_photo_processing_jobs(integer)', 'EXECUTE')
        OR has_function_privilege('authenticated', 'public.sm_reject_unprocessable_profile_photo(uuid)', 'EXECUTE')
        OR has_function_privilege('authenticated', 'public.sm_profile_photo_cleanup_jobs(integer)', 'EXECUTE')
        OR has_function_privilege('anon', 'public.sm_reserve_member_photo(uuid,integer,uuid)', 'EXECUTE')
        OR has_table_privilege('authenticated', 'media.member_photo_uploads', 'SELECT,INSERT,UPDATE,DELETE') THEN
        RAISE EXCEPTION 'Unexpected photo processing privileges';
    END IF;
END
$test$;

-- Simulate the Storage API operation setting and minimal object metadata without loading a managed schema.
ALTER TABLE storage.objects ADD COLUMN metadata jsonb;
CREATE FUNCTION storage.allow_only_operation(expected text) RETURNS boolean
LANGUAGE sql STABLE SET search_path TO '' AS $fixture$
    SELECT current_setting('test.photo_operation', true) = expected
$fixture$;
GRANT INSERT, UPDATE, DELETE ON storage.objects TO authenticated;
CREATE POLICY photo_fixture_broad_writes ON storage.objects TO authenticated USING (true) WITH CHECK (true);

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
SELECT id, 'authenticated', 'authenticated', id || '@example.test', now()
FROM unnest(ARRAY['e1700000-0000-4000-9000-000000000001', 'e1700000-0000-4000-9000-000000000002',
                  'e1700000-0000-4000-9000-000000000003', 'e1700000-0000-4000-9000-000000000004']::uuid[]) AS users(id);
INSERT INTO security.permissions (code) VALUES ('profile_review');
INSERT INTO security.role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM security.roles AS r CROSS JOIN security.permissions AS p
WHERE p.code = 'profile_review' AND r.code = 'verifier';
INSERT INTO security.role_assignments (account_id, role_id)
SELECT ids.id, r.id FROM security.roles r CROSS JOIN unnest(ARRAY['e1700000-0000-4000-9000-000000000003',
    'e1700000-0000-4000-9000-000000000004']::uuid[]) AS ids(id) WHERE r.code = 'verifier';

CREATE FUNCTION pg_temp.photo_actor(actor integer, assurance text, operation text) RETURNS void
LANGUAGE plpgsql AS $test$
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', ('e1700000-0000-4000-9000-00000000000' || actor)::uuid,
        'aal', assurance, 'amr', CASE WHEN assurance = 'aal2' THEN '[{"method":"password"},{"method":"totp"}]'::jsonb
        ELSE '[{"method":"password"}]'::jsonb END)::text, true);
    PERFORM set_config('test.photo_operation', operation, true);
END
$test$;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    profile uuid;
BEGIN
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.upload');
    profile := public.sm_save_member_draft(NULL, NULL, 'Synthetic photo owner', DATE '1990-01-01', NULL);
    PERFORM set_config('test.photo_profile', profile::text, true);
    BEGIN
        PERFORM public.sm_reserve_member_photo(profile, 0, 'e1700000-0000-4000-9000-000000000011');
        RAISE EXCEPTION 'The existing multi-MIME 10 MiB bucket allowed upload';
    EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
    END;
END
$test$;

RESET ROLE;
UPDATE storage.buckets SET file_size_limit = 2097152, allowed_mime_types = ARRAY['image/jpeg'] WHERE id = 'profile-media';

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    profile uuid := current_setting('test.photo_profile')::uuid;
    request uuid := 'e1700000-0000-4000-9000-000000000011';
    reservation jsonb;
    upload_path text;
    photo uuid;
    metadata jsonb := '{"mimetype":"image/jpeg","size":256}';
BEGIN
    reservation := public.sm_reserve_member_photo(profile, 0, request);
    photo := (reservation ->> 'photo_id')::uuid;
    upload_path := reservation ->> 'upload_path';
    IF photo IS NULL OR reservation IS DISTINCT FROM public.sm_reserve_member_photo(profile, 0, request)
        OR jsonb_array_length(public.sm_member_photos(profile)) <> 1 THEN
        RAISE EXCEPTION 'Reservation idempot, listing or path failed';
    END IF;
    PERFORM set_config('test.photo_id', photo::text, true);
    PERFORM set_config('test.photo_path', upload_path, true);
    PERFORM set_config('test.expiring_photo_id', (public.sm_reserve_member_photo(profile, 1,
        'e1700000-0000-4000-9000-000000000012') ->> 'photo_id'), true);
    BEGIN
        PERFORM public.sm_finalize_member_photo(photo);
        RAISE EXCEPTION 'A missing object was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    PERFORM pg_temp.photo_actor(2, 'aal1', 'storage.object.upload');
    BEGIN
        INSERT INTO storage.objects VALUES ('profile-media', upload_path, metadata);
        RAISE EXCEPTION 'Another member could upload to the reserved path';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_member_photos(profile);
        RAISE EXCEPTION 'Another member obtained private photo metadata';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.sign_upload_url');
    BEGIN
        INSERT INTO storage.objects VALUES ('profile-media', upload_path, metadata);
        RAISE EXCEPTION 'Signed upload authorization was granted';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.upload');
    BEGIN
        INSERT INTO storage.objects VALUES ('profile-media', replace(upload_path, 'incoming.jpg', 'normalized.jpg'), metadata);
        RAISE EXCEPTION 'A member could upload the trusted derivative';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        INSERT INTO storage.objects VALUES ('profile-media', upload_path, '{"mimetype":"image/png","size":256}');
        RAISE EXCEPTION 'A non-JPEG upload was authorized';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    INSERT INTO storage.objects VALUES ('profile-media', upload_path, '{"mimetype":"image/jpeg","size":2097153}');
    BEGIN
        PERFORM public.sm_finalize_member_photo(photo);
        RAISE EXCEPTION 'Oversized stored object was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END
$test$;

RESET ROLE;
UPDATE storage.objects SET metadata = '{"mimetype":"image/jpeg","size":256}' WHERE name = current_setting('test.photo_path');
UPDATE media.member_photo_uploads SET expires_at = clock_timestamp() - interval '1 second'
WHERE id = current_setting('test.expiring_photo_id')::uuid;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    photo uuid := current_setting('test.photo_id')::uuid;
    unprocessable jsonb;
BEGIN
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.upload');
    BEGIN
        INSERT INTO storage.objects VALUES ('profile-media', 'member-photo/' || current_setting('test.expiring_photo_id') || '/incoming.jpg',
            '{"mimetype":"image/jpeg","size":256}');
        RAISE EXCEPTION 'An expired reservation could upload';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    unprocessable := public.sm_reserve_member_photo(current_setting('test.photo_profile')::uuid, 1,
        'e1700000-0000-4000-9000-000000000013');
    INSERT INTO storage.objects VALUES ('profile-media', unprocessable ->> 'upload_path', '{"mimetype":"image/jpeg","size":256}');
    PERFORM public.sm_finalize_member_photo((unprocessable ->> 'photo_id')::uuid);
    PERFORM set_config('test.unprocessable_id', unprocessable ->> 'photo_id', true);
    PERFORM set_config('test.unprocessable_path', unprocessable ->> 'upload_path', true);
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.get_authenticated');
    IF EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'profile-media') OR
        public.sm_finalize_member_photo(photo) ->> 'status' IS DISTINCT FROM 'processing' OR
        public.sm_finalize_member_photo(photo) ->> 'status' IS DISTINCT FROM 'processing' THEN
        RAISE EXCEPTION 'Raw object leaked or finalization did not restore processing';
    END IF;
    BEGIN
        PERFORM public.sm_register_validated_profile_photo(photo, repeat('a', 64), 100, 100);
        RAISE EXCEPTION 'A member could self-attest trusted bytes';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
UPDATE matrimony.matrimonial_profiles SET status = 'submitted' WHERE id = current_setting('test.photo_profile')::uuid;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    review uuid;
    photo uuid := current_setting('test.photo_id')::uuid;
BEGIN
    PERFORM pg_temp.photo_actor(3, 'aal2', 'storage.object.get_authenticated');
    review := (public.sm_claim_staff_profile_review() ->> 'review_id')::uuid;
    PERFORM set_config('test.photo_review', review::text, true);
    IF public.sm_staff_review_photos(review) -> 0 ->> 'status' IS DISTINCT FROM 'processing' THEN
        RAISE EXCEPTION 'Assigned staff could not discover processing status';
    END IF;
    BEGIN
        PERFORM public.sm_moderate_staff_review_photo(review, photo, 'approve');
        RAISE EXCEPTION 'Staff approved an untrusted source image';
    EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
    END;
END
$test$;

RESET ROLE;
INSERT INTO storage.objects VALUES ('profile-media', replace(current_setting('test.photo_path'), 'incoming.jpg', 'normalized.jpg'),
    '{"mimetype":"image/jpeg","size":128}');
SET LOCAL ROLE service_role;
DO $test$
DECLARE
    photo uuid := current_setting('test.photo_id')::uuid;
    unprocessable uuid := current_setting('test.unprocessable_id')::uuid;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.sm_profile_photo_processing_jobs() AS job
        WHERE job.photo_id = photo AND job.input_path = current_setting('test.photo_path')
          AND job.normalized_path = replace(current_setting('test.photo_path'), 'incoming.jpg', 'normalized.jpg')) THEN
        RAISE EXCEPTION 'Trusted worker could not locate the finalized photo';
    END IF;
    PERFORM public.sm_register_validated_profile_photo(photo, repeat('a', 64), 100, 100);
    PERFORM public.sm_register_validated_profile_photo(photo, repeat('a', 64), 100, 100);
    PERFORM public.sm_reject_unprocessable_profile_photo(unprocessable);
    PERFORM public.sm_reject_unprocessable_profile_photo(unprocessable);
    IF EXISTS (SELECT 1 FROM public.sm_profile_photo_processing_jobs()) THEN
        RAISE EXCEPTION 'Validated photo remained in the processing queue';
    END IF;
    IF (SELECT count(*) FROM public.sm_profile_photo_cleanup_jobs() WHERE path = current_setting('test.photo_path')) <> 1 THEN
        RAISE EXCEPTION 'Trusted cleanup could not identify the raw object';
    END IF;
END
$test$;

RESET ROLE;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    photo uuid := current_setting('test.photo_id')::uuid;
    review uuid := current_setting('test.photo_review')::uuid;
    normalized text := replace(current_setting('test.photo_path'), 'incoming.jpg', 'normalized.jpg');
    attempt record;
    result jsonb;
BEGIN
    FOR attempt IN SELECT * FROM (VALUES
        (1, 'aal1', 'storage.object.sign'), (1, 'aal1', 'storage.object.list'), (1, 'aal1', ''),
        (2, 'aal1', 'storage.object.get_authenticated'), (3, 'aal1', 'storage.object.get_authenticated'),
        (4, 'aal2', 'storage.object.get_authenticated')) AS denied(actor, assurance, operation) LOOP
        PERFORM pg_temp.photo_actor(attempt.actor, attempt.assurance, attempt.operation);
        IF EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'profile-media') THEN
            RAISE EXCEPTION 'Storage leaked an object to the wrong member, staff member or route';
        END IF;
    END LOOP;
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.get_authenticated');
    IF (SELECT array_agg(name) FROM storage.objects WHERE bucket_id = 'profile-media') IS DISTINCT FROM ARRAY[normalized] THEN
        RAISE EXCEPTION 'Owner could not retrieve only the normalized image';
    END IF;
    DELETE FROM storage.objects WHERE name = normalized;
    IF FOUND THEN RAISE EXCEPTION 'Member deleted a managed object directly'; END IF;
    UPDATE storage.objects SET metadata = '{}' WHERE name = normalized;
    IF FOUND THEN RAISE EXCEPTION 'Member overwrote a managed object directly'; END IF;
    PERFORM pg_temp.photo_actor(4, 'aal2', 'storage.object.get_authenticated');
    BEGIN
        PERFORM public.sm_moderate_staff_review_photo(review, photo, 'approve');
        RAISE EXCEPTION 'Unassigned AAL2 reviewer moderated a photo';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM pg_temp.photo_actor(3, 'aal2', 'storage.object.get_authenticated');
    IF (SELECT array_agg(name) FROM storage.objects WHERE bucket_id = 'profile-media') IS DISTINCT FROM ARRAY[normalized] THEN
        RAISE EXCEPTION 'Assigned AAL2 reviewer could not retrieve only the normalized image';
    END IF;
    result := public.sm_moderate_staff_review_photo(review, photo, 'approve');
    IF result ->> 'status' IS DISTINCT FROM 'approved'
        OR public.sm_moderate_staff_review_photo(review, photo, 'approve') IS DISTINCT FROM result THEN
        RAISE EXCEPTION 'Photo moderation did not commit idempotently';
    END IF;
END
$test$;

RESET ROLE;
SAVEPOINT inconsistent_metadata;
UPDATE storage.objects SET metadata = '{"mimetype":"image/png","size":128}'
WHERE name = replace(current_setting('test.photo_path'), 'incoming.jpg', 'normalized.jpg');
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.get_authenticated');
    IF EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'profile-media') THEN
        RAISE EXCEPTION 'Stored metadata no longer matched the normalized JPEG';
    END IF;
END
$test$;
ROLLBACK TO SAVEPOINT inconsistent_metadata;
RELEASE SAVEPOINT inconsistent_metadata;

SAVEPOINT publication_positive;
UPDATE matrimony.matrimonial_profiles SET status = 'active' WHERE id = current_setting('test.photo_profile')::uuid;
ROLLBACK TO SAVEPOINT publication_positive;
RELEASE SAVEPOINT publication_positive;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    photo uuid := current_setting('test.photo_id')::uuid;
    review uuid := current_setting('test.photo_review')::uuid;
BEGIN
    PERFORM public.sm_decide_staff_profile_review(review, 2, 'correction_required', 'profile_information');
    IF EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'profile-media') THEN
        RAISE EXCEPTION 'Closed assignment retained Storage access';
    END IF;
    PERFORM pg_temp.photo_actor(1, 'aal1', 'storage.object.get_authenticated');
    PERFORM public.sm_remove_member_photo(photo);
    PERFORM public.sm_remove_member_photo(photo);
    IF public.sm_member_photos(current_setting('test.photo_profile')::uuid) -> 0 ->> 'status' IS DISTINCT FROM 'rejected'
        OR EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = 'profile-media') THEN
        RAISE EXCEPTION 'Removed photo retained a member photo row or Storage access';
    END IF;
END
$test$;

RESET ROLE;
SET LOCAL ROLE service_role;
DO $test$
BEGIN
    IF (SELECT count(*) FROM public.sm_profile_photo_cleanup_jobs()) <> 3 THEN
        RAISE EXCEPTION 'Cleanup failed to find the rejected and removed objects';
    END IF;
END
$test$;

RESET ROLE;
DO $test$
BEGIN
    IF (SELECT count(*) FROM media.media_moderation_events WHERE media_asset_id = current_setting('test.photo_id')::uuid) <> 1
        OR (SELECT count(*) FROM compliance.audit_events WHERE resource_id = current_setting('test.photo_id')::uuid
            AND action_code = 'profile_photo_removed') <> 1 THEN
        RAISE EXCEPTION 'Photo moderation or removal audit duplicated';
    END IF;
    UPDATE matrimony.matrimonial_profiles SET status = 'under_review' WHERE id = current_setting('test.photo_profile')::uuid;
    BEGIN
        UPDATE matrimony.matrimonial_profiles SET status = 'active' WHERE id = current_setting('test.photo_profile')::uuid;
        RAISE EXCEPTION 'Activation with the revoked normalized photo succeeded';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END
$test$;

ROLLBACK;
