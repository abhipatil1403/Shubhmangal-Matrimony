-- Isolated verified-member interest candidate. Hosted execution requires separate founder approval.
BEGIN;

CREATE INDEX interests_sender_recent ON matching.interests (sender_profile_id, created_at DESC, id DESC);
CREATE INDEX interests_recipient_recent ON matching.interests (recipient_profile_id, created_at DESC, id DESC);

CREATE FUNCTION internal.sm_member_interest_pair_eligible(p_sender uuid, p_recipient uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT EXISTS (
        SELECT 1 FROM matrimony.matrimonial_profiles AS sender
        JOIN matrimony.matrimonial_profiles AS recipient ON recipient.id = p_recipient
            AND recipient.subject_account_id <> sender.subject_account_id AND recipient.community_id = sender.community_id
        JOIN catalog.communities AS community ON community.id = sender.community_id AND community.code = 'lingayat' AND community.is_active
        JOIN identity.accounts AS sa ON sa.id = sender.subject_account_id AND sa.status = 'active'
        JOIN identity.accounts AS ra ON ra.id = recipient.subject_account_id AND ra.status = 'active'
        JOIN auth.users AS su ON su.id = sa.id AND su.email_confirmed_at IS NOT NULL
        JOIN auth.users AS ru ON ru.id = ra.id AND ru.email_confirmed_at IS NOT NULL
        JOIN matrimony.partner_preferences AS sp ON sp.profile_id = sender.id
        JOIN matrimony.partner_preferences AS rp ON rp.profile_id = recipient.id
        JOIN matrimony.profile_privacy_settings AS privacy ON privacy.profile_id = recipient.id AND privacy.discoverable
        WHERE sender.id = p_sender AND sender.status = 'active' AND recipient.status = 'active'
          AND sender.published_at <= now() AND recipient.published_at <= now()
          AND sender.date_of_birth <= (current_date - interval '18 years')::date
          AND recipient.date_of_birth <= (current_date - interval '18 years')::date
          AND (sp.age_mode <> 'strict' OR extract(year FROM age(recipient.date_of_birth)) BETWEEN sp.minimum_age AND sp.maximum_age)
          AND (rp.age_mode <> 'strict' OR extract(year FROM age(sender.date_of_birth)) BETWEEN rp.minimum_age AND rp.maximum_age)
          AND internal.sm_discovery_has_current_consent(sender.id, sender.subject_account_id)
          AND internal.sm_discovery_has_current_consent(recipient.id, recipient.subject_account_id)
          AND internal.sm_discovery_has_trusted_primary(sender.id, sender.subject_account_id)
          AND internal.sm_discovery_has_trusted_primary(recipient.id, recipient.subject_account_id)
          AND NOT EXISTS (SELECT 1 FROM matching.blocks AS block
              WHERE (block.profile_id = sender.id AND block.target_profile_id = recipient.id)
                 OR (block.profile_id = recipient.id AND block.target_profile_id = sender.id))
    )
$function$;

CREATE FUNCTION internal.sm_lock_member_interest_pair(p_actor_profile uuid, p_sender uuid, p_recipient uuid)
RETURNS void LANGUAGE plpgsql SET search_path TO '' AS $function$
BEGIN
    -- The same unordered pair lock protects sending, responding, and blocking.
    PERFORM internal.sm_pair_guard(p_sender, p_recipient);
    PERFORM account.id FROM identity.accounts AS account
    WHERE account.id IN (SELECT p.subject_account_id FROM matrimony.matrimonial_profiles AS p WHERE p.id IN (p_sender, p_recipient))
    ORDER BY account.id FOR SHARE;
    PERFORM p.id FROM matrimony.matrimonial_profiles AS p WHERE p.id IN (p_sender, p_recipient) ORDER BY p.id FOR SHARE;
    PERFORM privacy.profile_id FROM matrimony.profile_privacy_settings AS privacy WHERE privacy.profile_id = p_recipient FOR SHARE;
    PERFORM preference.profile_id FROM matrimony.partner_preferences AS preference
    WHERE preference.profile_id IN (p_sender, p_recipient) ORDER BY preference.profile_id FOR SHARE;
    LOCK TABLE compliance.policy_versions IN SHARE MODE;
    PERFORM consent.id FROM compliance.consent_records AS consent JOIN internal.sm_current_member_policies() AS policy
        ON policy.id = consent.policy_version_id AND policy.policy_type = consent.purpose_code
    WHERE consent.profile_id IN (p_sender, p_recipient) AND consent.withdrawn_at IS NULL ORDER BY consent.id FOR SHARE OF consent;
    PERFORM internal.sm_require_discovery_viewer(p_actor_profile);
    IF NOT internal.sm_member_interest_pair_eligible(p_sender, p_recipient) THEN
        RAISE EXCEPTION 'Interest pair unavailable' USING ERRCODE = '42501';
    END IF;
END
$function$;

CREATE FUNCTION internal.sm_member_interest_result(p_interest matching.interests)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO '' AS $function$
    SELECT jsonb_build_object('interest_id', p_interest.id,
        'status', CASE WHEN p_interest.status = 'pending' AND p_interest.expires_at <= now() THEN 'expired' ELSE p_interest.status END,
        'connection_id', (SELECT c.id FROM matching.connections AS c WHERE c.interest_id = p_interest.id AND c.status = 'active'))
$function$;

CREATE FUNCTION public.sm_send_member_interest(p_profile uuid, p_target uuid, p_request uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    saved matching.interests;
    interest_id uuid;
BEGIN
    PERFORM internal.sm_require_discovery_viewer(p_profile);
    IF p_target IS NULL OR p_target = p_profile OR p_request IS NULL THEN
        RAISE EXCEPTION 'Invalid interest request' USING ERRCODE = '22023';
    END IF;
    PERFORM internal.sm_lock_member_interest_pair(p_profile, p_profile, p_target);
    SELECT i.* INTO saved FROM matching.interests AS i WHERE i.actor_account_id = auth.uid() AND i.idempotency_key = p_request;
    IF FOUND THEN
        IF saved.sender_profile_id IS DISTINCT FROM p_profile OR saved.recipient_profile_id IS DISTINCT FROM p_target THEN
            RAISE EXCEPTION 'Interest request identifier already used' USING ERRCODE = '40001';
        END IF;
        RETURN internal.sm_member_interest_result(saved);
    END IF;

    IF EXISTS (SELECT 1 FROM matching.connections AS c
        WHERE c.profile_a_id = least(p_profile, p_target) AND c.profile_b_id = greatest(p_profile, p_target)) THEN
        RAISE EXCEPTION 'Interest pair already connected' USING ERRCODE = '40001';
    END IF;
    UPDATE matching.interests AS i SET status = 'expired', responded_at = now()
    WHERE i.status = 'pending' AND i.expires_at <= now()
      AND least(i.sender_profile_id, i.recipient_profile_id) = least(p_profile, p_target)
      AND greatest(i.sender_profile_id, i.recipient_profile_id) = greatest(p_profile, p_target);

    BEGIN
        -- The legacy definer still owns the atomic insert and sent event; client execution is withdrawn below.
        interest_id := public.sm_send_interest(p_profile, p_target, p_request);
    EXCEPTION WHEN unique_violation THEN
        RAISE EXCEPTION 'An interest for this pair or request is already pending' USING ERRCODE = '40001';
    END;
    SELECT i.* INTO STRICT saved FROM matching.interests AS i WHERE i.id = interest_id;
    RETURN internal.sm_member_interest_result(saved);
END
$function$;

CREATE FUNCTION public.sm_member_interests(p_profile uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO '' AS $function$
BEGIN
    PERFORM internal.sm_require_discovery_viewer(p_profile);
    RETURN (
        SELECT coalesce(jsonb_agg(internal.sm_member_interest_result(item.interest) || jsonb_build_object('direction', item.direction,
            'profile_id', item.peer_id, 'display_name', item.display_name, 'created_at', item.created_at)
            ORDER BY item.created_at DESC, item.interest_id DESC), '[]'::jsonb)
        FROM (
            SELECT i AS interest, i.id AS interest_id, i.created_at, peer.id AS peer_id, peer.display_name,
                   CASE WHEN i.sender_profile_id = p_profile THEN 'sent' ELSE 'received' END AS direction
            FROM matching.interests AS i
            JOIN matrimony.matrimonial_profiles AS peer ON peer.id = CASE WHEN i.sender_profile_id = p_profile
                THEN i.recipient_profile_id ELSE i.sender_profile_id END
            WHERE (i.sender_profile_id = p_profile OR i.recipient_profile_id = p_profile)
                AND internal.sm_member_interest_pair_eligible(i.sender_profile_id, i.recipient_profile_id)
            ORDER BY i.created_at DESC, i.id DESC LIMIT 100
        ) AS item
    );
END
$function$;

CREATE FUNCTION public.sm_respond_member_interest(p_profile uuid, p_interest uuid, p_accept boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE
    saved matching.interests;
    next_status text := CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END;
    connection uuid;
BEGIN
    PERFORM internal.sm_require_discovery_viewer(p_profile);
    IF p_accept IS NULL OR p_interest IS NULL THEN
        RAISE EXCEPTION 'Invalid interest response' USING ERRCODE = '22023';
    END IF;
    SELECT i.* INTO saved FROM matching.interests AS i WHERE i.id = p_interest AND i.recipient_profile_id = p_profile;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Interest unavailable' USING ERRCODE = '42501';
    END IF;
    PERFORM internal.sm_lock_member_interest_pair(p_profile, saved.sender_profile_id, p_profile);
    SELECT i.* INTO STRICT saved FROM matching.interests AS i WHERE i.id = p_interest FOR UPDATE;
    IF saved.status = next_status THEN
        IF NOT p_accept OR EXISTS (SELECT 1 FROM matching.connections AS c WHERE c.interest_id = p_interest AND c.status = 'active') THEN
            RETURN internal.sm_member_interest_result(saved);
        END IF;
    END IF;
    IF saved.status <> 'pending' OR saved.expires_at <= now() THEN
        RAISE EXCEPTION 'Interest response conflict' USING ERRCODE = '40001';
    END IF;

    IF p_accept THEN
        INSERT INTO matching.connections (profile_a_id, profile_b_id, interest_id)
        VALUES (least(saved.sender_profile_id, p_profile), greatest(saved.sender_profile_id, p_profile), p_interest)
        ON CONFLICT (profile_a_id, profile_b_id) DO NOTHING RETURNING id INTO connection;
        IF connection IS NULL THEN
            RAISE EXCEPTION 'Interest pair already connected' USING ERRCODE = '40001';
        END IF;
    END IF;
    UPDATE matching.interests SET status = next_status, responded_at = now() WHERE id = p_interest RETURNING * INTO saved;
    INSERT INTO matching.interest_events (interest_id, actor_account_id, event_code) VALUES (p_interest, auth.uid(), next_status);
    RETURN internal.sm_member_interest_result(saved);
END
$function$;

-- Blocking retains its safety effects even when the member's own profile is ineligible for discovery.
ALTER FUNCTION public.sm_block_profile(uuid,uuid) SET SCHEMA internal;
REVOKE ALL ON FUNCTION internal.sm_block_profile(uuid,uuid) FROM PUBLIC, anon, authenticated;
CREATE FUNCTION public.sm_block_profile(p_profile uuid, p_target uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.sm_member_entry() AS member JOIN matrimony.matrimonial_profiles AS profile
        ON profile.subject_account_id = member.account_id WHERE profile.id = p_profile) THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;
    PERFORM internal.sm_block_profile(p_profile, p_target);
END
$function$;

REVOKE ALL ON FUNCTION public.sm_send_interest(uuid,uuid,uuid), public.sm_respond_interest(uuid,uuid,boolean),
    public.sm_my_interests(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.sm_member_interest_pair_eligible(uuid,uuid), internal.sm_lock_member_interest_pair(uuid,uuid,uuid),
    internal.sm_member_interest_result(matching.interests) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sm_send_member_interest(uuid,uuid,uuid), public.sm_member_interests(uuid),
    public.sm_respond_member_interest(uuid,uuid,boolean), public.sm_block_profile(uuid,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_send_member_interest(uuid,uuid,uuid), public.sm_member_interests(uuid),
    public.sm_respond_member_interest(uuid,uuid,boolean), public.sm_block_profile(uuid,uuid) TO authenticated;

COMMIT;
