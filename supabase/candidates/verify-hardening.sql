-- Read-only. Compare this single result before and after the approved change.
WITH rpc AS (
    SELECT p.*
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND left(p.proname, 3) = 'sm_'
), default_client_grants AS (
    SELECT count(*) AS entries
    FROM pg_default_acl d
    JOIN pg_namespace n ON n.oid = d.defaclnamespace
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    WHERE n.nspname = 'public' AND d.defaclrole = 'postgres'::regrole
      AND d.defaclobjtype IN ('r', 'S', 'f')
      AND a.grantee IN ('anon'::regrole, 'authenticated'::regrole)
)
SELECT (SELECT count(*) FROM rpc) AS rpc_count,
       (SELECT count(*) FROM rpc p
        WHERE has_function_privilege('anon', p.oid, 'EXECUTE')
           OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
           OR NOT p.prosecdef OR NOT coalesce('search_path=""' = ANY(p.proconfig), false)
           OR EXISTS (
               SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
               WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
           )) AS rpc_violations,
       (SELECT entries FROM default_client_grants) AS direct_default_client_grants,
       (SELECT md5(replace(prosrc, chr(13), '')) FROM pg_proc
        WHERE oid = to_regprocedure('public.sm_discover(uuid,integer)')) AS discovery_body,
       (SELECT md5(replace(prosrc, chr(13), '')) FROM pg_proc
        WHERE oid = to_regprocedure('internal.sm_chat_guard(uuid,uuid)')) AS chat_guard_body,
       (SELECT count(*) FROM (
           SELECT policy_type, dense_rank() OVER (PARTITION BY policy_type ORDER BY effective_at DESC) AS recent
           FROM compliance.policy_versions
           WHERE policy_type IN ('terms', 'privacy') AND effective_at <= now()
       ) versions WHERE recent = 1 AND policy_type = 'terms') AS current_terms_versions,
       (SELECT count(*) FROM (
           SELECT policy_type, dense_rank() OVER (PARTITION BY policy_type ORDER BY effective_at DESC) AS recent
           FROM compliance.policy_versions
           WHERE policy_type IN ('terms', 'privacy') AND effective_at <= now()
       ) versions WHERE recent = 1 AND policy_type = 'privacy') AS current_privacy_versions;
