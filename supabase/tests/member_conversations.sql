\set ON_ERROR_STOP on
BEGIN;

DO $test$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The member conversation regression requires a disposable loopback database';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_proc AS proc WHERE proc.oid IN (
            'public.sm_member_connections(uuid)'::regprocedure, 'public.sm_open_member_conversation(uuid,uuid)'::regprocedure,
            'public.sm_send_member_message(uuid,uuid,uuid,text)'::regprocedure, 'public.sm_member_messages(uuid,uuid,timestamptz,uuid,integer)'::regprocedure
        ) AND (NOT proc.prosecdef OR NOT coalesce('search_path=""' = ANY(proc.proconfig), false)
            OR NOT has_function_privilege('authenticated', proc.oid, 'EXECUTE') OR has_function_privilege('anon', proc.oid, 'EXECUTE')
            OR EXISTS (SELECT 1 FROM aclexplode(coalesce(proc.proacl, acldefault('f', proc.proowner))) AS entry
                       WHERE entry.grantee = 0 AND entry.privilege_type = 'EXECUTE'))
    ) OR has_function_privilege('authenticated', 'public.sm_read_messages(uuid,uuid,timestamptz)', 'EXECUTE')
        OR has_function_privilege('authenticated', 'public.sm_send_message(uuid,uuid,uuid,text)', 'EXECUTE')
        OR has_table_privilege('authenticated', 'messaging.messages', 'SELECT,INSERT,UPDATE,DELETE') THEN
        RAISE EXCEPTION 'Unexpected conversation or legacy access grants';
    END IF;
END
$test$;

CREATE FUNCTION pg_temp.conversation_id(kind text, number integer) RETURNS uuid LANGUAGE sql IMMUTABLE AS $test$
    SELECT ('e2110000-0000-4000-9700-000000000' || kind || lpad(number::text, 2, '0'))::uuid
$test$;
CREATE FUNCTION pg_temp.conversation_actor(number integer, method text DEFAULT 'password') RETURNS void LANGUAGE plpgsql AS $test$
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.conversation_id('1', number),
        'amr', jsonb_build_array(jsonb_build_object('method', method)))::text, true);
END
$test$;

-- Stand-in Storage metadata and synthetic profiles. No actual files are used by this SQL regression.
ALTER TABLE storage.objects ADD COLUMN metadata jsonb;
UPDATE storage.buckets SET file_size_limit = 2097152, allowed_mime_types = ARRAY['image/jpeg'] WHERE id = 'profile-media';
INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
SELECT pg_temp.conversation_id('1', n), 'authenticated', 'authenticated', 'conversation-fixture-' || n || '@example.test', now()
FROM generate_series(1, 4) AS n;
INSERT INTO matrimony.matrimonial_profiles (id, created_by_account_id, subject_account_id, display_name, date_of_birth,
    community_id, status, published_at)
SELECT pg_temp.conversation_id('2', n), pg_temp.conversation_id('1', n), pg_temp.conversation_id('1', n), 'Conversation fixture ' || n,
       (current_date - interval '32 years')::date, community.id, 'active', now() - interval '1 day'
FROM generate_series(1, 4) AS n CROSS JOIN catalog.communities AS community WHERE community.code = 'lingayat';
INSERT INTO matrimony.partner_preferences (profile_id) SELECT pg_temp.conversation_id('2', n) FROM generate_series(1, 4) AS n;
INSERT INTO matrimony.profile_privacy_settings (profile_id, discoverable)
SELECT pg_temp.conversation_id('2', n), true FROM generate_series(1, 4) AS n;
INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
VALUES (pg_temp.conversation_id('4', 1), 'terms', 'chat-current', 'fixture://conversation/terms', repeat('a', 64), now() - interval '1 day'),
       (pg_temp.conversation_id('4', 2), 'privacy', 'chat-current', 'fixture://conversation/privacy', repeat('b', 64), now() - interval '1 day');
INSERT INTO compliance.consent_records (account_id, profile_id, purpose_code, policy_version_id)
SELECT pg_temp.conversation_id('1', n), pg_temp.conversation_id('2', n), policy.policy_type, policy.id
FROM generate_series(1, 4) AS n CROSS JOIN compliance.policy_versions AS policy;
INSERT INTO media.member_photo_uploads (id, profile_id, account_id, request_id, slot, finalized_at, validated_at)
SELECT pg_temp.conversation_id('3', n), pg_temp.conversation_id('2', n), pg_temp.conversation_id('1', n), gen_random_uuid(), 0, now(), now()
FROM generate_series(1, 4) AS n;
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
    owner uuid := pg_temp.conversation_id('2', 1);
    peer uuid := pg_temp.conversation_id('2', 2);
    outsider uuid := pg_temp.conversation_id('2', 3);
    first_request uuid := pg_temp.conversation_id('5', 1);
    second_request uuid := pg_temp.conversation_id('5', 2);
    third_request uuid := pg_temp.conversation_id('5', 3);
    interest uuid;
    connection uuid;
    chat uuid;
    result jsonb;
    first_message jsonb;
    peer_message jsonb;
    latest jsonb;
    older jsonb;
    oldest jsonb;
    expected_ids uuid[];
BEGIN
    PERFORM pg_temp.conversation_actor(1);
    interest := (public.sm_send_member_interest(owner, peer, gen_random_uuid()) ->> 'interest_id')::uuid;
    PERFORM set_config('test.conversation.pending', (public.sm_send_member_interest(owner, pg_temp.conversation_id('2', 4),
        gen_random_uuid()) ->> 'interest_id'), true);
    PERFORM pg_temp.conversation_actor(2);
    connection := (public.sm_respond_member_interest(peer, interest, true) ->> 'connection_id')::uuid;
    result := public.sm_member_connections(peer);
    IF result IS DISTINCT FROM jsonb_build_array(jsonb_build_object('connection_id', connection, 'profile_id', owner,
        'display_name', 'Conversation fixture 1', 'conversation_id', NULL, 'last_message_at', NULL)) THEN
        RAISE EXCEPTION 'The accepted connection was not listed through the minimal projection';
    END IF;

    PERFORM pg_temp.conversation_actor(2, 'otp');
    BEGIN
        PERFORM public.sm_open_member_conversation(peer, connection);
        RAISE EXCEPTION 'A recovery session opened a conversation';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_member_connections(peer);
        RAISE EXCEPTION 'A recovery session listed connections';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    PERFORM pg_temp.conversation_actor(1);
    chat := (public.sm_open_member_conversation(owner, connection) ->> 'conversation_id')::uuid;
    IF chat IS NULL OR public.sm_open_member_conversation(owner, connection) IS DISTINCT FROM jsonb_build_object('conversation_id', chat)
        OR public.sm_member_messages(owner, chat) IS DISTINCT FROM '{"messages":[],"next_cursor":null}'::jsonb THEN
        RAISE EXCEPTION 'Fresh open, exact repeat or empty history failed';
    END IF;
    PERFORM pg_temp.conversation_actor(2);
    IF public.sm_open_member_conversation(peer, connection) ->> 'conversation_id' IS DISTINCT FROM chat::text THEN
        RAISE EXCEPTION 'The second participant did not open the same conversation';
    END IF;

    PERFORM pg_temp.conversation_actor(3);
    IF public.sm_member_connections(outsider) IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'An outsider listed someone else''s connection';
    END IF;
    BEGIN
        PERFORM public.sm_open_member_conversation(outsider, connection);
        RAISE EXCEPTION 'An outsider opened the connection';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_member_messages(outsider, chat);
        RAISE EXCEPTION 'An outsider read conversation history';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_send_member_message(outsider, chat, first_request, 'Outsider message');
        RAISE EXCEPTION 'An outsider sent a message';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    PERFORM pg_temp.conversation_actor(1);
    first_message := public.sm_send_member_message(owner, chat, first_request, E' \tFirst member message\n ');
    IF first_message ->> 'body' IS DISTINCT FROM 'First member message' OR first_message ->> 'direction' IS DISTINCT FROM 'sent'
        OR first_message ->> 'message_id' IS NULL OR first_message ->> 'created_at' IS NULL
        OR (SELECT count(*) FROM jsonb_object_keys(first_message)) <> 4
        OR public.sm_send_member_message(owner, chat, first_request, 'First member message') IS DISTINCT FROM first_message THEN
        RAISE EXCEPTION 'Send, normalization, message projection or exact retry failed';
    END IF;
    BEGIN
        PERFORM public.sm_send_member_message(owner, chat, first_request, 'Different content');
        RAISE EXCEPTION 'Changing the body reused a sent request';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_send_member_message(owner, chat, second_request, E' \t\n');
        RAISE EXCEPTION 'A whitespace-only message was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_member_messages(owner, chat, p_before_at => now());
        RAISE EXCEPTION 'A half cursor was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    PERFORM pg_temp.conversation_actor(2);
    peer_message := public.sm_send_member_message(peer, chat, first_request, 'Peer-scope duplicate request ID');
    result := public.sm_member_messages(peer, chat) -> 'messages';
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(result) AS item WHERE item ->> 'message_id' = first_message ->> 'message_id'
        AND item ->> 'direction' = 'received' AND item ->> 'body' = 'First member message') THEN
        RAISE EXCEPTION 'Peer history failed to show the message as received';
    END IF;
    PERFORM pg_temp.conversation_actor(1);
    result := public.sm_send_member_message(owner, chat, third_request, 'Third message at the same timestamp');
    SELECT array_agg(id ORDER BY id DESC) INTO expected_ids FROM unnest(ARRAY[(first_message ->> 'message_id')::uuid,
        (peer_message ->> 'message_id')::uuid, (result ->> 'message_id')::uuid]) AS messages(id);
    latest := public.sm_member_messages(owner, chat, p_limit => 1);
    older := public.sm_member_messages(owner, chat, (latest -> 'next_cursor' ->> 'created_at')::timestamptz,
        (latest -> 'next_cursor' ->> 'message_id')::uuid, 1);
    oldest := public.sm_member_messages(owner, chat, (older -> 'next_cursor' ->> 'created_at')::timestamptz,
        (older -> 'next_cursor' ->> 'message_id')::uuid, 1);
    IF ARRAY[(latest -> 'messages' -> 0 ->> 'message_id')::uuid, (older -> 'messages' -> 0 ->> 'message_id')::uuid,
        (oldest -> 'messages' -> 0 ->> 'message_id')::uuid] IS DISTINCT FROM expected_ids
        OR oldest -> 'next_cursor' IS DISTINCT FROM 'null'::jsonb THEN
        RAISE EXCEPTION 'Compound cursor skipped or repeated a tied message';
    END IF;
    PERFORM set_config('test.conversation.chat', chat::text, true);
    PERFORM set_config('test.conversation.connection', connection::text, true);
    PERFORM set_config('test.conversation.deleted', first_message ->> 'message_id', true);
END
$test$;

RESET ROLE;
INSERT INTO matching.connections (id, profile_a_id, profile_b_id, interest_id)
VALUES (pg_temp.conversation_id('6', 1), pg_temp.conversation_id('2', 1), pg_temp.conversation_id('2', 4), current_setting('test.conversation.pending')::uuid);
UPDATE messaging.messages SET deleted_at = now(), created_at = now() + interval '1 hour'
WHERE id = current_setting('test.conversation.deleted')::uuid;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    owner uuid := pg_temp.conversation_id('2', 1);
    chat uuid := current_setting('test.conversation.chat')::uuid;
    result jsonb;
BEGIN
    PERFORM pg_temp.conversation_actor(1);
    result := public.sm_member_connections(owner);
    IF jsonb_array_length(result) <> 1 OR (result -> 0 ->> 'last_message_at')::timestamptz IS DISTINCT FROM now()
        OR jsonb_array_length(public.sm_member_messages(owner, chat) -> 'messages') <> 2 THEN
        RAISE EXCEPTION 'A deleted message or pending interest remained visible';
    END IF;
    BEGIN
        PERFORM public.sm_open_member_conversation(owner, pg_temp.conversation_id('6', 1));
        RAISE EXCEPTION 'A connection without a matching accepted interest opened a conversation';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_send_member_message(owner, chat, pg_temp.conversation_id('5', 1), 'First member message');
        RAISE EXCEPTION 'A deleted message reappeared through an exact send retry';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;

    PERFORM pg_temp.conversation_actor(1, 'otp');
    BEGIN
        PERFORM public.sm_member_messages(owner, chat);
        RAISE EXCEPTION 'A recovery session read conversation history';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_send_member_message(owner, chat, gen_random_uuid(), 'Recovery message');
        RAISE EXCEPTION 'A recovery session sent a message';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
SAVEPOINT invalid_participants;
INSERT INTO messaging.conversation_participants (conversation_id, profile_id)
VALUES (current_setting('test.conversation.chat')::uuid, pg_temp.conversation_id('2', 3));
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    PERFORM pg_temp.conversation_actor(1);
    IF public.sm_member_connections(pg_temp.conversation_id('2', 1)) IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'A malformed three-participant conversation was listed';
    END IF;
    BEGIN
        PERFORM public.sm_member_messages(pg_temp.conversation_id('2', 1), current_setting('test.conversation.chat')::uuid);
        RAISE EXCEPTION 'A malformed three-participant conversation was exposed';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;
ROLLBACK TO SAVEPOINT invalid_participants;
RELEASE SAVEPOINT invalid_participants;

SAVEPOINT withdrawn_consent;
UPDATE compliance.consent_records SET withdrawn_at = now()
WHERE profile_id = pg_temp.conversation_id('2', 2) AND purpose_code = 'privacy';
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    PERFORM pg_temp.conversation_actor(1);
    BEGIN
        PERFORM public.sm_member_messages(pg_temp.conversation_id('2', 1), current_setting('test.conversation.chat')::uuid);
        RAISE EXCEPTION 'Withdrawn consent left message history available';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;
ROLLBACK TO SAVEPOINT withdrawn_consent;
RELEASE SAVEPOINT withdrawn_consent;

SAVEPOINT restricted_account;
UPDATE identity.accounts SET status = 'restricted' WHERE id = pg_temp.conversation_id('1', 2);
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    PERFORM pg_temp.conversation_actor(1);
    IF public.sm_member_connections(pg_temp.conversation_id('2', 1)) IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'A restricted peer remained visible in the connection list';
    END IF;
    BEGIN
        PERFORM public.sm_send_member_message(pg_temp.conversation_id('2', 1), current_setting('test.conversation.chat')::uuid,
            gen_random_uuid(), 'Restricted peer message');
        RAISE EXCEPTION 'A restricted peer could receive a new message';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;
ROLLBACK TO SAVEPOINT restricted_account;
RELEASE SAVEPOINT restricted_account;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    owner uuid := pg_temp.conversation_id('2', 1);
    peer uuid := pg_temp.conversation_id('2', 2);
    chat uuid := current_setting('test.conversation.chat')::uuid;
BEGIN
    PERFORM pg_temp.conversation_actor(2);
    PERFORM public.sm_block_profile(peer, owner);
    IF public.sm_member_connections(peer) IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'A blocked connection was still listed for the blocker';
    END IF;
    PERFORM pg_temp.conversation_actor(1);
    IF public.sm_member_connections(owner) IS DISTINCT FROM '[]'::jsonb THEN
        RAISE EXCEPTION 'A blocked connection was still listed for the blocked member';
    END IF;
    BEGIN
        PERFORM public.sm_member_messages(owner, chat);
        RAISE EXCEPTION 'A blocked member retained access to history';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_send_member_message(owner, chat, gen_random_uuid(), 'Blocked message');
        RAISE EXCEPTION 'A blocked member sent a message';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_open_member_conversation(owner, current_setting('test.conversation.connection')::uuid);
        RAISE EXCEPTION 'Blocking allowed the conversation to be reopened';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
DO $test$
DECLARE
    chat uuid := current_setting('test.conversation.chat')::uuid;
BEGIN
    IF (SELECT count(*) FROM messaging.messages WHERE conversation_id = chat) <> 3
        OR (SELECT count(*) FROM messaging.conversation_participants WHERE conversation_id = chat) <> 2
        OR (SELECT status FROM messaging.conversations WHERE id = chat) IS DISTINCT FROM 'restricted' THEN
        RAISE EXCEPTION 'Conversation reuse, atomic messages or block restriction did not persist';
    END IF;
END
$test$;

ROLLBACK;
