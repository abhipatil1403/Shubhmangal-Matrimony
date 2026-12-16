\set ON_ERROR_STOP on
BEGIN;

DO $test$
BEGIN
    IF current_database() <> 'shubhmangal_m02_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
        RAISE EXCEPTION 'The member discovery regression requires a disposable loopback database';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_proc AS proc WHERE proc.oid IN (
            'public.sm_discover(uuid,integer)'::regprocedure, 'public.sm_member_discover(uuid,uuid,integer,uuid)'::regprocedure
        ) AND (NOT proc.prosecdef OR NOT coalesce('search_path=""' = ANY(proc.proconfig), false)
            OR NOT has_function_privilege('authenticated', proc.oid, 'EXECUTE') OR has_function_privilege('anon', proc.oid, 'EXECUTE')
            OR EXISTS (SELECT 1 FROM aclexplode(coalesce(proc.proacl, acldefault('f', proc.proowner))) AS entry
                       WHERE entry.grantee = 0 AND entry.privilege_type = 'EXECUTE'))
    ) OR has_function_privilege('authenticated', 'internal.sm_discovery_eligible_page(uuid,uuid,integer,uuid,boolean)', 'EXECUTE') THEN
        RAISE EXCEPTION 'Unexpected discovery exposure or legacy grant change';
    END IF;
END
$test$;

CREATE FUNCTION pg_temp.discovery_id(kind text, number integer) RETURNS uuid LANGUAGE sql IMMUTABLE AS $test$
    SELECT ('e2170000-0000-4000-9700-000000000' || kind || lpad(number::text, 2, '0'))::uuid
$test$;

-- Stand-in metadata only. No Storage service, customer data or physical objects are part of this SQL test.
ALTER TABLE storage.objects ADD COLUMN metadata jsonb;
UPDATE storage.buckets SET file_size_limit = 2097152, allowed_mime_types = ARRAY['image/jpeg'] WHERE id = 'profile-media';

INSERT INTO catalog.states (id, country_id, name)
SELECT pg_temp.discovery_id('4', 1), id, 'Discovery fixture state' FROM catalog.countries WHERE code = 'IN';
INSERT INTO catalog.districts (id, state_id, name)
VALUES (pg_temp.discovery_id('4', 2), pg_temp.discovery_id('4', 1), 'Discovery fixture district');
INSERT INTO catalog.cities (id, district_id, name)
VALUES (pg_temp.discovery_id('4', 3), pg_temp.discovery_id('4', 2), 'Fixture City A'),
       (pg_temp.discovery_id('4', 4), pg_temp.discovery_id('4', 2), 'Fixture City B');
INSERT INTO catalog.communities (id, code, name)
VALUES (pg_temp.discovery_id('4', 5), 'fixture-only', 'Synthetic other community');

INSERT INTO auth.users (id, aud, role, email, email_confirmed_at)
SELECT pg_temp.discovery_id('1', n), 'authenticated', 'authenticated', 'discovery-' || n || '@example.test',
       CASE WHEN n <> 16 THEN now() END
FROM generate_series(1, 24) n;
UPDATE identity.accounts SET status = 'restricted' WHERE id = pg_temp.discovery_id('1', 14);

INSERT INTO matrimony.matrimonial_profiles (id, created_by_account_id, subject_account_id, display_name, date_of_birth,
    community_id, current_city_id, about_me, status, published_at)
SELECT pg_temp.discovery_id('2', n), pg_temp.discovery_id('1', CASE WHEN n = 19 THEN 1 ELSE n END),
       pg_temp.discovery_id('1', CASE WHEN n = 19 THEN 1 ELSE n END), 'Discovery fixture ' || n,
       (current_date - make_interval(years => CASE n WHEN 9 THEN 44 WHEN 12 THEN 17 ELSE 32 END))::date,
       CASE WHEN n = 17 THEN pg_temp.discovery_id('4', 5) ELSE community.id END,
       pg_temp.discovery_id('4', CASE WHEN n = 3 THEN 4 ELSE 3 END), 'Private synthetic introduction',
       CASE n WHEN 15 THEN 'paused' WHEN 23 THEN 'draft' ELSE 'active' END,
       now() + make_interval(days => CASE n WHEN 2 THEN -5 WHEN 13 THEN 1 ELSE -2 END)
FROM generate_series(1, 24) n CROSS JOIN catalog.communities AS community WHERE community.code = 'lingayat';

INSERT INTO matrimony.partner_preferences (profile_id, age_mode, minimum_age, maximum_age)
SELECT pg_temp.discovery_id('2', n), CASE WHEN n IN (1, 8) THEN 'strict' ELSE 'any' END,
       CASE n WHEN 1 THEN 25 WHEN 8 THEN 18 END, CASE n WHEN 1 THEN 38 WHEN 8 THEN 20 END
FROM generate_series(1, 24) n WHERE n <> 18;
INSERT INTO matrimony.profile_privacy_settings (profile_id, discoverable, photo_visibility)
SELECT pg_temp.discovery_id('2', n), n NOT IN (1, 5), 'approved_requests'
FROM generate_series(1, 24) n WHERE n <> 22;
INSERT INTO matching.blocks (profile_id, target_profile_id)
VALUES (pg_temp.discovery_id('2', 1), pg_temp.discovery_id('2', 6)),
       (pg_temp.discovery_id('2', 7), pg_temp.discovery_id('2', 1));

INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
VALUES (pg_temp.discovery_id('5', 1), 'terms', 'discovery-current', 'fixture://discovery/terms', repeat('a', 64), now() - interval '1 day'),
       (pg_temp.discovery_id('5', 2), 'privacy', 'discovery-current', 'fixture://discovery/privacy', repeat('a', 64), now() - interval '1 day'),
       (pg_temp.discovery_id('5', 3), 'privacy', 'discovery-old', 'fixture://discovery/old', repeat('b', 64), now() - interval '2 days');
INSERT INTO compliance.consent_records (account_id, profile_id, purpose_code, policy_version_id, withdrawn_at)
SELECT profile.subject_account_id, profile.id, policy.kind,
       pg_temp.discovery_id('5', CASE WHEN policy.kind = 'terms' THEN 1 WHEN n = 21 THEN 3 ELSE 2 END),
       CASE WHEN n = 10 AND policy.kind = 'privacy' THEN now() END
FROM generate_series(1, 24) n JOIN matrimony.matrimonial_profiles AS profile ON profile.id = pg_temp.discovery_id('2', n)
CROSS JOIN (VALUES ('terms'), ('privacy')) AS policy(kind);
INSERT INTO identity.profile_access_grants (profile_id, account_id, relationship_type, access_role, consent_record_id)
SELECT consent.profile_id, pg_temp.discovery_id('1', 2), 'sibling', 'manager', consent.id
FROM compliance.consent_records AS consent WHERE consent.profile_id = pg_temp.discovery_id('2', 1) AND consent.purpose_code = 'terms';

INSERT INTO media.member_photo_uploads (id, profile_id, account_id, request_id, slot, finalized_at, validated_at)
SELECT pg_temp.discovery_id('3', n), profile.id, profile.subject_account_id, gen_random_uuid(), 0, now(),
       CASE WHEN n <> 11 THEN now() END
FROM generate_series(1, 24) n JOIN matrimony.matrimonial_profiles AS profile ON profile.id = pg_temp.discovery_id('2', n);
INSERT INTO media.media_assets (id, owner_account_id, bucket_id, storage_path, mime_type, size_bytes, moderation_status)
SELECT id, account_id, 'profile-media', internal.sm_member_photo_path(id, true), 'image/jpeg', 128, 'approved'
FROM media.member_photo_uploads;
INSERT INTO media.profile_photos (id, profile_id, media_asset_id, display_order, is_primary, status)
SELECT id, profile_id, id, 0, true, 'approved' FROM media.member_photo_uploads;
INSERT INTO storage.objects (bucket_id, name, metadata)
SELECT 'profile-media', internal.sm_member_photo_path(id, true), jsonb_build_object('mimetype', 'image/jpeg',
       'size', CASE WHEN id = pg_temp.discovery_id('3', 24) THEN 256 ELSE 128 END)
FROM media.member_photo_uploads WHERE id <> pg_temp.discovery_id('3', 20);

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
    viewer uuid := pg_temp.discovery_id('2', 1);
    member uuid := pg_temp.discovery_id('1', 1);
    item jsonb;
    first_page jsonb;
    second_page jsonb;
    end_page jsonb;
    legacy uuid[];
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', member, 'amr', '[{"method":"password"}]'::jsonb)::text, true);

    first_page := public.sm_member_discover(viewer, p_limit => 1);
    second_page := public.sm_member_discover(viewer, p_after => (first_page ->> 'next_cursor')::uuid, p_limit => 1);
    end_page := public.sm_member_discover(viewer, p_after => (second_page ->> 'next_cursor')::uuid, p_limit => 1);
    IF (first_page ->> 'next_cursor')::uuid IS DISTINCT FROM pg_temp.discovery_id('2', 2)
        OR (second_page ->> 'next_cursor')::uuid IS DISTINCT FROM pg_temp.discovery_id('2', 3)
        OR end_page -> 'next_cursor' IS DISTINCT FROM 'null'::jsonb
        OR ARRAY[(first_page -> 'profiles' -> 0 ->> 'id')::uuid, (second_page -> 'profiles' -> 0 ->> 'id')::uuid,
                 (end_page -> 'profiles' -> 0 ->> 'id')::uuid] IS DISTINCT FROM ARRAY[
            pg_temp.discovery_id('2', 2), pg_temp.discovery_id('2', 3), pg_temp.discovery_id('2', 4)]
        OR jsonb_array_length(public.sm_member_discover(viewer) -> 'profiles') <> 3 THEN
        RAISE EXCEPTION 'Bilateral eligibility or stable pagination returned unexpected candidates';
    END IF;
    item := first_page -> 'profiles' -> 0;
    IF item IS DISTINCT FROM jsonb_build_object('id', pg_temp.discovery_id('2', 2), 'display_name', 'Discovery fixture 2',
        'age', 32, 'city_id', pg_temp.discovery_id('4', 3), 'city_name', 'Fixture City A') THEN
        RAISE EXCEPTION 'Discovery projection leaked private fields or omitted display fields';
    END IF;
    IF public.sm_member_discover(viewer, p_city => pg_temp.discovery_id('4', 4)) -> 'profiles' -> 0 ->> 'city_name'
            IS DISTINCT FROM 'Fixture City B'
        OR jsonb_array_length(public.sm_member_discover(viewer, p_city => pg_temp.discovery_id('4', 4)) -> 'profiles') <> 1
        OR public.sm_member_discover(viewer, p_after => pg_temp.discovery_id('2', 4))
            IS DISTINCT FROM '{"profiles":[],"next_cursor":null}'::jsonb THEN
        RAISE EXCEPTION 'Literal city filter or empty page response failed';
    END IF;
    BEGIN
        PERFORM public.sm_member_discover(viewer, p_limit => 51);
        RAISE EXCEPTION 'An excessive page was accepted';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    SELECT array_agg((entry ->> 'id')::uuid ORDER BY position) INTO legacy
    FROM public.sm_discover(viewer) WITH ORDINALITY AS result(entry, position);
    IF legacy IS DISTINCT FROM ARRAY[pg_temp.discovery_id('2', 3), pg_temp.discovery_id('2', 4), pg_temp.discovery_id('2', 2)]
        OR EXISTS (SELECT 1 FROM public.sm_discover(viewer) AS result(entry) WHERE entry ? 'city_name')
        OR (SELECT count(*) FROM public.sm_discover(viewer, 0)) <> 1 THEN
        RAISE EXCEPTION 'Legacy discovery order, projection or bounded limit changed';
    END IF;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', member, 'amr', '[{"method":"otp"}]'::jsonb)::text, true);
    BEGIN
        PERFORM public.sm_member_discover(viewer);
        RAISE EXCEPTION 'Recovery session reached member discovery';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM public.sm_discover(viewer);
        RAISE EXCEPTION 'Recovery session reached legacy discovery';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.discovery_id('1', 2),
        'amr', '[{"method":"password"}]'::jsonb)::text, true);
    BEGIN
        PERFORM public.sm_member_discover(viewer);
        RAISE EXCEPTION 'A family management grant substituted for self ownership';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.discovery_id('1', 16),
        'amr', '[{"method":"password"}]'::jsonb)::text, true);
    BEGIN
        PERFORM public.sm_member_discover(pg_temp.discovery_id('2', 16));
        RAISE EXCEPTION 'An unconfirmed account could discover';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

RESET ROLE;
INSERT INTO compliance.policy_versions (id, policy_type, version, content_reference, content_hash, effective_at)
VALUES (pg_temp.discovery_id('5', 4), 'privacy', 'discovery-tied', 'fixture://discovery/tied', repeat('c', 64), now() - interval '1 day');

SET LOCAL ROLE authenticated;
DO $test$
BEGIN
    PERFORM set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.discovery_id('1', 1),
        'amr', '[{"method":"password"}]'::jsonb)::text, true);
    BEGIN
        PERFORM public.sm_member_discover(pg_temp.discovery_id('2', 1));
        RAISE EXCEPTION 'Discovery proceeded with an ambiguous policy version';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END
$test$;

ROLLBACK;
