BEGIN;

CREATE OR REPLACE FUNCTION internal.sm_pair_guard(a uuid,b uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
IF a IS NULL OR b IS NULL OR a=b THEN RAISE EXCEPTION 'Invalid pair'; END IF;
PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(least(a,b)::text||greatest(a,b)::text,0));
IF NOT EXISTS(SELECT 1 FROM matrimony.matrimonial_profiles x JOIN matrimony.matrimonial_profiles y ON y.id=b JOIN identity.accounts ax ON ax.id=x.subject_account_id JOIN identity.accounts ay ON ay.id=y.subject_account_id WHERE x.id=a AND x.status='active' AND y.status='active' AND ax.status='active' AND ay.status='active' AND x.community_id=y.community_id AND x.subject_account_id<>y.subject_account_id AND x.date_of_birth<=current_date-interval '18 years' AND y.date_of_birth<=current_date-interval '18 years') OR EXISTS(SELECT 1 FROM matching.blocks WHERE (profile_id=a AND target_profile_id=b) OR (profile_id=b AND target_profile_id=a)) THEN RAISE EXCEPTION 'Pair unavailable' USING ERRCODE='42501'; END IF;
END;
$$;

REVOKE ALL ON FUNCTION internal.sm_pair_guard(uuid,uuid) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION internal.sm_pair_guard(uuid,uuid) TO postgres;

CREATE OR REPLACE FUNCTION public.sm_send_interest(p_profile uuid,p_target uuid,p_key uuid) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
PERFORM internal.sm_pair_guard(p_profile,p_target);
SELECT id INTO v FROM matching.interests WHERE actor_account_id=auth.uid() AND idempotency_key=p_key AND sender_profile_id=p_profile AND recipient_profile_id=p_target;
IF FOUND THEN RETURN v; END IF;
IF NOT EXISTS(SELECT 1 FROM matrimony.profile_privacy_settings WHERE profile_id=p_target AND discoverable) OR EXISTS(SELECT 1 FROM matching.connections WHERE profile_a_id=least(p_profile,p_target) AND profile_b_id=greatest(p_profile,p_target)) THEN RAISE EXCEPTION 'Target unavailable'; END IF;
INSERT INTO matching.interests(sender_profile_id,recipient_profile_id,actor_account_id,idempotency_key) VALUES(p_profile,p_target,auth.uid(),p_key) RETURNING id INTO v;
INSERT INTO matching.interest_events(interest_id,actor_account_id,event_code) VALUES(v,auth.uid(),'sent'); RETURN v; END;
$$;

REVOKE ALL ON FUNCTION public.sm_send_interest(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION public.sm_send_interest(uuid,uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_respond_interest(p_profile uuid,p_interest uuid,p_accept boolean) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE r matching.interests%ROWTYPE; c uuid; chat uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
SELECT * INTO r FROM matching.interests WHERE id=p_interest AND recipient_profile_id=p_profile;
IF NOT FOUND OR p_accept IS NULL THEN RAISE EXCEPTION 'Invalid interest'; END IF;
PERFORM internal.sm_pair_guard(p_profile,r.sender_profile_id);
UPDATE matching.interests SET status=CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END,responded_at=now() WHERE id=p_interest AND status='pending' AND (expires_at IS NULL OR expires_at>now());
IF NOT FOUND THEN RAISE EXCEPTION 'Interest unavailable'; END IF;
INSERT INTO matching.interest_events(interest_id,actor_account_id,event_code) VALUES(p_interest,auth.uid(),CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END);
IF NOT p_accept THEN RETURN NULL; END IF;
INSERT INTO matching.connections(profile_a_id,profile_b_id,interest_id) VALUES(least(p_profile,r.sender_profile_id),greatest(p_profile,r.sender_profile_id),p_interest) RETURNING id INTO c;
INSERT INTO messaging.conversations(connection_id) VALUES(c) RETURNING id INTO chat;
INSERT INTO messaging.conversation_participants(conversation_id,profile_id) VALUES(chat,p_profile),(chat,r.sender_profile_id); RETURN chat; END;
$$;

REVOKE ALL ON FUNCTION public.sm_respond_interest(uuid,uuid,boolean) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION public.sm_respond_interest(uuid,uuid,boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_my_interests(p_profile uuid) RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT to_jsonb(i)-'actor_account_id'-'idempotency_key' FROM matching.interests i WHERE (sender_profile_id=p_profile OR recipient_profile_id=p_profile) ORDER BY created_at DESC LIMIT 100; END;
$$;

REVOKE ALL ON FUNCTION public.sm_my_interests(uuid) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION public.sm_my_interests(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION internal.sm_chat_guard(p_profile uuid,p_chat uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE other_id uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
SELECT CASE WHEN c.profile_a_id=p_profile THEN c.profile_b_id ELSE c.profile_a_id END INTO other_id FROM messaging.conversations m JOIN matching.connections c ON c.id=m.connection_id WHERE m.id=p_chat AND p_profile IN(c.profile_a_id,c.profile_b_id);
IF NOT FOUND THEN RAISE EXCEPTION 'Access denied'; END IF;
PERFORM internal.sm_pair_guard(p_profile,other_id);
IF NOT EXISTS(SELECT 1 FROM messaging.conversations m JOIN matching.connections c ON c.id=m.connection_id WHERE m.id=p_chat AND m.status='active' AND c.status='active') THEN RAISE EXCEPTION 'Chat unavailable'; END IF; END;
$$;

REVOKE ALL ON FUNCTION internal.sm_chat_guard(uuid,uuid) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION internal.sm_chat_guard(uuid,uuid) TO postgres;

CREATE OR REPLACE FUNCTION public.sm_send_message(p_profile uuid,p_chat uuid,p_key uuid,p_body text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v uuid; BEGIN PERFORM internal.sm_chat_guard(p_profile,p_chat); IF p_body IS NULL OR length(btrim(p_body)) NOT BETWEEN 1 AND 4000 THEN RAISE EXCEPTION 'Invalid message'; END IF;
INSERT INTO messaging.messages(conversation_id,sender_profile_id,sender_account_id,client_message_id,body) VALUES(p_chat,p_profile,auth.uid(),p_key,btrim(p_body)) ON CONFLICT(conversation_id,sender_profile_id,client_message_id) DO NOTHING RETURNING id INTO v;
IF v IS NULL THEN SELECT id INTO v FROM messaging.messages WHERE conversation_id=p_chat AND sender_profile_id=p_profile AND client_message_id=p_key; ELSE UPDATE messaging.conversations SET last_message_at=now() WHERE id=p_chat; END IF; RETURN v; END;
$$;

REVOKE ALL ON FUNCTION public.sm_send_message(uuid,uuid,uuid,text) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION public.sm_send_message(uuid,uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_read_messages(p_profile uuid,p_chat uuid,p_before timestamptz DEFAULT NULL) RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN PERFORM internal.sm_chat_guard(p_profile,p_chat); RETURN QUERY SELECT jsonb_build_object('id',m.id,'sender_profile_id',m.sender_profile_id,'body',m.body,'created_at',m.created_at) FROM messaging.messages m WHERE conversation_id=p_chat AND deleted_at IS NULL AND (p_before IS NULL OR created_at<p_before) ORDER BY created_at DESC,id DESC LIMIT 50; END;
$$;

REVOKE ALL ON FUNCTION public.sm_read_messages(uuid,uuid,timestamptz) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION public.sm_read_messages(uuid,uuid,timestamptz) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_report_profile(p_profile uuid,p_target uuid,p_category text,p_description text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_target IS NULL OR p_target=p_profile OR p_category IS NULL OR length(btrim(p_category)) NOT BETWEEN 1 AND 80 OR length(p_description)>2000 THEN RAISE EXCEPTION 'Invalid report'; END IF; INSERT INTO security.reports(reporter_account_id,target_profile_id,category,description) VALUES(auth.uid(),p_target,btrim(p_category),p_description) RETURNING id INTO v; RETURN v; END;
$$;

REVOKE ALL ON FUNCTION public.sm_report_profile(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;

GRANT EXECUTE ON FUNCTION public.sm_report_profile(uuid,uuid,text,text) TO authenticated;

-- Structural checks: failures roll back this migration.
DO $$ DECLARE n integer; BEGIN
SELECT count(*) INTO n FROM pg_class c JOIN pg_namespace ns ON ns.oid=c.relnamespace WHERE ns.nspname IN ('identity','catalog','matrimony','security','compliance','matching','messaging','media','billing','operations','notification','internal') AND c.relkind='r' AND NOT c.relrowsecurity;
IF n<>0 THEN RAISE EXCEPTION 'Tables without RLS: %',n; END IF;
IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname LIKE 'sm\_%' ESCAPE '\' AND has_function_privilege('anon',p.oid,'EXECUTE')) THEN RAISE EXCEPTION 'Anonymous RPC access'; END IF;
IF (SELECT count(*) FROM storage.buckets WHERE id IN ('profile-media','verification-private') AND NOT public)<>2 THEN RAISE EXCEPTION 'Private bucket check failed'; END IF;
END $$;
COMMIT;
SELECT p.proname AS function_name,has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute,has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND left(p.proname,3)='sm_' ORDER BY 1;
