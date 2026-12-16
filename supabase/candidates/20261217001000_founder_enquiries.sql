-- Isolated founder triage candidate. Hosted execution requires separate founder approval.
BEGIN;

ALTER TABLE operations.public_enquiries
    ADD COLUMN triage_version integer NOT NULL DEFAULT 1 CHECK (triage_version > 0);

CREATE FUNCTION public.sm_founder_enquiry_queue(p_before_time timestamptz, p_before_id uuid)
RETURNS TABLE (lead_id uuid, topic text, status text, received_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
    PERFORM internal.sm_require_founder_operator();
    IF (p_before_time IS NULL) <> (p_before_id IS NULL) OR NOT coalesce(isfinite(p_before_time), true) THEN
        RAISE EXCEPTION 'Invalid enquiry cursor' USING ERRCODE = '22023';
    END IF;
    RETURN QUERY
    SELECT e.lead_id, e.topic, l.status, e.consented_at
    FROM operations.public_enquiries AS e
    JOIN operations.leads AS l ON l.id = e.lead_id AND l.source = 'public_website'
    WHERE p_before_time IS NULL OR (e.consented_at, e.lead_id) < (p_before_time, p_before_id)
    ORDER BY e.consented_at DESC, e.lead_id DESC
    LIMIT 30;
END
$function$;

CREATE FUNCTION public.sm_read_founder_enquiry(p_lead uuid)
RETURNS TABLE (
    lead_id uuid, topic text, status text, received_at timestamptz, contact_name text,
    reply_email text, message text, consent_version text, triage_version integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    founder uuid := internal.sm_require_founder_operator();
BEGIN
    RETURN QUERY
    SELECT e.lead_id, e.topic, l.status, e.consented_at, l.contact_name, e.reply_email,
           e.message, e.consent_version, e.triage_version
    FROM operations.public_enquiries AS e
    JOIN operations.leads AS l ON l.id = e.lead_id AND l.source = 'public_website'
    WHERE e.lead_id = p_lead FOR SHARE OF e, l;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Enquiry unavailable' USING ERRCODE = 'P0002';
    END IF;
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (founder, 'public_enquiry_read', 'lead', p_lead);
END
$function$;

CREATE FUNCTION public.sm_set_founder_enquiry_status(
    p_lead uuid, p_version integer, p_expected_status text, p_status text
)
RETURNS TABLE (lead_id uuid, topic text, status text, received_at timestamptz, triage_version integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    founder uuid := internal.sm_require_founder_operator();
    current_status text;
    current_version integer;
    activity_code text;
BEGIN
    IF p_lead IS NULL OR p_version IS NULL OR p_version < 1 OR p_expected_status IS NULL OR p_status IS NULL
        OR p_status NOT IN ('closed', 'do_not_contact') THEN
        RAISE EXCEPTION 'Invalid enquiry decision' USING ERRCODE = '22023';
    END IF;
    SELECT l.status, e.triage_version INTO current_status, current_version
    FROM operations.public_enquiries AS e
    JOIN operations.leads AS l ON l.id = e.lead_id AND l.source = 'public_website'
    WHERE e.lead_id = p_lead FOR UPDATE OF e, l;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Enquiry unavailable' USING ERRCODE = 'P0002';
    END IF;
    IF current_version <> p_version OR current_status <> p_expected_status THEN
        RAISE EXCEPTION 'Enquiry changed' USING ERRCODE = '40001';
    END IF;
    IF current_status <> 'new' AND NOT (current_status = 'closed' AND p_status = 'do_not_contact') THEN
        RAISE EXCEPTION 'Enquiry decision is not available in this state' USING ERRCODE = '22023';
    END IF;

    UPDATE operations.leads AS l SET status = p_status WHERE l.id = p_lead;
    UPDATE operations.public_enquiries AS e SET triage_version = e.triage_version + 1 WHERE e.lead_id = p_lead;
    activity_code := CASE p_status WHEN 'closed' THEN 'public_enquiry_closed' ELSE 'public_enquiry_do_not_contact' END;
    INSERT INTO operations.lead_activities (lead_id, actor_account_id, activity) VALUES (p_lead, founder, activity_code);
    INSERT INTO compliance.audit_events (actor_account_id, action_code, resource_type, resource_id)
    VALUES (founder, activity_code, 'lead', p_lead);

    RETURN QUERY SELECT e.lead_id, e.topic, p_status, e.consented_at, e.triage_version
    FROM operations.public_enquiries AS e WHERE e.lead_id = p_lead;
END
$function$;

REVOKE ALL ON FUNCTION public.sm_founder_enquiry_queue(timestamptz, uuid), public.sm_read_founder_enquiry(uuid),
    public.sm_set_founder_enquiry_status(uuid, integer, text, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sm_founder_enquiry_queue(timestamptz, uuid), public.sm_read_founder_enquiry(uuid),
    public.sm_set_founder_enquiry_status(uuid, integer, text, text) TO authenticated;

COMMIT;
