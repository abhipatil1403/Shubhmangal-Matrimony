-- Core onboarding RPCs. No publication or staff privileges.
BEGIN;
CREATE OR REPLACE FUNCTION public.sm_update_draft_basics(p_profile uuid,p_version integer,p_gender text,p_marital text,p_language uuid,p_city uuid,p_height integer)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v integer;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 IF p_gender IS NULL OR p_gender NOT IN ('male','female') OR p_marital IS NULL OR p_marital NOT IN ('never_married','divorced','widowed','separated') OR p_language IS NULL OR p_city IS NULL OR (p_height IS NOT NULL AND p_height NOT BETWEEN 50 AND 300) THEN RAISE EXCEPTION 'Invalid basics' USING ERRCODE='22023'; END IF;
 UPDATE matrimony.matrimonial_profiles SET gender_code=p_gender,marital_status=p_marital,mother_tongue_id=p_language,current_city_id=p_city,height_cm=p_height,version=version+1,updated_at=now() WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required') AND version=p_version RETURNING version INTO v;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE='40001'; END IF;
 RETURN v;
END; $$;
CREATE OR REPLACE FUNCTION public.sm_update_age_preferences(p_profile uuid,p_version integer,p_min integer,p_max integer,p_mode text)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v integer;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 IF p_mode IS NULL OR p_mode NOT IN ('strict','flexible','any') OR (p_min IS NOT NULL AND p_min NOT BETWEEN 18 AND 120) OR (p_max IS NOT NULL AND p_max NOT BETWEEN 18 AND 120) OR p_min>p_max OR (p_mode='strict' AND (p_min IS NULL OR p_max IS NULL)) THEN RAISE EXCEPTION 'Invalid age preferences' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM matrimony.matrimonial_profiles WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required','active','paused') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable' USING ERRCODE='42501'; END IF;
 UPDATE matrimony.partner_preferences SET minimum_age=p_min,maximum_age=p_max,age_mode=p_mode,version=version+1,updated_at=now() WHERE profile_id=p_profile AND version=p_version RETURNING version INTO v;
 IF NOT FOUND THEN RAISE EXCEPTION 'Preference version conflict' USING ERRCODE='40001'; END IF;
 RETURN v;
END; $$;
CREATE OR REPLACE FUNCTION public.sm_record_onboarding_consent(p_profile uuid,p_policy uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v uuid; v_type text;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM matrimony.matrimonial_profiles WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable' USING ERRCODE='42501'; END IF;
 SELECT policy_type INTO v_type FROM compliance.policy_versions WHERE id=p_policy AND effective_at<=now() AND policy_type IN ('privacy','terms');
 IF NOT FOUND THEN RAISE EXCEPTION 'Invalid policy version' USING ERRCODE='22023'; END IF;
 IF EXISTS(SELECT 1 FROM compliance.policy_versions newer JOIN compliance.policy_versions chosen ON chosen.id=p_policy WHERE newer.policy_type=v_type AND newer.effective_at<=now() AND newer.effective_at>chosen.effective_at) THEN RAISE EXCEPTION 'Outdated policy version' USING ERRCODE='22023'; END IF;
 SELECT id INTO v FROM compliance.consent_records WHERE account_id=auth.uid() AND profile_id=p_profile AND policy_version_id=p_policy AND purpose_code=v_type AND withdrawn_at IS NULL LIMIT 1;
 IF FOUND THEN RETURN v; END IF;
 INSERT INTO compliance.consent_records(account_id,profile_id,policy_version_id,purpose_code) VALUES(auth.uid(),p_profile,p_policy,v_type) RETURNING id INTO v;
 INSERT INTO compliance.audit_events(actor_account_id,action_code,resource_type,resource_id) VALUES(auth.uid(),'consent_recorded','consent',v);
 RETURN v;
END; $$;
REVOKE ALL ON FUNCTION public.sm_update_draft_basics(uuid,integer,text,text,uuid,uuid,integer),public.sm_update_age_preferences(uuid,integer,integer,integer,text),public.sm_record_onboarding_consent(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.sm_update_draft_basics(uuid,integer,text,text,uuid,uuid,integer),public.sm_update_age_preferences(uuid,integer,integer,integer,text),public.sm_record_onboarding_consent(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_submit_profile(p_profile uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
UPDATE matrimony.matrimonial_profiles p SET status='submitted',version=version+1,updated_at=now() WHERE p.id=p_profile AND p.status IN ('draft','correction_required') AND p.gender_code IS NOT NULL AND p.marital_status IS NOT NULL AND p.current_city_id IS NOT NULL AND p.mother_tongue_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM (VALUES ('privacy'),('terms')) t(kind) WHERE NOT EXISTS (SELECT 1 FROM compliance.consent_records c JOIN compliance.policy_versions v ON v.id=c.policy_version_id WHERE c.profile_id=p.id AND c.account_id=auth.uid() AND c.withdrawn_at IS NULL AND c.purpose_code=t.kind AND v.policy_type=t.kind AND v.effective_at<=now() AND NOT EXISTS (SELECT 1 FROM compliance.policy_versions newer WHERE newer.policy_type=v.policy_type AND newer.effective_at<=now() AND newer.effective_at>v.effective_at)));
IF NOT FOUND THEN RAISE EXCEPTION 'Incomplete profile or consent'; END IF;
INSERT INTO compliance.audit_events(actor_account_id,action_code,resource_type,resource_id) VALUES(auth.uid(),'profile_submitted','profile',p_profile); END;
$$;
REVOKE ALL ON FUNCTION public.sm_submit_profile(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_submit_profile(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_discover(p_profile uuid,p_limit integer DEFAULT 20) RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
IF NOT EXISTS(SELECT 1 FROM matrimony.matrimonial_profiles WHERE id=p_profile AND status='active') THEN RAISE EXCEPTION 'Active profile required'; END IF;
RETURN QUERY SELECT jsonb_build_object('id',p.id,'display_name',p.display_name,'age',date_part('year',age(p.date_of_birth)),'city_id',p.current_city_id) FROM matrimony.matrimonial_profiles p JOIN matrimony.profile_privacy_settings v ON v.profile_id=p.id JOIN identity.accounts a ON a.id=p.subject_account_id JOIN matrimony.matrimonial_profiles me ON me.id=p_profile LEFT JOIN matrimony.partner_preferences pref ON pref.profile_id=me.id WHERE p.id<>p_profile AND p.status='active' AND a.status='active' AND v.discoverable AND p.community_id=me.community_id AND (pref.age_mode IS DISTINCT FROM 'strict' OR date_part('year',age(p.date_of_birth)) BETWEEN pref.minimum_age AND pref.maximum_age) AND NOT EXISTS(SELECT 1 FROM matching.blocks b WHERE (b.profile_id=p_profile AND b.target_profile_id=p.id) OR (b.profile_id=p.id AND b.target_profile_id=p_profile)) ORDER BY p.published_at DESC NULLS LAST,p.id LIMIT greatest(1,least(coalesce(p_limit,20),50)); END;
$$;
REVOKE ALL ON FUNCTION public.sm_discover(uuid,integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_discover(uuid,integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_block_profile(p_profile uuid,p_target uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_target IS NULL OR p_target=p_profile THEN RAISE EXCEPTION 'Invalid target'; END IF;
PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(least(p_profile,p_target)::text||greatest(p_profile,p_target)::text,0));
INSERT INTO matching.blocks(profile_id,target_profile_id) VALUES(p_profile,p_target) ON CONFLICT DO NOTHING;
UPDATE matching.interests SET status='withdrawn',responded_at=now() WHERE status='pending' AND ((sender_profile_id=p_profile AND recipient_profile_id=p_target) OR (sender_profile_id=p_target AND recipient_profile_id=p_profile));
UPDATE matching.connections SET status='restricted' WHERE profile_a_id=least(p_profile,p_target) AND profile_b_id=greatest(p_profile,p_target);
UPDATE messaging.conversations SET status='restricted' WHERE connection_id IN (SELECT id FROM matching.connections WHERE profile_a_id=least(p_profile,p_target) AND profile_b_id=greatest(p_profile,p_target));
UPDATE media.photo_access_grants SET revoked_at=now() WHERE revoked_at IS NULL AND ((requester_profile_id=p_profile AND target_profile_id=p_target) OR (requester_profile_id=p_target AND target_profile_id=p_profile));
UPDATE matching.contact_access_grants SET revoked_at=now() WHERE revoked_at IS NULL AND request_id IN (SELECT id FROM matching.contact_requests WHERE (requester_profile_id=p_profile AND target_profile_id=p_target) OR (requester_profile_id=p_target AND target_profile_id=p_profile)); END;
$$;
REVOKE ALL ON FUNCTION public.sm_block_profile(uuid,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_block_profile(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_notifications(p_limit integer DEFAULT 30) RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT to_jsonb(n) FROM notification.notifications n WHERE n.account_id=auth.uid() ORDER BY n.created_at DESC,n.id LIMIT greatest(1,least(coalesce(p_limit,30),100)); END;
$$;
REVOKE ALL ON FUNCTION public.sm_notifications(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_notifications(integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_open_support_ticket(p_subject text,p_category text,p_body text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v uuid; BEGIN IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_subject IS NULL OR length(btrim(p_subject)) NOT BETWEEN 1 AND 200 OR p_category IS NULL OR length(p_category) NOT BETWEEN 1 AND 80 OR p_body IS NULL OR length(btrim(p_body)) NOT BETWEEN 1 AND 4000 THEN RAISE EXCEPTION 'Invalid ticket'; END IF; INSERT INTO operations.support_tickets(requester_account_id,subject,category) VALUES(auth.uid(),btrim(p_subject),p_category) RETURNING id INTO v; INSERT INTO operations.support_messages(ticket_id,author_account_id,body) VALUES(v,auth.uid(),p_body); RETURN v; END;
$$;
REVOKE ALL ON FUNCTION public.sm_open_support_ticket(text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_open_support_ticket(text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_my_memberships(p_profile uuid) RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT to_jsonb(m) FROM billing.memberships m WHERE m.profile_id=p_profile ORDER BY m.created_at DESC; END;
$$;
REVOKE ALL ON FUNCTION public.sm_my_memberships(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_my_memberships(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_request_privacy(p_profile uuid,p_type text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_type IS NULL OR p_type NOT IN ('access','correction','deletion') THEN RAISE EXCEPTION 'Invalid request'; END IF; INSERT INTO compliance.privacy_requests(account_id,profile_id,request_type) VALUES(auth.uid(),p_profile,p_type) RETURNING id INTO v; RETURN v; END;
$$;
REVOKE ALL ON FUNCTION public.sm_request_privacy(uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_request_privacy(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_my_verification(p_profile uuid) RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT jsonb_build_object('id',v.id,'type',v.verification_type,'status',v.status,'submitted_at',v.submitted_at) FROM security.verification_cases v WHERE v.profile_id=p_profile ORDER BY v.submitted_at DESC; END;
$$;
REVOKE ALL ON FUNCTION public.sm_my_verification(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_my_verification(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.sm_revoke_family_access(p_profile uuid,p_grant uuid) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; UPDATE identity.profile_access_grants SET revoked_at=now() WHERE id=p_grant AND profile_id=p_profile AND account_id<>auth.uid() AND revoked_at IS NULL; RETURN FOUND; END;
$$;
REVOKE ALL ON FUNCTION public.sm_revoke_family_access(uuid,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_revoke_family_access(uuid,uuid) TO authenticated;

COMMIT;
SELECT p.proname AS function_name,has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute,has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname LIKE 'sm_%' ORDER BY p.proname;
