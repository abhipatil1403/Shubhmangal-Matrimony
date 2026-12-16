-- Optional candidate. Install only after the managed Realtime boundary has been verified in isolation.
BEGIN;

DO $preflight$
BEGIN
    IF to_regclass('realtime.messages') IS NULL OR to_regprocedure('realtime.topic()') IS NULL
        OR to_regprocedure('realtime.send(jsonb,text,text,boolean)') IS NULL THEN
        RAISE EXCEPTION 'Managed Realtime Broadcast from Database is required for member message signals';
    END IF;
    IF NOT (SELECT relrowsecurity FROM pg_catalog.pg_class WHERE oid = 'realtime.messages'::regclass)
        OR (SELECT count(*) FROM pg_catalog.pg_attribute WHERE attrelid = 'realtime.messages'::regclass
            AND attname IN ('topic', 'extension', 'private') AND NOT attisdropped) <> 3
        OR EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname IN ('anon', 'authenticated') AND (rolsuper OR rolbypassrls)) THEN
        RAISE EXCEPTION 'Managed Realtime policy boundary did not match the verified configuration';
    END IF;
END
$preflight$;

CREATE FUNCTION internal.sm_can_receive_member_chat_signal(p_topic text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
    SELECT EXISTS (SELECT 1 FROM public.sm_member_entry() AS member WHERE p_topic = 'member-chat:' || member.account_id::text)
$function$;

REVOKE ALL ON FUNCTION internal.sm_can_receive_member_chat_signal(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.sm_can_receive_member_chat_signal(text) TO authenticated;

-- The managed read-authorization probe inserts a row with topic and extension before taking the client role.
-- Delivery privacy is independently enforced by calling realtime.send with private=true.
CREATE POLICY sm_member_chat_signal_select ON realtime.messages FOR SELECT TO authenticated
USING (extension = 'broadcast' AND topic = (SELECT realtime.topic())
    AND (SELECT internal.sm_can_receive_member_chat_signal(realtime.topic())));

CREATE POLICY sm_member_chat_signal_select_guard ON realtime.messages AS RESTRICTIVE FOR SELECT TO authenticated
USING (CASE WHEN starts_with(coalesce(topic, ''), 'member-chat:') OR starts_with(coalesce((SELECT realtime.topic()), ''), 'member-chat:')
    THEN extension = 'broadcast' AND topic = (SELECT realtime.topic())
        AND (SELECT internal.sm_can_receive_member_chat_signal(realtime.topic())) ELSE true END);

CREATE POLICY sm_member_chat_signal_anon_guard ON realtime.messages AS RESTRICTIVE FOR SELECT TO anon
USING (NOT starts_with(coalesce(topic, ''), 'member-chat:') AND NOT starts_with(coalesce((SELECT realtime.topic()), ''), 'member-chat:'));

CREATE POLICY sm_member_chat_signal_insert_guard ON realtime.messages AS RESTRICTIVE FOR INSERT TO anon, authenticated
WITH CHECK (NOT starts_with(coalesce(topic, ''), 'member-chat:') AND NOT starts_with(coalesce((SELECT realtime.topic()), ''), 'member-chat:'));

CREATE POLICY sm_member_chat_signal_update_guard ON realtime.messages AS RESTRICTIVE FOR UPDATE TO anon, authenticated
USING (NOT starts_with(coalesce(topic, ''), 'member-chat:') AND NOT starts_with(coalesce((SELECT realtime.topic()), ''), 'member-chat:'))
WITH CHECK (NOT starts_with(coalesce(topic, ''), 'member-chat:') AND NOT starts_with(coalesce((SELECT realtime.topic()), ''), 'member-chat:'));

CREATE POLICY sm_member_chat_signal_delete_guard ON realtime.messages AS RESTRICTIVE FOR DELETE TO anon, authenticated
USING (NOT starts_with(coalesce(topic, ''), 'member-chat:') AND NOT starts_with(coalesce((SELECT realtime.topic()), ''), 'member-chat:'));

CREATE FUNCTION internal.sm_emit_member_message_signal()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    pair matching.connections;
    member_account uuid;
BEGIN
    SELECT c.* INTO pair FROM messaging.conversations AS conversation
    JOIN matching.connections AS c ON c.id = conversation.connection_id
    WHERE conversation.id = NEW.conversation_id AND NEW.sender_profile_id IN (c.profile_a_id, c.profile_b_id);
    IF NOT FOUND OR NEW.deleted_at IS NOT NULL THEN
        RETURN NULL;
    END IF;

    -- Use the same unordered advisory lock as 009 and 011 so a committed block wins before signaling.
    PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(pair.profile_a_id::text || pair.profile_b_id::text, 0));
    IF NOT EXISTS (
        SELECT 1 FROM messaging.conversations AS conversation
        JOIN matching.connections AS c ON c.id = conversation.connection_id AND c.id = pair.id
        JOIN matching.interests AS interest ON interest.id = c.interest_id AND interest.status = 'accepted'
            AND c.profile_a_id = least(interest.sender_profile_id, interest.recipient_profile_id)
            AND c.profile_b_id = greatest(interest.sender_profile_id, interest.recipient_profile_id)
        JOIN matrimony.matrimonial_profiles AS sender ON sender.id = NEW.sender_profile_id AND sender.subject_account_id = NEW.sender_account_id
        WHERE conversation.id = NEW.conversation_id AND conversation.status = 'active' AND c.status = 'active'
            AND c.profile_a_id = pair.profile_a_id AND c.profile_b_id = pair.profile_b_id
            AND internal.sm_conversation_has_pair(conversation.id, c.profile_a_id, c.profile_b_id)
            AND internal.sm_member_interest_pair_eligible(interest.sender_profile_id, interest.recipient_profile_id)
    ) THEN
        RETURN NULL;
    END IF;

    FOR member_account IN
        SELECT profile.subject_account_id FROM matrimony.matrimonial_profiles AS profile
        WHERE profile.id IN (pair.profile_a_id, pair.profile_b_id) ORDER BY profile.id
    LOOP
        -- Realtime adds an ID to object payloads. JSON null keeps the invalidation free of application data.
        PERFORM realtime.send('null'::jsonb, 'messages_changed', 'member-chat:' || member_account::text, true);
    END LOOP;
    RETURN NULL;
END
$function$;

REVOKE ALL ON FUNCTION internal.sm_emit_member_message_signal() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER sm_member_message_signal_after_insert AFTER INSERT ON messaging.messages
FOR EACH ROW EXECUTE FUNCTION internal.sm_emit_member_message_signal();

COMMIT;
