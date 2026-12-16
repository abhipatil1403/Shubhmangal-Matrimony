\set ON_ERROR_STOP on
BEGIN;

DO $test$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The member interest regression requires a disposable loopback database';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_proc AS proc WHERE proc.oid IN (
            'public.sm_send_member_interest(uuid,uuid,uuid)'::regprocedure, 'public.sm_member_interests(uuid)'::regprocedure,
            'public.sm_respond_member_interest(uuid,uuid,boolean)'::regprocedure, 'public.sm_block_profile(uuid,uuid)'::regprocedure
        ) AND (NOT proc.prosecdef OR NOT coalesce('search_path=""' = ANY(proc.proconfig), false)
         OR NOT has_function_privilege('authenticated', proc.oid, 'EXECUTE') OR has_function_privilege('anon', proc.oid, 'EXECUTE')
         OR EXISTS (SELECT 1 FROM aclexplode(coalesce(proc.proacl, acldefault('f', proc.proowner))) AS entry
                    WHERE entry.grantee = 0 AND entry.privilege_type = 'EXECUTE'))
    ) OR has_function_privilege('authenticated', 'public.sm_send_interest(uuid,uuid,uuid)', 'EXECUTE')
      OR has_function_privilege('authenticated', 'public.sm_respond_interest(uuid,uuid,boolean)', 'EXECUTE')
      OR has_function_privilege('authenticated', 'public.sm_my_interests(uuid)', 'EXECUTE')
      OR has_function_privilege('authenticated', 'internal.sm_block_profile(uuid,uuid)', 'EXECUTE') THEN
        RAISE EXCEPTION 'Unexpected verified or legacy interest execution grants';
    END IF;
END
$test$;

CREATE FUNCTION pg_temp.interest_id(kind text, number integer) RETURNS uuid LANGUAGE sql IMMUTABLE AS $test$
    SELECT ('e2190000-0000-4000-9700-000000000' || kind || lpad(number::text, 2, '0'))::uuid
$test$;
CREATE FUNCTION pg_temp.interest_actor(number integer, method text DEFAULT 'password') RETURNS void LANGUAGE plpgsql AS $test$
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.interest_id('1', number),
        'amr', jsonb_build_array(jsonb_build_object('method', method)))::text, true);
END
$test$;

-- The rest of the setup uses synthetic SQL rows and stand-in Storage metadata only.
ALTER TABLE storage.objects ADD COLUMN metadata jsonb;
UPDATE storage.buckets SET file_size_limit = 2097152, allowed_mime_types = ARRAY['image/jpeg'] WHERE id = 'profile-media';
INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
SELECT pg_temp.interest_id('1', n), 'authenticated', 'authenticated', 'interest-fixture-' || n || '@example.test', now()
FROM generate_series(1, 6) AS n;
INSERT INTO matrimony.matrimonial_profiles (id, created_by_account_id, subject_account_id, display_name, date_of_birth,
    community_id, about_me, status, published_at)
SELECT pg_temp.interest_id('2', n), pg_temp.interest_id('1', n), pg_temp.interest_id('1', n), 'Interest fixture ' || n,
       (current_date - interval '32 years')::date, community.id, 'Private introduction', 'active', now() - interval '1 day'
FROM generate_series(1, 6) AS n CROSS JOIN catalog.communities AS community WHERE community.code = 'lingayat';
INSERT INTO matrimony.partner_preferences (profile_id, age_mode, minimum_age, maximum_age)
SELECT pg_temp.interest_id('2', n), CASE WHEN n = 6 THEN 'strict' ELSE 'any' END,
       CASE WHEN n = 6 THEN 18 END, CASE WHEN n = 6 THEN 20 END
FROM generate_series(1, 6) AS n;
INSERT INTO matrimony.profile_privacy_settings (profile_id, discoverable)
SELECT pg_temp.interest_id('2', n), n <> 1 FROM generate_series(1, 6) AS n;
INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
VALUES (pg_temp.interest_id('4', 1), 'terms', 'interest-current', 'fixture://interest/terms', repeat('a', 64), now() - interval '1 day'),
       (pg_temp.interest_id('4', 2), 'privacy', 'interest-current', 'fixture://interest/privacy', repeat('b', 64), now() - interval '1 day');
INSERT INTO compliance.consent_records (account_id, profile_id, purpose_code, policy_version_id)
SELECT pg_temp.interest_id('1', n), pg_temp.interest_id('2', n), policy.policy_type, policy.id
FROM generate_series(1, 6) AS n CROSS JOIN compliance.policy_versions AS policy;
INSERT INTO media.member_photo_uploads (id, profile_id, account_id, request_id, slot, finalized_at, validated_at)
SELECT pg_temp.interest_id('3', n), pg_temp.interest_id('2', n), pg_temp.interest_id('1', n), gen_random_uuid(), 0, now(), now()
FROM generate_series(1, 6) AS n;
INSERT INTO media.media_assets (id, owner_account_id, bucket_id, storage_path, mime_type, size_bytes, moderation_status)
SELECT upload.id, upload.account_id, 'profile-media', internal.sm_member_photo_path(upload.id, true), 'image/jpeg', 128, 'approved'
FROM media.member_photo_uploads AS upload;
INSERT INTO media.profile_photos (id, profile_id, media_asset_id, display_order, is_primary, status)
SELECT upload.id, upload.profile_id, upload.id, 0, true, 'approved' FROM media.member_photo_uploads AS upload;
INSERT INTO storage.objects (bucket_id, name, metadata)
SELECT 'profile-media', internal.sm_member_photo_path(upload.id, true), '{"mimetype":"image/jpeg","size":128}'::jsonb
FROM media.member_photo_uploads AS upload;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    sender uuid := pg_temp.interest_id('2', 1);
    recipient uuid := pg_temp.interest_id('2', 2);
    third uuid := pg_temp.interest_id('2', 3);
    fourth uuid := pg_temp.interest_id('2', 4);
    fifth uuid := pg_temp.interest_id('2', 5);
    sixth uuid := pg_temp.interest_id('2', 6);
    request uuid := pg_temp.interest_id('5', 1);
    sent jsonb;
    accepted jsonb;
    declined jsonb;
    response jsonb;
    entries jsonb;
    acceptance_id uuid;
    decline_id uuid;
    blocked_id uuid;
    restricted_id uuid;
BEGIN
    PERFORM pg_temp.interest_actor(1, 'otp');
    BEGIN
        PERFORM public.sm_send_member_interest(sender, recipient, request);
        RAISE EXCEPTION 'A recovery session sent an interest';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_member_interests(sender);
        RAISE EXCEPTION 'A recovery session read interests';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    PERFORM pg_temp.interest_actor(1);
    sent := public.sm_send_member_interest(sender, recipient, request);
    acceptance_id := (sent ->> 'interest_id')::uuid;
    IF acceptance_id IS NULL OR sent ->> 'status' IS DISTINCT FROM 'pending' OR sent -> 'connection_id' IS DISTINCT FROM 'null'::jsonb
        OR public.sm_send_member_interest(sender, recipient, request) IS DISTINCT FROM sent THEN
        RAISE EXCEPTION 'Send and same-key retry did not return the same pending interest';
    END IF;
    BEGIN
        PERFORM public.sm_send_member_interest(sender, third, request);
        RAISE EXCEPTION 'The same request ID was accepted for another target';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_send_member_interest(sender, recipient, gen_random_uuid());
        RAISE EXCEPTION 'A second pending interest was accepted for the same pair';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_send_member_interest(sender, sixth, gen_random_uuid());
        RAISE EXCEPTION 'A member overrode the recipient age range';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_respond_member_interest(sender, acceptance_id, true);
        RAISE EXCEPTION 'The sender responded to its outgoing interest';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    decline_id := (public.sm_send_member_interest(sender, third, pg_temp.interest_id('5', 2)) ->> 'interest_id')::uuid;
    blocked_id := (public.sm_send_member_interest(sender, fourth, pg_temp.interest_id('5', 3)) ->> 'interest_id')::uuid;
    restricted_id := (public.sm_send_member_interest(sender, fifth, pg_temp.interest_id('5', 4)) ->> 'interest_id')::uuid;
    entries := public.sm_member_interests(sender);
    IF jsonb_array_length(entries) <> 4 OR EXISTS (SELECT 1 FROM jsonb_array_elements(entries) AS item
        WHERE item ->> 'direction' <> 'sent' OR item ?| ARRAY['date_of_birth','actor_account_id','idempotency_key','about_me','download_path'])
        OR EXISTS (SELECT 1 FROM (
            SELECT (item ->> 'interest_id')::uuid AS id, lag((item ->> 'interest_id')::uuid) OVER (ORDER BY ordering) AS previous
            FROM jsonb_array_elements(entries) WITH ORDINALITY AS ordered(item, ordering)
        ) AS order_check WHERE id > previous) THEN
        RAISE EXCEPTION 'Outbox projection or equal-time ordering failed';
    END IF;

    PERFORM pg_temp.interest_actor(6);
    IF public.sm_member_interests(sixth) IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'An unrelated account could list other interests';
    END IF;
    BEGIN
        PERFORM public.sm_member_interests(sender);
        RAISE EXCEPTION 'An unrelated account could read the sender outbox';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_respond_member_interest(sixth, acceptance_id, false);
        RAISE EXCEPTION 'An unrelated account decided an interest';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    PERFORM pg_temp.interest_actor(2, 'otp');
    BEGIN
        PERFORM public.sm_respond_member_interest(recipient, acceptance_id, true);
        RAISE EXCEPTION 'A recovery session responded to an interest';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_block_profile(recipient, sender);
        RAISE EXCEPTION 'A recovery session could mutate interest state by blocking';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM pg_temp.interest_actor(2);
    response := public.sm_member_interests(recipient) -> 0;
    IF (response ->> 'interest_id')::uuid IS DISTINCT FROM acceptance_id OR response ->> 'direction' IS DISTINCT FROM 'received'
         OR response ->> 'display_name' IS DISTINCT FROM 'Interest fixture 1' OR (response ->> 'profile_id')::uuid IS DISTINCT FROM sender THEN
        RAISE EXCEPTION 'The initial directed intent was not delivered to its recipient';
    END IF;
    accepted := public.sm_respond_member_interest(recipient, acceptance_id, true);
    IF accepted ->> 'status' IS DISTINCT FROM 'accepted' OR accepted ->> 'connection_id' IS NULL
        OR public.sm_respond_member_interest(recipient, acceptance_id, true) IS DISTINCT FROM accepted THEN
        RAISE EXCEPTION 'Acceptance did not create one replayable connection';
    END IF;
    BEGIN
        PERFORM public.sm_respond_member_interest(recipient, acceptance_id, false);
        RAISE EXCEPTION 'A conflicting decision replaced an acceptance';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;

    PERFORM pg_temp.interest_actor(3);
    declined := public.sm_respond_member_interest(third, decline_id, false);
    IF declined ->> 'status' IS DISTINCT FROM 'declined' OR declined -> 'connection_id' IS DISTINCT FROM 'null'::jsonb
        OR public.sm_respond_member_interest(third, decline_id, false) IS DISTINCT FROM declined THEN
        RAISE EXCEPTION 'Decline or exact retry did not preserve the decision';
    END IF;
    PERFORM pg_temp.interest_actor(1);
    IF public.sm_send_member_interest(sender, recipient, request) IS DISTINCT FROM accepted THEN
        RAISE EXCEPTION 'Exact send retry after acceptance did not return the current result';
    END IF;

    PERFORM pg_temp.interest_actor(4);
    PERFORM public.sm_block_profile(fourth, sender);
    IF public.sm_member_interests(fourth) IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'The blocker retained a hidden counterpart listing';
    END IF;
    BEGIN
        PERFORM public.sm_respond_member_interest(fourth, blocked_id, true);
        RAISE EXCEPTION 'A blocked interest could be accepted';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM pg_temp.interest_actor(1);
    BEGIN
        PERFORM public.sm_send_member_interest(sender, fourth, pg_temp.interest_id('5', 3));
        RAISE EXCEPTION 'An exact request retry exposed a blocked interest';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(public.sm_member_interests(sender)) AS item
               WHERE (item ->> 'interest_id')::uuid = blocked_id) THEN
        RAISE EXCEPTION 'The blocked counterpart remained in the sender list';
    END IF;
    PERFORM set_config('test.interests.accepted', acceptance_id::text, true);
    PERFORM set_config('test.interests.declined', decline_id::text, true);
    PERFORM set_config('test.interests.blocked', blocked_id::text, true);
    PERFORM set_config('test.interests.restricted', restricted_id::text, true);
END
$test$;

RESET ROLE;
UPDATE identity.accounts SET status = 'restricted' WHERE id = pg_temp.interest_id('1', 5);
UPDATE matrimony.profile_privacy_settings SET discoverable = false WHERE profile_id = pg_temp.interest_id('2', 2);

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    PERFORM pg_temp.interest_actor(2);
    BEGIN
        PERFORM public.sm_respond_member_interest(pg_temp.interest_id('2', 2), current_setting('test.interests.accepted')::uuid, true);
        RAISE EXCEPTION 'An interest response replay bypassed current recipient privacy';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
UPDATE matrimony.profile_privacy_settings SET discoverable = true WHERE profile_id = pg_temp.interest_id('2', 2);
UPDATE compliance.consent_records SET withdrawn_at = now() WHERE profile_id = pg_temp.interest_id('2', 2) AND purpose_code = 'privacy';

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    sender uuid := pg_temp.interest_id('2', 1);
    entries jsonb;
BEGIN
    PERFORM pg_temp.interest_actor(1);
    entries := public.sm_member_interests(sender);
    IF jsonb_array_length(entries) <> 1 OR entries -> 0 ->> 'interest_id' IS DISTINCT FROM current_setting('test.interests.declined') THEN
        RAISE EXCEPTION 'Restricted or withdrawn-consent peers remained in the inbox';
    END IF;
    BEGIN
        PERFORM public.sm_send_member_interest(sender, pg_temp.interest_id('2', 5), pg_temp.interest_id('5', 4));
        RAISE EXCEPTION 'A restricted peer was exposed on send retry';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM pg_temp.interest_actor(5);
    BEGIN
        PERFORM public.sm_respond_member_interest(pg_temp.interest_id('2', 5), current_setting('test.interests.restricted')::uuid, true);
        RAISE EXCEPTION 'A restricted recipient accepted an interest';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
DO $test$
DECLARE
    accepted uuid := current_setting('test.interests.accepted')::uuid;
    declined uuid := current_setting('test.interests.declined')::uuid;
BEGIN
    IF (SELECT count(*) FROM matching.connections WHERE interest_id = accepted AND status = 'active') <> 1
       OR EXISTS (SELECT 1 FROM matching.connections WHERE interest_id = declined)
       OR EXISTS (SELECT 1 FROM messaging.conversations AS chat JOIN matching.connections AS c ON c.id = chat.connection_id WHERE c.interest_id = accepted)
       OR (SELECT count(*) FROM matching.interest_events WHERE interest_id = accepted AND event_code IN ('sent','accepted')) <> 2
       OR (SELECT count(*) FROM matching.interest_events WHERE interest_id = declined AND event_code IN ('sent','declined')) <> 2
       OR (SELECT status FROM matching.interests WHERE id = current_setting('test.interests.blocked')::uuid) IS DISTINCT FROM 'withdrawn' THEN
        RAISE EXCEPTION 'Acceptance, decline, blocking or idempotent event persistence diverged';
    END IF;
END
$test$;

ROLLBACK;
