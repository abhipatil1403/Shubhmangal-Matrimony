-- Isolated member conversation candidate. Hosted execution requires separate founder approval.
BEGIN;

CREATE FUNCTION internal.sm_conversation_has_pair(p_conversation uuid, p_a uuid, p_b uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT count(*) = 2 AND count(*) FILTER (WHERE participant.profile_id IN (p_a, p_b)) = 2
    FROM messaging.conversation_participants AS participant WHERE participant.conversation_id = p_conversation
$function$;

CREATE FUNCTION internal.sm_lock_member_connection(p_profile uuid, p_connection uuid)
RETURNS matching.connections LANGUAGE plpgsql SET search_path TO '' AS $function$
DECLARE
    accepted matching.interests;
    connection matching.connections;
BEGIN
    PERFORM internal.sm_require_discovery_viewer(p_profile);
    SELECT interest.* INTO accepted FROM matching.connections AS c
    JOIN matching.interests AS interest ON interest.id = c.interest_id AND interest.status = 'accepted'
        AND c.profile_a_id = least(interest.sender_profile_id, interest.recipient_profile_id)
        AND c.profile_b_id = greatest(interest.sender_profile_id, interest.recipient_profile_id)
    WHERE c.id = p_connection AND c.status = 'active' AND p_profile IN (c.profile_a_id, c.profile_b_id);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Connection unavailable' USING ERRCODE = '42501';
    END IF;

    PERFORM internal.sm_lock_member_interest_pair(p_profile, accepted.sender_profile_id, accepted.recipient_profile_id);
    SELECT c.* INTO connection FROM matching.connections AS c
    JOIN matching.interests AS interest ON interest.id = c.interest_id AND interest.status = 'accepted'
        AND interest.sender_profile_id = accepted.sender_profile_id AND interest.recipient_profile_id = accepted.recipient_profile_id
    WHERE c.id = p_connection AND c.status = 'active' AND c.interest_id = accepted.id
        AND c.profile_a_id = least(accepted.sender_profile_id, accepted.recipient_profile_id)
        AND c.profile_b_id = greatest(accepted.sender_profile_id, accepted.recipient_profile_id)
    FOR SHARE OF c, interest;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Connection unavailable' USING ERRCODE = '42501';
    END IF;
    RETURN connection;
END
$function$;

CREATE FUNCTION internal.sm_lock_member_conversation(p_profile uuid, p_conversation uuid)
RETURNS matching.connections LANGUAGE plpgsql SET search_path TO '' AS $function$
DECLARE
    connection_id uuid;
    connection matching.connections;
BEGIN
    SELECT chat.connection_id INTO connection_id FROM messaging.conversations AS chat WHERE chat.id = p_conversation;
    connection := internal.sm_lock_member_connection(p_profile, connection_id);
    PERFORM internal.sm_chat_guard(p_profile, p_conversation);
    PERFORM 1 FROM messaging.conversations AS chat WHERE chat.id = p_conversation
        AND chat.connection_id = connection.id AND chat.status = 'active' FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Conversation unavailable' USING ERRCODE = '42501';
    END IF;
    PERFORM participant.profile_id FROM messaging.conversation_participants AS participant
    WHERE participant.conversation_id = p_conversation ORDER BY participant.profile_id FOR SHARE;
    IF NOT internal.sm_conversation_has_pair(p_conversation, connection.profile_a_id, connection.profile_b_id) THEN
        RAISE EXCEPTION 'Conversation unavailable' USING ERRCODE = '42501';
    END IF;
    RETURN connection;
END
$function$;

CREATE FUNCTION internal.sm_member_message_projection(p_message messaging.messages, p_profile uuid)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT jsonb_build_object('message_id', p_message.id,
        'direction', CASE WHEN p_message.sender_profile_id = p_profile THEN 'sent' ELSE 'received' END,
        'body', p_message.body, 'created_at', p_message.created_at)
$function$;

CREATE FUNCTION public.sm_member_connections(p_profile uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
BEGIN
    PERFORM internal.sm_require_discovery_viewer(p_profile);
    RETURN (
        SELECT coalesce(jsonb_agg(jsonb_build_object('connection_id', item.id, 'profile_id', item.peer_id,
            'display_name', item.display_name, 'conversation_id', item.conversation_id, 'last_message_at', item.last_message_at)
            ORDER BY item.activity_at DESC, item.id DESC), '[]'::jsonb)
        FROM (
            SELECT c.id, peer.id AS peer_id, peer.display_name, chat.id AS conversation_id,
                   message.created_at AS last_message_at, coalesce(message.created_at, c.created_at) AS activity_at
            FROM matching.connections AS c
            JOIN matching.interests AS interest ON interest.id = c.interest_id AND interest.status = 'accepted'
                AND c.profile_a_id = least(interest.sender_profile_id, interest.recipient_profile_id)
                AND c.profile_b_id = greatest(interest.sender_profile_id, interest.recipient_profile_id)
            JOIN matrimony.matrimonial_profiles AS peer ON peer.id = CASE WHEN c.profile_a_id = p_profile
                THEN c.profile_b_id ELSE c.profile_a_id END
            LEFT JOIN messaging.conversations AS chat ON chat.connection_id = c.id
            LEFT JOIN LATERAL (
                SELECT m.created_at FROM messaging.messages AS m WHERE m.conversation_id = chat.id AND m.deleted_at IS NULL
                    AND m.sender_profile_id IN (c.profile_a_id, c.profile_b_id)
                ORDER BY m.created_at DESC, m.id DESC LIMIT 1
            ) AS message ON true
            WHERE p_profile IN (c.profile_a_id, c.profile_b_id) AND c.status = 'active'
                AND internal.sm_member_interest_pair_eligible(interest.sender_profile_id, interest.recipient_profile_id)
                AND (chat.id IS NULL OR (chat.status = 'active' AND internal.sm_conversation_has_pair(chat.id, c.profile_a_id, c.profile_b_id)))
            ORDER BY coalesce(message.created_at, c.created_at) DESC, c.id DESC LIMIT 100
        ) AS item
    );
END
$function$;

CREATE FUNCTION public.sm_open_member_conversation(p_profile uuid, p_connection uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    connection matching.connections := internal.sm_lock_member_connection(p_profile, p_connection);
    chat messaging.conversations;
BEGIN
    SELECT c.* INTO chat FROM messaging.conversations AS c WHERE c.connection_id = connection.id FOR SHARE;
    IF NOT FOUND THEN
        INSERT INTO messaging.conversations (connection_id) VALUES (connection.id) RETURNING * INTO chat;
        INSERT INTO messaging.conversation_participants (conversation_id, profile_id)
        VALUES (chat.id, connection.profile_a_id), (chat.id, connection.profile_b_id);
    ELSIF chat.status <> 'active' OR NOT internal.sm_conversation_has_pair(chat.id, connection.profile_a_id, connection.profile_b_id) THEN
        RAISE EXCEPTION 'Conversation unavailable' USING ERRCODE = '42501';
    END IF;
    RETURN jsonb_build_object('conversation_id', chat.id);
END
$function$;

CREATE FUNCTION public.sm_send_member_message(p_profile uuid, p_conversation uuid, p_request uuid, p_body text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    normalized text := btrim(p_body, E' \t\r\n');
    saved messaging.messages;
    saved_id uuid;
BEGIN
    PERFORM internal.sm_lock_member_conversation(p_profile, p_conversation);
    IF p_request IS NULL OR normalized IS NULL OR length(normalized) NOT BETWEEN 1 AND 4000 THEN
        RAISE EXCEPTION 'Invalid message' USING ERRCODE = '22023';
    END IF;
    SELECT message.* INTO saved FROM messaging.messages AS message WHERE message.conversation_id = p_conversation
        AND message.sender_profile_id = p_profile AND message.client_message_id = p_request FOR SHARE;
    IF NOT FOUND THEN
        saved_id := public.sm_send_message(p_profile, p_conversation, p_request, normalized);
        SELECT message.* INTO STRICT saved FROM messaging.messages AS message WHERE message.id = saved_id FOR SHARE;
    END IF;
    IF saved.deleted_at IS NOT NULL OR saved.body IS DISTINCT FROM normalized THEN
        RAISE EXCEPTION 'Message request conflict' USING ERRCODE = '40001';
    END IF;
    RETURN internal.sm_member_message_projection(saved, p_profile);
END
$function$;

CREATE FUNCTION public.sm_member_messages(p_profile uuid, p_conversation uuid, p_before_at timestamptz DEFAULT NULL,
    p_before_id uuid DEFAULT NULL, p_limit integer DEFAULT 30)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    connection matching.connections := internal.sm_lock_member_conversation(p_profile, p_conversation);
    page_size integer := coalesce(p_limit, 30);
BEGIN
    IF page_size NOT BETWEEN 1 AND 50 OR (p_before_at IS NULL) <> (p_before_id IS NULL)
        OR (p_before_at IS NOT NULL AND NOT isfinite(p_before_at)) THEN
        RAISE EXCEPTION 'Invalid message page' USING ERRCODE = '22023';
    END IF;
    RETURN (
        WITH page AS MATERIALIZED (
            SELECT m AS message, m.id, m.created_at FROM messaging.messages AS m
            WHERE m.conversation_id = p_conversation AND m.deleted_at IS NULL
                AND m.sender_profile_id IN (connection.profile_a_id, connection.profile_b_id)
                AND (p_before_at IS NULL OR (m.created_at, m.id) < (p_before_at, p_before_id))
            ORDER BY m.created_at DESC, m.id DESC LIMIT page_size + 1
        ), visible AS (
            SELECT * FROM page ORDER BY created_at DESC, id DESC LIMIT page_size
        )
        SELECT jsonb_build_object('messages', coalesce(jsonb_agg(internal.sm_member_message_projection(message, p_profile)
            ORDER BY created_at DESC, id DESC), '[]'::jsonb), 'next_cursor', CASE WHEN (SELECT count(*) FROM page) > page_size THEN (
                SELECT jsonb_build_object('created_at', created_at, 'message_id', id) FROM visible ORDER BY created_at, id LIMIT 1
            ) END) FROM visible
    );
END
$function$;

REVOKE ALL ON FUNCTION public.sm_read_messages(uuid,uuid,timestamptz), public.sm_send_message(uuid,uuid,uuid,text)
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.sm_conversation_has_pair(uuid,uuid,uuid), internal.sm_lock_member_connection(uuid,uuid),
    internal.sm_lock_member_conversation(uuid,uuid), internal.sm_member_message_projection(messaging.messages,uuid)
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_member_connections(uuid), public.sm_open_member_conversation(uuid,uuid),
    public.sm_send_member_message(uuid,uuid,uuid,text), public.sm_member_messages(uuid,uuid,timestamptz,uuid,integer)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_member_connections(uuid), public.sm_open_member_conversation(uuid,uuid),
    public.sm_send_member_message(uuid,uuid,uuid,text), public.sm_member_messages(uuid,uuid,timestamptz,uuid,integer)
    TO authenticated;

COMMIT;
