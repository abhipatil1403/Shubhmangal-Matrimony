-- Private metadata output. Use psql -XqAt -v ON_ERROR_STOP=1.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL search_path = pg_catalog;
SET LOCAL statement_timeout = '30s';
SET LOCAL lock_timeout = '3s';

SELECT (
    SELECT count(*) = 4 AND coalesce(bool_and(has_schema_privilege(n.oid, 'USAGE')
        AND has_column_privilege(c.oid, a.attnum, 'SELECT')), false)
    FROM pg_namespace n JOIN pg_class c ON c.relnamespace = n.oid
    JOIN pg_attribute a ON a.attrelid = c.oid AND NOT a.attisdropped
    WHERE n.nspname = 'storage' AND c.relname = 'buckets'
      AND a.attname IN ('id', 'public', 'file_size_limit', 'allowed_mime_types')
) AS has_buckets, (
    SELECT EXISTS (
        SELECT 1 FROM pg_namespace n JOIN pg_class c ON c.relnamespace = n.oid
        JOIN pg_attribute a ON a.attrelid = c.oid AND NOT a.attisdropped
        WHERE n.nspname = 'supabase_migrations' AND c.relname = 'schema_migrations'
          AND a.attname = 'version' AND has_schema_privilege(n.oid, 'USAGE')
          AND has_column_privilege(c.oid, a.attnum, 'SELECT')
    )
) AS has_history
\gset

WITH application_schemas(name) AS (
    SELECT unnest(ARRAY[
        'identity', 'catalog', 'matrimony', 'security', 'compliance', 'matching',
        'messaging', 'media', 'billing', 'operations', 'notification', 'internal'
    ])
), namespaces AS (
    SELECT n.* FROM pg_namespace n
    WHERE n.nspname IN (SELECT name FROM application_schemas)
       OR n.nspname IN ('public', 'auth', 'storage', 'supabase_migrations')
), relations AS (
    SELECT c.*, n.nspname AS schema_name
    FROM pg_class c JOIN namespaces n ON n.oid = c.relnamespace
    WHERE c.relkind IN ('r', 'p', 'v', 'm', 'S', 'f')
), functions AS (
    SELECT p.*, n.nspname AS schema_name,
           pg_get_function_identity_arguments(p.oid) AS arguments
    FROM pg_proc p JOIN namespaces n ON n.oid = p.pronamespace
    WHERE p.prokind IN ('f', 'p')
      AND (n.nspname IN (SELECT name FROM application_schemas)
           OR (n.nspname = 'public' AND left(p.proname, 3) = 'sm_'))
), scoped_policies AS (
    SELECT r.schema_name, r.relname, p.polname, p.polcmd, p.polpermissive,
           ARRAY(SELECT CASE WHEN role_oid = 0 THEN 'PUBLIC' ELSE pg_get_userbyid(role_oid)::text END
                 FROM unnest(p.polroles) AS role_oid ORDER BY 1) AS roles,
           pg_get_expr(p.polqual, p.polrelid) AS using_expr,
           pg_get_expr(p.polwithcheck, p.polrelid) AS check_expr
    FROM pg_policy p JOIN relations r ON r.oid = p.polrelid
), object_acls AS (
    SELECT 'schema' AS kind, n.nspname AS schema_name, n.nspname AS object_name,
           coalesce(n.nspacl, acldefault('n', n.nspowner)) AS acl
    FROM namespaces n
    UNION ALL
    SELECT CASE WHEN r.relkind = 'S' THEN 'sequence' ELSE 'relation' END,
           r.schema_name, r.relname, coalesce(r.relacl,
               acldefault(CASE WHEN r.relkind = 'S' THEN 's'::"char" ELSE 'r'::"char" END, r.relowner))
    FROM relations r
    UNION ALL
    SELECT 'function', f.schema_name, f.proname || '(' || f.arguments || ')',
           coalesce(f.proacl, acldefault('f', f.proowner)) FROM functions f
    UNION ALL
    SELECT 'column', r.schema_name, r.relname || '.' || a.attname, a.attacl
    FROM relations r JOIN pg_attribute a ON a.attrelid = r.oid
    WHERE a.attnum > 0 AND NOT a.attisdropped AND a.attacl IS NOT NULL
    UNION ALL
    SELECT 'default', coalesce(n.nspname, '<global>'),
           pg_get_userbyid(d.defaclrole) || ':' || d.defaclobjtype::text, d.defaclacl
    FROM pg_default_acl d LEFT JOIN namespaces n ON n.oid = d.defaclnamespace
    WHERE d.defaclnamespace = 0 OR n.oid IS NOT NULL
), acl_entries AS (
    SELECT o.kind, o.schema_name, o.object_name, pg_get_userbyid(a.grantor) AS grantor,
           CASE WHEN a.grantee = 0 THEN 'PUBLIC' ELSE pg_get_userbyid(a.grantee)::text END AS grantee,
           a.privilege_type, a.is_grantable
    FROM object_acls o CROSS JOIN LATERAL aclexplode(o.acl) a
), api_roles AS (
    SELECT oid, rolname, rolbypassrls FROM pg_roles
    WHERE rolname IN ('anon', 'authenticated', 'service_role', 'authenticator')
), inventory AS (
    SELECT 'summary' AS kind, 'application' AS object_name, jsonb_build_object(
        'server_version', current_setting('server_version'),
        'application_tables', (SELECT count(*) FROM relations
            WHERE relkind IN ('r', 'p') AND schema_name IN (SELECT name FROM application_schemas)),
        'rls_application_tables', (SELECT count(*) FROM relations WHERE relrowsecurity
            AND relkind IN ('r', 'p') AND schema_name IN (SELECT name FROM application_schemas)),
        'application_table_policies', (SELECT count(*) FROM scoped_policies
            WHERE schema_name IN (SELECT name FROM application_schemas)),
        'storage_object_policies', (SELECT count(*) FROM scoped_policies
            WHERE schema_name = 'storage' AND relname = 'objects'),
        'public_sm_rpcs', (SELECT count(*) FROM functions WHERE schema_name = 'public')
    ) AS definition
    UNION ALL
    SELECT 'schema', n.nspname, jsonb_build_object('owner', pg_get_userbyid(n.nspowner))
    FROM namespaces n
    UNION ALL
    SELECT 'relation', r.schema_name || '.' || r.relname, jsonb_build_object(
        'kind', r.relkind, 'owner', pg_get_userbyid(r.relowner), 'rls', r.relrowsecurity,
        'force_rls', r.relforcerowsecurity, 'options', r.reloptions,
        'view', CASE WHEN r.relkind IN ('v', 'm') THEN pg_get_viewdef(r.oid) END)
    FROM relations r
    UNION ALL
    SELECT 'column', r.schema_name || '.' || r.relname || '.' || a.attname, jsonb_build_object(
        'ordinal', a.attnum, 'type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull,
        'default', pg_get_expr(d.adbin, d.adrelid), 'identity', a.attidentity,
        'generated', a.attgenerated)
    FROM relations r JOIN pg_attribute a ON a.attrelid = r.oid
    LEFT JOIN pg_attrdef d ON d.adrelid = r.oid AND d.adnum = a.attnum
    WHERE a.attnum > 0 AND NOT a.attisdropped
    UNION ALL
    SELECT 'constraint', r.schema_name || '.' || r.relname || '.' || c.conname,
           jsonb_build_object('sql', pg_get_constraintdef(c.oid), 'validated', c.convalidated)
    FROM relations r JOIN pg_constraint c ON c.conrelid = r.oid
    UNION ALL
    SELECT 'index', r.schema_name || '.' || i.relname,
           jsonb_build_object('sql', pg_get_indexdef(i.oid), 'valid', x.indisvalid)
    FROM relations r JOIN pg_index x ON x.indrelid = r.oid JOIN pg_class i ON i.oid = x.indexrelid
    UNION ALL
    SELECT 'sequence', r.schema_name || '.' || r.relname,
           to_jsonb(s) - 'seqrelid'
    FROM relations r JOIN pg_sequence s ON s.seqrelid = r.oid
    UNION ALL
    SELECT 'policy', p.schema_name || '.' || p.relname || '.' || p.polname,
           to_jsonb(p) - ARRAY['schema_name', 'relname', 'polname']
    FROM scoped_policies p
    UNION ALL
    SELECT 'function', f.schema_name || '.' || f.proname || '(' || f.arguments || ')',
           jsonb_build_object('owner', pg_get_userbyid(f.proowner), 'security_definer', f.prosecdef,
               'config', f.proconfig, 'sql', pg_get_functiondef(f.oid))
    FROM functions f
    UNION ALL
    SELECT 'trigger', r.schema_name || '.' || r.relname || '.' || t.tgname,
           jsonb_build_object('enabled', t.tgenabled, 'sql', pg_get_triggerdef(t.oid))
    FROM relations r JOIN pg_trigger t ON t.tgrelid = r.oid WHERE NOT t.tgisinternal
    UNION ALL
    SELECT 'grant', concat_ws(':', a.kind, a.schema_name, a.object_name, a.grantee,
                             a.privilege_type, a.grantor), jsonb_build_object('grantable', a.is_grantable)
    FROM acl_entries a
    UNION ALL
    SELECT 'api_role', a.rolname, jsonb_build_object('bypasses_rls', a.rolbypassrls) FROM api_roles a
    UNION ALL
    SELECT 'role_membership', concat_ws(':', a.rolname, pg_get_userbyid(m.roleid),
                                        pg_get_userbyid(m.grantor)),
           to_jsonb(m) - ARRAY['oid', 'member', 'roleid', 'grantor']
    FROM api_roles a JOIN pg_auth_members m ON m.member = a.oid
    UNION ALL
    SELECT 'effective_execute', concat_ws(':', f.schema_name, f.proname, f.arguments, a.rolname),
           jsonb_build_object('execute', has_function_privilege(a.oid, f.oid, 'EXECUTE'),
                              'schema_usage', has_schema_privilege(a.oid, f.pronamespace, 'USAGE'))
    FROM functions f CROSS JOIN api_roles a
)
SELECT jsonb_build_object('kind', kind, 'object', object_name, 'definition', definition)
FROM inventory ORDER BY kind, object_name, definition;

\if :has_buckets
SELECT jsonb_build_object('kind', 'bucket', 'object', b.id, 'definition',
    jsonb_build_object('public', b.public, 'file_size_limit', b.file_size_limit,
                       'allowed_mime_types', b.allowed_mime_types))
FROM storage.buckets b WHERE b.id IN ('profile-media', 'verification-private') ORDER BY b.id;
\else
SELECT '{"kind":"unavailable","object":"storage.buckets","reason":"absent or required metadata grants missing"}'::jsonb;
\endif

\if :has_history
-- A narrowly scoped SELECT grant may be required. Deliberately omit stored SQL bodies.
SELECT jsonb_build_object('kind', 'migration', 'object', version)
FROM supabase_migrations.schema_migrations ORDER BY version;
\else
SELECT '{"kind":"unavailable","object":"supabase_migrations.schema_migrations","reason":"absent or SELECT on version not granted"}'::jsonb;
\endif

ROLLBACK;
