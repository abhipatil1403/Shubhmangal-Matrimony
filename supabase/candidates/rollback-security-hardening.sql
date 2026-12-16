-- REVIEW CANDIDATE. Separate founder approval is required for hosted execution.
BEGIN;
SET LOCAL search_path = pg_catalog;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $preflight$
BEGIN
    IF EXISTS (
        SELECT 1 FROM (VALUES
                 ('public.sm_discover(uuid,integer)'::regprocedure, '07e4e018610bd1aea6bd99653d07265c'),
                 ('internal.sm_chat_guard(uuid,uuid)'::regprocedure, 'a20cd11eeb5cdc1e0b0d31442399ad28')
        ) AS expected(oid, body_hash)
        LEFT JOIN pg_proc p ON p.oid = expected.oid
        WHERE p.oid IS NULL OR p.proowner <> 'postgres'::regrole OR NOT p.prosecdef
           OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
           OR md5(replace(p.prosrc, chr(13), '')) <> expected.body_hash
    ) THEN
        RAISE EXCEPTION 'Unexpected preflight function definition or security settings';
    END IF;

    IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND left(p.proname, 3) = 'sm_') <> 24 OR EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND left(p.proname, 3) = 'sm_'
          AND (NOT p.prosecdef OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
               OR has_function_privilege('anon', p.oid, 'EXECUTE')
               OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
               OR EXISTS (
                   SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                   WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
               ))
    ) THEN
        RAISE EXCEPTION 'Unexpected application RPC inventory or privileges';
    END IF;

    IF (SELECT count(*) FROM pg_default_acl d
        JOIN pg_namespace n ON n.oid = d.defaclnamespace
        CROSS JOIN LATERAL aclexplode(d.defaclacl) a
        WHERE d.defaclrole = 'postgres'::regrole AND n.nspname = 'public'
          AND d.defaclobjtype IN ('r', 'S', 'f')
          AND a.grantee IN ('anon'::regrole, 'authenticated'::regrole)) <> 0
       OR EXISTS (
           SELECT 1 FROM pg_default_acl d JOIN pg_namespace n ON n.oid = d.defaclnamespace
           CROSS JOIN LATERAL aclexplode(d.defaclacl) a
           WHERE d.defaclrole = 'postgres'::regrole AND n.nspname = 'public'
             AND d.defaclobjtype IN ('r', 'S', 'f')
             AND a.grantee IN ('anon'::regrole, 'authenticated'::regrole)
             AND (a.is_grantable OR a.grantor <> 'postgres'::regrole)
       ) THEN
        RAISE EXCEPTION 'Unexpected preflight default client grants';
    END IF;
END;
$preflight$;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    GRANT EXECUTE ON FUNCTIONS TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.sm_discover(p_profile uuid, p_limit integer DEFAULT 20)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
IF NOT EXISTS(SELECT 1 FROM matrimony.matrimonial_profiles WHERE id=p_profile AND status='active') THEN RAISE EXCEPTION 'Active profile required'; END IF;
RETURN QUERY SELECT jsonb_build_object('id',p.id,'display_name',p.display_name,'age',date_part('year',age(p.date_of_birth)),'city_id',p.current_city_id) FROM matrimony.matrimonial_profiles p JOIN matrimony.profile_privacy_settings v ON v.profile_id=p.id JOIN identity.accounts a ON a.id=p.subject_account_id JOIN matrimony.matrimonial_profiles me ON me.id=p_profile LEFT JOIN matrimony.partner_preferences pref ON pref.profile_id=me.id WHERE p.id<>p_profile AND p.status='active' AND a.status='active' AND v.discoverable AND p.community_id=me.community_id AND (pref.age_mode IS DISTINCT FROM 'strict' OR date_part('year',age(p.date_of_birth)) BETWEEN pref.minimum_age AND pref.maximum_age) AND NOT EXISTS(SELECT 1 FROM matching.blocks b WHERE (b.profile_id=p_profile AND b.target_profile_id=p.id) OR (b.profile_id=p.id AND b.target_profile_id=p_profile)) ORDER BY p.published_at DESC NULLS LAST,p.id LIMIT greatest(1,least(coalesce(p_limit,20),50)); END;
$function$;

CREATE OR REPLACE FUNCTION internal.sm_chat_guard(p_profile uuid, p_chat uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE other_id uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
SELECT CASE WHEN c.profile_a_id=p_profile THEN c.profile_b_id ELSE c.profile_a_id END INTO other_id FROM messaging.conversations m JOIN matching.connections c ON c.id=m.connection_id WHERE m.id=p_chat AND p_profile IN(c.profile_a_id,c.profile_b_id);
IF NOT FOUND THEN RAISE EXCEPTION 'Access denied'; END IF;
PERFORM internal.sm_pair_guard(p_profile,other_id);
IF NOT EXISTS(SELECT 1 FROM messaging.conversations m JOIN matching.connections c ON c.id=m.connection_id WHERE m.id=p_chat AND m.status='active' AND c.status='active') THEN RAISE EXCEPTION 'Chat unavailable'; END IF; END;
$function$;

DO $postflight$
BEGIN
    IF EXISTS (
        SELECT 1 FROM (VALUES
                 ('public.sm_discover(uuid,integer)'::regprocedure, '5ebcca86e7e507be03ca332911472a41'),
                 ('internal.sm_chat_guard(uuid,uuid)'::regprocedure, '7fc1dbec50a03495d8f74ce83b041b53')
        ) AS expected(oid, body_hash)
        LEFT JOIN pg_proc p ON p.oid = expected.oid
        WHERE p.oid IS NULL OR p.proowner <> 'postgres'::regrole OR NOT p.prosecdef
           OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
           OR md5(replace(p.prosrc, chr(13), '')) <> expected.body_hash
    ) THEN
        RAISE EXCEPTION 'Unexpected postflight function definition or security settings';
    END IF;

    IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND left(p.proname, 3) = 'sm_') <> 24 OR EXISTS (
        SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND left(p.proname, 3) = 'sm_'
          AND (NOT p.prosecdef OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
               OR has_function_privilege('anon', p.oid, 'EXECUTE')
               OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
               OR EXISTS (
                   SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                   WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
               ))
    ) THEN
        RAISE EXCEPTION 'Unexpected application RPC inventory or privileges';
    END IF;

    IF (SELECT count(*) FROM pg_default_acl d
        JOIN pg_namespace n ON n.oid = d.defaclnamespace
        CROSS JOIN LATERAL aclexplode(d.defaclacl) a
        WHERE d.defaclrole = 'postgres'::regrole AND n.nspname = 'public'
          AND d.defaclobjtype IN ('r', 'S', 'f')
          AND a.grantee IN ('anon'::regrole, 'authenticated'::regrole)) <> 24
       OR EXISTS (
           SELECT 1 FROM pg_default_acl d JOIN pg_namespace n ON n.oid = d.defaclnamespace
           CROSS JOIN LATERAL aclexplode(d.defaclacl) a
           WHERE d.defaclrole = 'postgres'::regrole AND n.nspname = 'public'
             AND d.defaclobjtype IN ('r', 'S', 'f')
             AND a.grantee IN ('anon'::regrole, 'authenticated'::regrole)
             AND (a.is_grantable OR a.grantor <> 'postgres'::regrole)
       ) THEN
        RAISE EXCEPTION 'Unexpected postflight default client grants';
    END IF;
END;
$postflight$;

COMMIT;
