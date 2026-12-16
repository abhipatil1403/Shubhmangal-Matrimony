-- Isolated public enquiry intake candidate. Hosted execution requires separate founder approval.
BEGIN;

CREATE TABLE operations.public_enquiries (
    request_id uuid PRIMARY KEY,
    lead_id uuid NOT NULL UNIQUE REFERENCES operations.leads(id) ON DELETE CASCADE,
    reply_email text NOT NULL CHECK (reply_email ~ '^[a-z0-9][a-z0-9._+-]{0,63}@example\.test$'),
    topic text NOT NULL CHECK (topic IN ('getting_started', 'profile', 'privacy', 'other')),
    message text NOT NULL CHECK (char_length(message) BETWEEN 10 AND 600),
    consent_version text NOT NULL CHECK (consent_version = 'public-enquiry-1'),
    consented_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX public_enquiries_by_intake_time ON operations.public_enquiries (consented_at);
ALTER TABLE operations.public_enquiries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE operations.public_enquiries FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.sm_submit_public_enquiry(
    p_request uuid, p_email text, p_name text, p_topic text, p_message text, p_consent_version text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
    address text := lower(btrim(p_email));
    contact text := nullif(btrim(p_name), '');
    note text := btrim(replace(p_message, chr(13) || chr(10), chr(10)));
    prior record;
    lead uuid;
    recent_total bigint;
    recent_address bigint;
BEGIN
    IF claims ->> 'role' IS DISTINCT FROM 'service_role'
        OR claims ->> 'iss' IS DISTINCT FROM 'shubhmangal-public-enquiry-fixture' THEN
        RAISE EXCEPTION 'Isolated enquiry gateway required' USING ERRCODE = '42501';
    END IF;
    IF p_request IS NULL OR p_request::text !~ '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
        OR address IS NULL OR address !~ '^[a-z0-9][a-z0-9._+-]{0,63}@example\.test$'
        OR char_length(contact) > 80 OR contact ~ '[[:cntrl:]]'
        OR p_topic IS NULL OR p_topic NOT IN ('getting_started', 'profile', 'privacy', 'other')
        OR note IS NULL OR char_length(note) NOT BETWEEN 10 AND 600
        OR translate(note, chr(9) || chr(10), '') ~ '[[:cntrl:]]'
        OR p_consent_version IS DISTINCT FROM 'public-enquiry-1' THEN
        RAISE EXCEPTION 'Invalid public enquiry' USING ERRCODE = '22023';
    END IF;

    -- Serialize intake in the low-volume fixture so duplicates and durable limits stay atomic.
    PERFORM pg_advisory_xact_lock(hashtextextended('shubhmangal.public_enquiry_intake', 0));
    SELECT enquiry.reply_email, lead_row.contact_name, enquiry.topic, enquiry.message INTO prior
    FROM operations.public_enquiries AS enquiry
    JOIN operations.leads AS lead_row ON lead_row.id = enquiry.lead_id
    WHERE enquiry.request_id = p_request;
    IF FOUND THEN
        IF prior.reply_email IS DISTINCT FROM address OR prior.contact_name IS DISTINCT FROM contact
            OR prior.topic IS DISTINCT FROM p_topic OR prior.message IS DISTINCT FROM note THEN
            RAISE EXCEPTION 'Enquiry request changed' USING ERRCODE = '40001';
        END IF;
        RETURN '{"received":true}'::jsonb;
    END IF;

    SELECT count(*) FILTER (WHERE consented_at > now() - interval '1 hour'),
           count(*) FILTER (WHERE reply_email = address)
    INTO recent_total, recent_address
    FROM operations.public_enquiries WHERE consented_at > now() - interval '1 day';
    IF recent_total >= 60 OR recent_address >= 3 THEN
        RAISE EXCEPTION 'Enquiry intake limit' USING ERRCODE = '54000';
    END IF;

    INSERT INTO operations.leads (contact_name, source)
    VALUES (contact, 'public_website') RETURNING id INTO lead;
    INSERT INTO operations.public_enquiries (request_id, lead_id, reply_email, topic, message, consent_version)
    VALUES (p_request, lead, address, p_topic, note, p_consent_version);
    RETURN '{"received":true}'::jsonb;
END;
$function$;

REVOKE ALL ON FUNCTION public.sm_submit_public_enquiry(uuid,text,text,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sm_submit_public_enquiry(uuid,text,text,text,text,text) TO service_role;

COMMIT;
