\set ON_ERROR_STOP on
BEGIN;

DO $test$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The signal regression requires a disposable loopback database';
    END IF;
END
$test$;

CREATE FUNCTION pg_temp.signal_id(kind text, number integer) RETURNS uuid LANGUAGE sql IMMUTABLE AS $test$
    SELECT ('e2120000-0000-4000-9700-000000000' || kind || lpad(number::text, 2, '0'))::uuid
$test$;
CREATE FUNCTION pg_temp.signal_actor(number integer, method text DEFAULT 'password') RETURNS void LANGUAGE plpgsql AS $test$
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.signal_id('1', number),
        'amr', jsonb_build_array(jsonb_build_object('method', method)))::text, true);
END
$test$;

-- The socket harness uses this same synthetic accepted pair with stand-in Storage metadata.
ALTER TABLE storage.objects ADD COLUMN metadata jsonb;
UPDATE storage.buckets SET file_size_limit = 2097152, allowed_mime_types = ARRAY['image/jpeg'] WHERE id = 'profile-media';
INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
SELECT pg_temp.signal_id('1', n), 'authenticated', 'authenticated', 'signal-fixture-' || n || '@example.test', now()
FROM generate_series(1, 3) AS n;
INSERT INTO matrimony.matrimonial_profiles (id, created_by_account_id, subject_account_id, display_name, date_of_birth,
    community_id, status, published_at)
SELECT pg_temp.signal_id('2', n), pg_temp.signal_id('1', n), pg_temp.signal_id('1', n), 'Signal fixture ' || n,
       (current_date - interval '32 years')::date, community.id, 'active', now() - interval '1 day'
FROM generate_series(1, 3) AS n CROSS JOIN catalog.communities AS community WHERE community.code = 'lingayat';
INSERT INTO matrimony.partner_preferences (profile_id) SELECT pg_temp.signal_id('2', n) FROM generate_series(1, 3) AS n;
INSERT INTO matrimony.profile_privacy_settings (profile_id, discoverable)
SELECT pg_temp.signal_id('2', n), true FROM generate_series(1, 3) AS n;
INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
VALUES (pg_temp.signal_id('4', 1), 'terms', 'signal-current', 'fixture://signal/terms', repeat('a', 64), now() - interval '1 day'),
       (pg_temp.signal_id('4', 2), 'privacy', 'signal-current', 'fixture://signal/privacy', repeat('b', 64), now() - interval '1 day');
INSERT INTO compliance.consent_records (account_id, profile_id, purpose_code, policy_version_id)
SELECT pg_temp.signal_id('1', n), pg_temp.signal_id('2', n), policy.policy_type, policy.id
FROM generate_series(1, 3) AS n CROSS JOIN compliance.policy_versions AS policy;
INSERT INTO media.member_photo_uploads (id, profile_id, account_id, request_id, slot, finalized_at, validated_at)
SELECT pg_temp.signal_id('3', n), pg_temp.signal_id('2', n), pg_temp.signal_id('1', n), gen_random_uuid(), 0, now(), now()
FROM generate_series(1, 3) AS n;
INSERT INTO media.media_assets (id, owner_account_id, bucket_id, storage_path, mime_type, size_bytes, moderation_status)
SELECT upload.id, upload.account_id, 'profile-media', internal.sm_member_photo_path(upload.id, true), 'image/jpeg', 128, 'approved'
FROM media.member_photo_uploads AS upload;
INSERT INTO media.profile_photos (id, profile_id, media_asset_id, display_order, is_primary, status)
SELECT upload.id, upload.profile_id, upload.id, 0, true, 'approved' FROM media.member_photo_uploads AS upload;
INSERT INTO storage.objects (bucket_id, name, metadata)
SELECT 'profile-media', internal.sm_member_photo_path(upload.id, true), '{"mimetype":"image/jpeg","size":128}'::jsonb
FROM media.member_photo_uploads AS upload;
INSERT INTO matching.interests (id, sender_profile_id, recipient_profile_id, actor_account_id, status, idempotency_key)
VALUES (pg_temp.signal_id('5', 2), pg_temp.signal_id('2', 1), pg_temp.signal_id('2', 2), pg_temp.signal_id('1', 1), 'accepted', gen_random_uuid());
INSERT INTO matching.connections (id, profile_a_id, profile_b_id, interest_id)
VALUES (pg_temp.signal_id('5', 3), pg_temp.signal_id('2', 1), pg_temp.signal_id('2', 2), pg_temp.signal_id('5', 2));
INSERT INTO messaging.conversations (id, connection_id) VALUES (pg_temp.signal_id('5', 1), pg_temp.signal_id('5', 3));
INSERT INTO messaging.conversation_participants (conversation_id, profile_id)
VALUES (pg_temp.signal_id('5', 1), pg_temp.signal_id('2', 1)), (pg_temp.signal_id('5', 1), pg_temp.signal_id('2', 2));

\if :{?signal_socket}
COMMIT;
\else

-- Check that unrelated permissive policies cannot broaden access to the reserved prefix.
CREATE POLICY signal_fixture_permissive ON realtime.messages TO anon, authenticated USING (true) WITH CHECK (true);
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    topic_a text := 'member-chat:' || pg_temp.signal_id('1', 1);
    sender uuid := pg_temp.signal_id('2', 1);
    conversation uuid := pg_temp.signal_id('5', 1);
    request uuid := pg_temp.signal_id('6', 1);
BEGIN
    PERFORM pg_temp.signal_actor(1);
    PERFORM public.sm_send_member_message(sender, conversation, request, 'Synthetic signal message');
    PERFORM public.sm_send_member_message(sender, conversation, request, 'Synthetic signal message');

    PERFORM set_config('realtime.topic', topic_a, true);
    IF (SELECT count(*) FROM realtime.messages WHERE topic = topic_a AND event = 'messages_changed') <> 1 THEN
        RAISE EXCEPTION 'The verified sender could not read exactly one signal for its topic';
    END IF;
    BEGIN
        INSERT INTO realtime.messages (topic, extension, event, private, payload) VALUES (topic_a, 'broadcast', 'messages_changed', true, 'null');
        RAISE EXCEPTION 'An authenticated member wrote a protected broadcast';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM pg_temp.signal_actor(3);
    IF EXISTS (SELECT 1 FROM realtime.messages WHERE topic = topic_a) THEN
        RAISE EXCEPTION 'A foreign member read an existing private topic';
    END IF;
    PERFORM pg_temp.signal_actor(1, 'otp');
    IF EXISTS (SELECT 1 FROM realtime.messages WHERE topic = topic_a) THEN
        RAISE EXCEPTION 'A recovery session read a protected topic';
    END IF;
    PERFORM pg_temp.signal_actor(1);
    PERFORM set_config('realtime.topic', 'unrelated-fixture', true);
    IF EXISTS (SELECT 1 FROM realtime.messages WHERE topic = topic_a) THEN
        RAISE EXCEPTION 'A protected row was readable without its matching topic context';
    END IF;
    INSERT INTO realtime.messages (topic, extension, event, private, payload)
    VALUES ('unrelated-fixture', 'broadcast', 'fixture_unrelated', true, 'null');
    IF NOT EXISTS (SELECT 1 FROM realtime.messages WHERE topic = 'unrelated-fixture') THEN
        RAISE EXCEPTION 'Member signal restrictions interfered with an unrelated policy';
    END IF;
END
$test$;

RESET ROLE;
SET LOCAL ROLE anon;
DO $test$
BEGIN
    PERFORM set_config('realtime.topic', 'member-chat:' || pg_temp.signal_id('1', 1), true);
    IF EXISTS (SELECT 1 FROM realtime.messages WHERE topic LIKE 'member-chat:%') THEN
        RAISE EXCEPTION 'Anonymous role read a protected signal';
    END IF;
END
$test$;

RESET ROLE;
UPDATE identity.accounts SET status = 'restricted' WHERE id = pg_temp.signal_id('1', 2);
INSERT INTO messaging.messages (conversation_id, sender_profile_id, sender_account_id, client_message_id, body)
VALUES (pg_temp.signal_id('5', 1), pg_temp.signal_id('2', 1), pg_temp.signal_id('1', 1), pg_temp.signal_id('6', 2), 'Suppressed restricted signal');
UPDATE identity.accounts SET status = 'active' WHERE id = pg_temp.signal_id('1', 2);
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    PERFORM pg_temp.signal_actor(2);
    PERFORM public.sm_block_profile(pg_temp.signal_id('2', 2), pg_temp.signal_id('2', 1));
END
$test$;

RESET ROLE;
INSERT INTO messaging.messages (conversation_id, sender_profile_id, sender_account_id, client_message_id, body)
VALUES (pg_temp.signal_id('5', 1), pg_temp.signal_id('2', 1), pg_temp.signal_id('1', 1), pg_temp.signal_id('6', 3), 'Suppressed blocked signal');

DO $test$
BEGIN
    IF (SELECT array_agg(topic ORDER BY topic) FROM realtime.messages WHERE event = 'messages_changed') IS DISTINCT FROM ARRAY[
        'member-chat:' || pg_temp.signal_id('1', 1), 'member-chat:' || pg_temp.signal_id('1', 2)]
       OR EXISTS (SELECT 1 FROM realtime.messages WHERE event = 'messages_changed'
                  AND (private IS DISTINCT FROM true OR payload IS DISTINCT FROM 'null'::jsonb)) THEN
        RAISE EXCEPTION 'Signal fan-out, payload privacy or restriction suppression failed';
    END IF;
END
$test$;

ROLLBACK;
\endif
