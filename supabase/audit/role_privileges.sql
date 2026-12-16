-- Catalog inspection only. No write probes or application data reads.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL search_path = pg_catalog;
SET LOCAL statement_timeout = '30s';
SET LOCAL lock_timeout = '3s';

DO $audit$
BEGIN
    IF session_user <> 'shubhmangal_audit' OR current_user <> session_user THEN
        RAISE EXCEPTION 'Expected the dedicated shubhmangal_audit login';
    END IF;
END;
$audit$;

WITH reachable_roles AS (
    SELECT oid, rolname, rolsuper, rolcreaterole, rolcreatedb, rolreplication, rolbypassrls
    FROM pg_roles WHERE pg_has_role(oid, 'MEMBER')
), user_namespaces AS (
    SELECT n.* FROM pg_namespace n
    WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
      AND n.nspname NOT LIKE 'pg\_%' ESCAPE '\'
), relations AS (
    SELECT c.*, n.nspname AS schema_name, has_schema_privilege(n.oid, 'USAGE') AS schema_usage
    FROM pg_class c JOIN user_namespaces n ON n.oid = c.relnamespace
    WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S')
), routines AS (
    SELECT p.*, n.nspname AS schema_name, has_schema_privilege(n.oid, 'USAGE') AS schema_usage,
           p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' AS identity
    FROM pg_proc p JOIN user_namespaces n ON n.oid = p.pronamespace
    WHERE p.prokind IN ('f', 'p')
), acl_sources AS (
    SELECT 'database' AS kind, current_database() AS object,
           coalesce(d.datacl, acldefault('d', d.datdba)) AS acl
    FROM pg_database d WHERE d.datname = current_database()
    UNION ALL
    SELECT 'schema', n.nspname, coalesce(n.nspacl, acldefault('n', n.nspowner)) FROM user_namespaces n
    UNION ALL
    SELECT 'relation', r.schema_name || '.' || r.relname, coalesce(r.relacl,
        acldefault(CASE WHEN r.relkind = 'S' THEN 's'::"char" ELSE 'r'::"char" END, r.relowner))
    FROM relations r
    UNION ALL
    SELECT 'column', r.schema_name || '.' || r.relname || '.' || a.attname, a.attacl
    FROM relations r JOIN pg_attribute a ON a.attrelid = r.oid
    WHERE a.attnum > 0 AND NOT a.attisdropped AND a.attacl IS NOT NULL
    UNION ALL
    SELECT 'routine', f.schema_name || '.' || f.identity,
           coalesce(f.proacl, acldefault('f', f.proowner)) FROM routines f
    UNION ALL
    SELECT 'default', coalesce(n.nspname, '<global>') || ':' ||
           pg_get_userbyid(d.defaclrole) || ':' || d.defaclobjtype::text, d.defaclacl
    FROM pg_default_acl d LEFT JOIN user_namespaces n ON n.oid = d.defaclnamespace
    WHERE d.defaclnamespace = 0 OR n.oid IS NOT NULL
), findings AS (
    SELECT 'session' AS finding, current_user::text AS object, jsonb_build_object(
        'read_only', current_setting('transaction_read_only'),
        'default_read_only', current_setting('default_transaction_read_only'),
        'database_create', has_database_privilege(current_database(), 'CREATE'),
        'temporary', has_database_privilege(current_database(), 'TEMP'),
        'database_owner_membership', (SELECT datdba IN (SELECT oid FROM reachable_roles)
            FROM pg_database WHERE datname = current_database())
    ) AS detail
    UNION ALL
    SELECT 'role', r.rolname, to_jsonb(r) - ARRAY['oid', 'rolname'] FROM reachable_roles r
    UNION ALL
    SELECT 'predefined_role_review_required', r.rolname, '{}'::jsonb
    FROM reachable_roles r WHERE left(r.rolname, 3) = 'pg_'
    UNION ALL
    SELECT 'schema_create_or_owner', n.nspname, jsonb_build_object(
        'create', has_schema_privilege(n.oid, 'CREATE'),
        'owner_membership', n.nspowner IN (SELECT oid FROM reachable_roles))
    FROM user_namespaces n
    WHERE has_schema_privilege(n.oid, 'CREATE') OR n.nspowner IN (SELECT oid FROM reachable_roles)
    UNION ALL
    SELECT 'object_owner', r.schema_name || '.' || r.relname, jsonb_build_object('kind', r.relkind)
    FROM relations r WHERE r.relowner IN (SELECT oid FROM reachable_roles)
    UNION ALL
    SELECT 'object_owner', f.schema_name || '.' || f.identity, jsonb_build_object('kind', 'routine')
    FROM routines f WHERE f.proowner IN (SELECT oid FROM reachable_roles)
    UNION ALL
    SELECT 'table_or_column_write', r.schema_name || '.' || r.relname,
           jsonb_build_object('schema_usage', r.schema_usage, 'privilege', v.privilege)
    FROM relations r
    CROSS JOIN (VALUES ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) v(privilege)
    WHERE r.relkind <> 'S' AND (
        has_table_privilege(r.oid, v.privilege) OR CASE WHEN v.privilege IN ('INSERT', 'UPDATE', 'REFERENCES')
            THEN has_any_column_privilege(r.oid, v.privilege) ELSE false END)
    UNION ALL
    SELECT 'record_read_review_required', r.schema_name || '.' || r.relname,
           jsonb_build_object('schema_usage', r.schema_usage, 'rls', r.relrowsecurity)
    FROM relations r
    WHERE r.relkind <> 'S' AND r.schema_name <> 'supabase_migrations'
      AND (r.schema_name, r.relname) <> ('storage', 'buckets')
      AND (has_table_privilege(r.oid, 'SELECT') OR has_any_column_privilege(r.oid, 'SELECT'))
    UNION ALL
    SELECT 'sequence_write', r.schema_name || '.' || r.relname,
           jsonb_build_object('schema_usage', r.schema_usage, 'privilege', v.privilege)
    FROM relations r CROSS JOIN (VALUES ('USAGE'), ('UPDATE')) v(privilege)
    WHERE r.relkind = 'S' AND has_sequence_privilege(r.oid, v.privilege)
    UNION ALL
    SELECT 'routine_review_required', f.schema_name || '.' || f.identity,
           jsonb_build_object('security_definer', f.prosecdef,
                              'volatility', f.provolatile, 'owner', pg_get_userbyid(f.proowner))
    FROM routines f WHERE f.schema_usage AND has_function_privilege(f.oid, 'EXECUTE')
        AND (f.prosecdef OR f.provolatile = 'v' OR f.prokind = 'p')
    UNION ALL
    SELECT 'catalog_mutator_review_required', n.nspname || '.' || f.proname || '(' ||
           pg_get_function_identity_arguments(f.oid) || ')',
           jsonb_build_object('public_execute', EXISTS (
               SELECT 1 FROM aclexplode(coalesce(f.proacl, acldefault('f', f.proowner))) a
               WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
           ))
    FROM pg_proc f JOIN pg_namespace n ON n.oid = f.pronamespace
    WHERE n.nspname = 'pg_catalog' AND f.proname IN ('lo_create', 'lo_creat', 'lo_from_bytea',
        'lo_import', 'lo_put', 'lo_unlink', 'lowrite')
      AND has_function_privilege(f.oid, 'EXECUTE')
    UNION ALL
    SELECT 'parameter_review_required', p.parname,
           jsonb_build_object('alter_system', has_parameter_privilege(p.parname, 'ALTER SYSTEM'),
                              'set', has_parameter_privilege(p.parname, 'SET'))
    FROM pg_parameter_acl p
    WHERE has_parameter_privilege(p.parname, 'ALTER SYSTEM')
       OR (p.parname = 'session_replication_role' AND has_parameter_privilege(p.parname, 'SET'))
    UNION ALL
    SELECT 'public_grant', s.object, jsonb_build_object(
        'kind', s.kind, 'privilege', a.privilege_type, 'grantable', a.is_grantable)
    FROM acl_sources s CROSS JOIN LATERAL aclexplode(s.acl) a WHERE a.grantee = 0
)
SELECT jsonb_build_object('finding', finding, 'object', object, 'detail', detail)
FROM findings ORDER BY finding, object, detail;

ROLLBACK;
