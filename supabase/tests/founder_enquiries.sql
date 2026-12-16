\set ON_ERROR_STOP on
BEGIN;

DO $fixture$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The founder enquiry test requires its disposable loopback database';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_proc AS p WHERE p.oid IN (
            'public.sm_founder_enquiry_queue(timestamptz,uuid)'::regprocedure,
            'public.sm_read_founder_enquiry(uuid)'::regprocedure,
            'public.sm_set_founder_enquiry_status(uuid,integer,text,text)'::regprocedure
        ) AND (NOT p.prosecdef OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
            OR has_function_privilege('anon', p.oid, 'EXECUTE')
            OR has_function_privilege('service_role', p.oid, 'EXECUTE')
            OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
            OR EXISTS (SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) AS acl
                       WHERE acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'))
    ) OR has_table_privilege('authenticated', 'operations.public_enquiries', 'SELECT,INSERT,UPDATE,DELETE') THEN
        RAISE EXCEPTION 'Unexpected founder enquiry access surface';
    END IF;
END
$fixture$;

CREATE TABLE IF NOT EXISTS auth.mfa_factors (
    user_id uuid NOT NULL REFERENCES auth.users(id),
    factor_type text NOT NULL,
    status text NOT NULL
);

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at) VALUES
    ('59170000-0000-4000-a010-000000000001', 'authenticated', 'authenticated', 'founder-triage@example.test', now()),
    ('59170000-0000-4000-a010-000000000002', 'authenticated', 'authenticated', 'outsider-triage@example.test', now());
INSERT INTO auth.mfa_factors (user_id, factor_type, status) VALUES
    ('59170000-0000-4000-a010-000000000001', 'totp', 'verified'),
    ('59170000-0000-4000-a010-000000000002', 'totp', 'verified');
INSERT INTO security.founder_operators (account_id) VALUES ('59170000-0000-4000-a010-000000000001');

SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role","iss":"shubhmangal-public-enquiry-fixture"}', true);
SELECT public.sm_submit_public_enquiry('59170000-0000-4000-a010-000000000003', 'intake-case@example.test',
    'Synthetic Enquirer', 'privacy', 'Synthetic message for this triage test.', 'public-enquiry-1');
RESET ROLE;

WITH leads AS (
    INSERT INTO operations.leads (source) SELECT 'public_website' FROM generate_series(1, 31) RETURNING id
)
INSERT INTO operations.public_enquiries (request_id, lead_id, reply_email, topic, message, consent_version, consented_at)
SELECT gen_random_uuid(), id, 'queue-case@example.test', 'other', 'Synthetic pagination case.', 'public-enquiry-1', now() - interval '1 hour'
FROM leads;

WITH lead AS (
    INSERT INTO operations.leads (source) VALUES ('other_channel') RETURNING id
)
INSERT INTO operations.public_enquiries (request_id, lead_id, reply_email, topic, message, consent_version)
SELECT gen_random_uuid(), id, 'other-case@example.test', 'other', 'Synthetic mislinked case.', 'public-enquiry-1'
FROM lead;

INSERT INTO operations.leads (source, contact_name) VALUES ('public_website', 'Unlinked synthetic lead');
SELECT set_config('test.founder_enquiry_id', lead_id::text, true) FROM operations.public_enquiries
WHERE request_id = '59170000-0000-4000-a010-000000000003';
SELECT set_config('test.founder_enquiry_other', id::text, true) FROM operations.leads WHERE source = 'other_channel';

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    actor record;
    lead uuid := current_setting('test.founder_enquiry_id')::uuid;
    founder uuid := '59170000-0000-4000-a010-000000000001';
    methods jsonb := '[{"method":"password"},{"method":"totp"}]';
    summary jsonb;
    detail record;
    cursor_row record;
    first_count integer;
    second_count integer;
BEGIN
    FOR actor IN SELECT * FROM (VALUES
        (founder, 'aal1', '[{"method":"password"}]'::jsonb),
        (founder, 'aal2', '[{"method":"otp"},{"method":"totp"}]'::jsonb),
        ('59170000-0000-4000-a010-000000000002'::uuid, 'aal2', methods)
    ) AS cases(subject, aal, amr) LOOP
        PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', actor.subject, 'aal', actor.aal, 'amr', actor.amr)::text, true);
        BEGIN
            PERFORM * FROM public.sm_founder_enquiry_queue(NULL, NULL);
            RAISE EXCEPTION 'Non-founder session read the queue';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
        BEGIN
            PERFORM * FROM public.sm_read_founder_enquiry(lead);
            RAISE EXCEPTION 'Non-founder session read enquiry detail';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
        BEGIN
            PERFORM * FROM public.sm_set_founder_enquiry_status(lead, 1, 'new', 'closed');
            RAISE EXCEPTION 'Non-founder session changed enquiry status';
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', founder, 'aal', 'aal2', 'amr', methods)::text, true);
    SELECT to_jsonb(q) INTO STRICT summary FROM public.sm_founder_enquiry_queue(NULL, NULL) AS q WHERE q.lead_id = lead;
    IF (SELECT count(*) FROM jsonb_object_keys(summary)) <> 4
        OR NOT (summary @> '{"topic":"privacy","status":"new"}'::jsonb) THEN
        RAISE EXCEPTION 'Queue summary is missing fields or exposes private data';
    END IF;
    SELECT count(*) INTO first_count FROM public.sm_founder_enquiry_queue(NULL, NULL);
    SELECT * INTO STRICT cursor_row FROM public.sm_founder_enquiry_queue(NULL, NULL)
        ORDER BY received_at, lead_id LIMIT 1;
    SELECT count(*) INTO second_count FROM public.sm_founder_enquiry_queue(cursor_row.received_at, cursor_row.lead_id);
    IF first_count <> 30 OR second_count <> 2 OR EXISTS (
        SELECT first.lead_id FROM public.sm_founder_enquiry_queue(NULL, NULL) AS first
        INTERSECT
        SELECT next.lead_id FROM public.sm_founder_enquiry_queue(cursor_row.received_at, cursor_row.lead_id) AS next
    ) THEN
        RAISE EXCEPTION 'Enquiry cursor skipped, repeated or leaked cases';
    END IF;
    BEGIN
        PERFORM * FROM public.sm_read_founder_enquiry(current_setting('test.founder_enquiry_other')::uuid);
        RAISE EXCEPTION 'Non-public lead returned through enquiry detail';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;

    SELECT * INTO STRICT detail FROM public.sm_read_founder_enquiry(lead);
    IF detail.reply_email <> 'intake-case@example.test' OR detail.contact_name <> 'Synthetic Enquirer'
        OR detail.message <> 'Synthetic message for this triage test.' OR detail.triage_version <> 1
        OR detail.consent_version <> 'public-enquiry-1' THEN
        RAISE EXCEPTION 'Enquiry detail was not linked to the original intake';
    END IF;
    SELECT * INTO STRICT detail FROM public.sm_set_founder_enquiry_status(lead, 1, 'new', 'closed');
    IF detail.status <> 'closed' OR detail.triage_version <> 2 THEN
        RAISE EXCEPTION 'Enquiry close was not saved';
    END IF;
    BEGIN
        PERFORM * FROM public.sm_set_founder_enquiry_status(lead, 1, 'new', 'do_not_contact');
        RAISE EXCEPTION 'Stale enquiry change succeeded';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    BEGIN
        PERFORM * FROM public.sm_set_founder_enquiry_status(lead, 2, 'new', 'do_not_contact');
        RAISE EXCEPTION 'Incorrect expected status succeeded';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    SELECT * INTO STRICT detail FROM public.sm_set_founder_enquiry_status(lead, 2, 'closed', 'do_not_contact');
    IF detail.status <> 'do_not_contact' OR detail.triage_version <> 3 THEN
        RAISE EXCEPTION 'Enquiry do-not-contact was not saved';
    END IF;
    BEGIN
        PERFORM * FROM public.sm_set_founder_enquiry_status(lead, 3, 'do_not_contact', 'closed');
        RAISE EXCEPTION 'Do-not-contact state could be overwritten';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
END
$test$;

RESET ROLE;
DO $test$
DECLARE
    lead uuid := current_setting('test.founder_enquiry_id')::uuid;
    founder uuid := '59170000-0000-4000-a010-000000000001';
BEGIN
    IF (SELECT status FROM operations.leads WHERE id = lead) <> 'do_not_contact'
        OR (SELECT count(*) FROM operations.lead_activities WHERE lead_id = lead AND actor_account_id = founder) <> 2
        OR (SELECT count(*) FROM compliance.audit_events WHERE resource_id = lead AND actor_account_id = founder
            AND action_code IN ('public_enquiry_read', 'public_enquiry_closed', 'public_enquiry_do_not_contact')) <> 3 THEN
        RAISE EXCEPTION 'Enquiry persistence, lead activity or audit is incorrect';
    END IF;
END
$test$;

ROLLBACK;
