-- SQL 06A: account and self-profile RPC foundation. Run as postgres.
BEGIN;
CREATE OR REPLACE FUNCTION public.sm_my_account()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 RETURN (SELECT jsonb_build_object('id',a.id,'display_name',a.display_name,'preferred_locale',a.preferred_locale,'status',a.status) FROM identity.accounts a WHERE a.id=auth.uid());
END; $$;
CREATE OR REPLACE FUNCTION public.sm_update_account(p_display_name text,p_locale text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 IF p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 100 OR p_locale IS NULL OR p_locale NOT IN ('en','mr','kn') THEN RAISE EXCEPTION 'Invalid account details' USING ERRCODE='22023'; END IF;
 UPDATE identity.accounts SET display_name=btrim(p_display_name),preferred_locale=p_locale,updated_at=now() WHERE id=auth.uid() AND status='active';
END; $$;
CREATE OR REPLACE FUNCTION public.sm_my_profiles()
RETURNS SETOF jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT to_jsonb(p) FROM matrimony.matrimonial_profiles p WHERE p.subject_account_id=auth.uid() ORDER BY p.created_at,p.id;
END; $$;
CREATE OR REPLACE FUNCTION public.sm_create_self_profile(p_display_name text,p_birth_date date)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id uuid; v_community uuid;
BEGIN
 PERFORM 1 FROM identity.accounts WHERE id=auth.uid() AND status='active' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 IF p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 100 OR p_birth_date IS NULL OR p_birth_date < DATE '1900-01-01' OR p_birth_date > (current_date - interval '18 years')::date THEN RAISE EXCEPTION 'Invalid adult profile details' USING ERRCODE='22023'; END IF;
 SELECT id INTO v_id FROM matrimony.matrimonial_profiles WHERE subject_account_id=auth.uid() ORDER BY created_at,id LIMIT 1;
 IF FOUND THEN RAISE EXCEPTION 'Self profile already exists' USING ERRCODE='23505'; END IF;
 SELECT id INTO STRICT v_community FROM catalog.communities WHERE code='lingayat' AND is_active;
 INSERT INTO matrimony.matrimonial_profiles(created_by_account_id,subject_account_id,display_name,date_of_birth,community_id) VALUES(auth.uid(),auth.uid(),btrim(p_display_name),p_birth_date,v_community) RETURNING id INTO v_id;
 INSERT INTO matrimony.profile_privacy_settings(profile_id) VALUES(v_id);
 INSERT INTO matrimony.partner_preferences(profile_id) VALUES(v_id);
 INSERT INTO identity.profile_access_grants(profile_id,account_id,relationship_type,access_role) VALUES(v_id,auth.uid(),'self','subject');
 INSERT INTO compliance.audit_events(actor_account_id,action_code,resource_type,resource_id) VALUES(auth.uid(),'profile_created','profile',v_id);
 RETURN v_id;
END; $$;
CREATE OR REPLACE FUNCTION public.sm_update_draft_intro(p_profile uuid,p_version integer,p_display_name text,p_about text)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_version integer;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 IF p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 100 OR length(coalesce(p_about,''))>2000 THEN RAISE EXCEPTION 'Invalid profile details' USING ERRCODE='22023'; END IF;
 UPDATE matrimony.matrimonial_profiles SET display_name=btrim(p_display_name),about_me=p_about,version=version+1,updated_at=now() WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required') AND version=p_version RETURNING version INTO v_version;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE='40001'; END IF;
 RETURN v_version;
END; $$;
CREATE OR REPLACE FUNCTION public.sm_mark_notification_read(p_notification uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 UPDATE notification.notifications SET read_at=coalesce(read_at,now()) WHERE id=p_notification AND account_id=auth.uid();
 RETURN FOUND;
END; $$;
REVOKE ALL ON FUNCTION public.sm_my_account() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_my_account() TO authenticated;
REVOKE ALL ON FUNCTION public.sm_update_account(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_update_account(text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.sm_my_profiles() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_my_profiles() TO authenticated;
REVOKE ALL ON FUNCTION public.sm_create_self_profile(text,date) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_create_self_profile(text,date) TO authenticated;
REVOKE ALL ON FUNCTION public.sm_update_draft_intro(uuid,integer,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_update_draft_intro(uuid,integer,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.sm_mark_notification_read(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_mark_notification_read(uuid) TO authenticated;
COMMIT;
SELECT p.proname AS function_name, has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute, has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname IN ('sm_my_account','sm_update_account','sm_my_profiles','sm_create_self_profile','sm_update_draft_intro','sm_mark_notification_read') ORDER BY p.proname;
