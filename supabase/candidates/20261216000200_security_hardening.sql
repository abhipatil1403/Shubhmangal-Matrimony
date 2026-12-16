-- REVIEW CANDIDATE. Separate founder approval is required for hosted execution.
BEGIN;
SET LOCAL search_path = pg_catalog;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

DO $preflight$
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
          AND a.grantee IN ('anon'::regrole, 'authenticated'::regrole)) <> 24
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
    REVOKE SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    REVOKE USAGE, SELECT, UPDATE ON SEQUENCES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    REVOKE EXECUTE ON FUNCTIONS FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.sm_discover(p_profile uuid, p_limit integer DEFAULT 20)
RETURNS SETOF jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
    IF NOT internal.sm_owns_profile(p_profile) THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM matrimony.matrimonial_profiles viewer
        WHERE viewer.id = p_profile
          AND viewer.status = 'active'
          AND viewer.published_at <= now()
          AND viewer.date_of_birth <= (current_date - interval '18 years')::date
    ) THEN
        RAISE EXCEPTION 'Active adult profile required' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    WITH required_policy(kind) AS (
        VALUES ('privacy'), ('terms')
    ),
    current_policy AS (
        SELECT required.kind, latest.id
        FROM required_policy required
        LEFT JOIN LATERAL (
            SELECT version.id, count(*) OVER (PARTITION BY version.effective_at) AS version_count
            FROM compliance.policy_versions version
            WHERE version.policy_type = required.kind
              AND version.effective_at <= now()
            ORDER BY version.effective_at DESC
            LIMIT 1
        ) latest ON latest.version_count = 1
    )
    SELECT jsonb_build_object(
        'id', candidate.id,
        'display_name', candidate.display_name,
        'age', ages.candidate_years,
        'city_id', candidate.current_city_id
    )
    FROM matrimony.matrimonial_profiles viewer
    JOIN identity.accounts viewer_account ON viewer_account.id = viewer.subject_account_id
    JOIN matrimony.matrimonial_profiles candidate
      ON candidate.community_id = viewer.community_id
     AND candidate.subject_account_id <> viewer.subject_account_id
    JOIN identity.accounts candidate_account ON candidate_account.id = candidate.subject_account_id
    JOIN matrimony.profile_privacy_settings privacy ON privacy.profile_id = candidate.id
    JOIN matrimony.partner_preferences viewer_preferences ON viewer_preferences.profile_id = viewer.id
    JOIN matrimony.partner_preferences candidate_preferences ON candidate_preferences.profile_id = candidate.id
    CROSS JOIN LATERAL (
        SELECT date_part('year', age(candidate.date_of_birth)) AS candidate_years,
               date_part('year', age(viewer.date_of_birth)) AS viewer_years
    ) ages
    WHERE viewer.id = p_profile
      AND viewer.subject_account_id = auth.uid()
      AND viewer_account.status = 'active'
      AND viewer.status = 'active'
      AND viewer.published_at <= now()
      AND viewer.date_of_birth <= (current_date - interval '18 years')::date
      AND candidate_account.status = 'active'
      AND candidate.status = 'active'
      AND candidate.published_at <= now()
      AND candidate.date_of_birth <= (current_date - interval '18 years')::date
      AND privacy.discoverable
      AND (viewer_preferences.age_mode <> 'strict'
           OR ages.candidate_years BETWEEN viewer_preferences.minimum_age AND viewer_preferences.maximum_age)
      AND (candidate_preferences.age_mode <> 'strict'
           OR ages.viewer_years BETWEEN candidate_preferences.minimum_age AND candidate_preferences.maximum_age)
      -- Missing or tied current policy versions fail closed for both profiles.
      AND NOT EXISTS (
          SELECT 1
          FROM current_policy policy
          CROSS JOIN LATERAL (
              VALUES (viewer.id, viewer.subject_account_id),
                     (candidate.id, candidate.subject_account_id)
          ) AS member(profile_id, account_id)
          WHERE NOT EXISTS (
              SELECT 1
              FROM compliance.consent_records consent
              WHERE consent.profile_id = member.profile_id
                AND consent.account_id = member.account_id
                AND consent.policy_version_id = policy.id
                AND consent.purpose_code = policy.kind
                AND consent.withdrawn_at IS NULL
          )
      )
      AND NOT EXISTS (
          SELECT 1
          FROM matching.blocks block
          WHERE (block.profile_id = viewer.id AND block.target_profile_id = candidate.id)
             OR (block.profile_id = candidate.id AND block.target_profile_id = viewer.id)
      )
    ORDER BY candidate.published_at DESC, candidate.id
    LIMIT greatest(1, least(coalesce(p_limit, 20), 50));
END;
$function$;

CREATE OR REPLACE FUNCTION internal.sm_chat_guard(p_profile uuid, p_chat uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    other_id uuid;
BEGIN
    IF NOT internal.sm_owns_profile(p_profile) THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;

    SELECT CASE WHEN connection.profile_a_id = p_profile THEN connection.profile_b_id
                ELSE connection.profile_a_id END
    INTO other_id
    FROM messaging.conversations conversation
    JOIN matching.connections connection ON connection.id = conversation.connection_id
    WHERE conversation.id = p_chat
      AND p_profile IN (connection.profile_a_id, connection.profile_b_id);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Access denied' USING ERRCODE = '42501';
    END IF;

    PERFORM internal.sm_pair_guard(p_profile, other_id);
    IF NOT EXISTS (
        SELECT 1
        FROM messaging.conversations conversation
        JOIN matching.connections connection ON connection.id = conversation.connection_id
        WHERE conversation.id = p_chat
          AND conversation.status = 'active'
          AND connection.status = 'active'
    ) THEN
        RAISE EXCEPTION 'Chat unavailable' USING ERRCODE = '42501';
    END IF;
END;
$function$;

DO $postflight$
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
          AND a.grantee IN ('anon'::regrole, 'authenticated'::regrole)) <> 0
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
