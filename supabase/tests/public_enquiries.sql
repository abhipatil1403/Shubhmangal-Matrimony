\set ON_ERROR_STOP on
BEGIN;

DO $test$
DECLARE intake regprocedure := 'public.sm_submit_public_enquiry(uuid,text,text,text,text,text)'::regprocedure;
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The enquiries test requires its disposable loopback database';
    END IF;
    IF has_function_privilege('anon', intake, 'EXECUTE') OR has_function_privilege('authenticated', intake, 'EXECUTE')
        OR NOT has_function_privilege('service_role', intake, 'EXECUTE')
        OR NOT (SELECT p.prosecdef AND 'search_path=""' = ANY(p.proconfig) FROM pg_proc p WHERE p.oid = intake)
        OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'operations.public_enquiries'::regclass)
        OR EXISTS (SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) entry
                   WHERE p.oid = intake AND entry.grantee = 0 AND entry.privilege_type = 'EXECUTE')
        OR has_table_privilege('authenticated', 'operations.public_enquiries', 'SELECT,INSERT,UPDATE,DELETE')
        OR has_table_privilege('anon', 'operations.public_enquiries', 'SELECT,INSERT,UPDATE,DELETE')
        OR has_table_privilege('service_role', 'operations.public_enquiries', 'SELECT,INSERT,UPDATE,DELETE') THEN
        RAISE EXCEPTION 'Unexpected public enquiry access surface';
    END IF;
END
$test$;

SET LOCAL ROLE service_role;
DO $test$
DECLARE
    request uuid := '59a5e000-0000-4000-8000-000000000001';
    address text := 'test-enquiry@example.test';
    receipt jsonb := '{"received":true}';
BEGIN
    PERFORM set_config('request.jwt.claims', '{"role":"service_role","iss":"wrong-fixture"}', true);
    BEGIN
        PERFORM public.sm_submit_public_enquiry(request, address, NULL, 'profile', 'Synthetic enquiry message.', 'public-enquiry-1');
        RAISE EXCEPTION 'Unexpected gateway token accepted';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claims', '{"role":"service_role","iss":"shubhmangal-public-enquiry-fixture"}', true);
    BEGIN
        PERFORM public.sm_submit_public_enquiry(request, address, NULL, 'profile', 'Synthetic enquiry message.', NULL);
        RAISE EXCEPTION 'Enquiry accepted without consent';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_submit_public_enquiry(request, 'not-a-synthetic-address@example.com', NULL, 'profile', 'Synthetic enquiry message.', 'public-enquiry-1');
        RAISE EXCEPTION 'Fixture accepted a non-test address';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_submit_public_enquiry(request, address, NULL, 'unrestricted', repeat('a', 601), 'public-enquiry-1');
        RAISE EXCEPTION 'Malformed enquiry accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    IF public.sm_submit_public_enquiry(request, upper(address), 'Fixture enquiry', 'profile', 'Synthetic enquiry message.', 'public-enquiry-1') IS DISTINCT FROM receipt
        OR public.sm_submit_public_enquiry(request, address, 'Fixture enquiry', 'profile', 'Synthetic enquiry message.', 'public-enquiry-1') IS DISTINCT FROM receipt THEN
        RAISE EXCEPTION 'Enquiry was not accepted and retried with the same redacted receipt';
    END IF;
    BEGIN
        PERFORM public.sm_submit_public_enquiry(request, address, NULL, 'profile', 'A changed synthetic enquiry.', 'public-enquiry-1');
        RAISE EXCEPTION 'Enquiry retry overwrote the original request';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    PERFORM public.sm_submit_public_enquiry(gen_random_uuid(), address, NULL, 'privacy', 'Second synthetic enquiry.', 'public-enquiry-1');
    PERFORM public.sm_submit_public_enquiry(gen_random_uuid(), address, NULL, 'other', 'Third synthetic enquiry.', 'public-enquiry-1');
    BEGIN
        PERFORM public.sm_submit_public_enquiry(gen_random_uuid(), address, NULL, 'other', 'Fourth synthetic enquiry.', 'public-enquiry-1');
        RAISE EXCEPTION 'Durable address limit was bypassed';
    EXCEPTION WHEN program_limit_exceeded THEN NULL;
    END;
    IF public.sm_submit_public_enquiry(request, address, 'Fixture enquiry', 'profile', 'Synthetic enquiry message.', 'public-enquiry-1') IS DISTINCT FROM receipt THEN
        RAISE EXCEPTION 'Existing receipt blocked by the intake cap';
    END IF;
END
$test$;

RESET ROLE;
DO $test$
BEGIN
    IF (SELECT count(*) FROM operations.public_enquiries WHERE reply_email = 'test-enquiry@example.test') <> 3
        OR NOT EXISTS (
            SELECT 1 FROM operations.public_enquiries e JOIN operations.leads l ON l.id = e.lead_id
            WHERE e.request_id = '59a5e000-0000-4000-8000-000000000001' AND e.message = 'Synthetic enquiry message.'
                AND e.consented_at IS NOT NULL AND e.consent_version = 'public-enquiry-1' AND e.topic = 'profile'
                AND l.source = 'public_website' AND l.status = 'new' AND l.contact_name = 'Fixture enquiry'
                AND l.contact_phone IS NULL AND l.assigned_to_account_id IS NULL
        ) THEN
        RAISE EXCEPTION 'Enquiry did not atomically persist its lead and consent';
    END IF;
END
$test$;

ROLLBACK;
