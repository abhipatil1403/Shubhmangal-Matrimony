-- M02 founder export for the Supabase SQL Editor.
-- Run this single SELECT as one statement. Download the result grid as CSV.
-- Each section has an item count and a JSON array. Keep the file private.
-- The credential screen is heuristic. Inspect the CSV locally before sharing.
WITH application_schemas(name) AS (
    VALUES ('identity'), ('catalog'), ('matrimony'), ('security'), ('compliance'),
           ('matching'), ('messaging'), ('media'), ('billing'), ('operations'),
           ('notification'), ('internal')
), namespaces AS (
    SELECT n.*
    FROM pg_catalog.pg_namespace n
    WHERE n.nspname IN (SELECT name FROM application_schemas)
       OR n.nspname IN ('public', 'auth', 'storage')
), relations AS (
    SELECT c.*, n.nspname AS schema_name,
           pg_catalog.format('%I.%I', n.nspname, c.relname) AS object_key
    FROM pg_catalog.pg_class c
    JOIN namespaces n ON n.oid = c.relnamespace
    WHERE c.relkind IN ('r', 'p', 'v', 'm', 'S', 'f')
      AND (
          n.nspname IN (SELECT name FROM application_schemas)
          OR (n.nspname = 'storage' AND c.relname IN ('objects', 'buckets'))
          OR (n.nspname = 'public' AND NOT EXISTS (
              SELECT 1 FROM pg_catalog.pg_depend d
              WHERE d.classid = 'pg_catalog.pg_class'::pg_catalog.regclass
                AND d.objid = c.oid AND d.deptype = 'e'
          ))
      )
), routines AS (
    SELECT p.*, n.nspname AS schema_name,
           pg_catalog.format('%I.%I(%s)', n.nspname, p.proname,
               pg_catalog.pg_get_function_identity_arguments(p.oid)) AS object_key
    FROM pg_catalog.pg_proc p
    JOIN namespaces n ON n.oid = p.pronamespace
    WHERE p.prokind IN ('f', 'p')
      AND (
          n.nspname IN (SELECT name FROM application_schemas)
          OR (n.nspname = 'public' AND (pg_catalog.left(p.proname, 3) = 'sm_' OR NOT EXISTS (
              SELECT 1 FROM pg_catalog.pg_depend d
              WHERE d.classid = 'pg_catalog.pg_proc'::pg_catalog.regclass
                AND d.objid = p.oid AND d.deptype = 'e'
          )))
      )
), api_roles AS (
    SELECT oid, rolname, rolinherit, rolbypassrls
    FROM pg_catalog.pg_roles
    WHERE rolname IN ('anon', 'authenticated', 'service_role', 'authenticator')
), observed_owners AS (
    SELECT nspowner AS oid FROM namespaces
    UNION SELECT relowner FROM relations
    UNION SELECT proowner FROM routines
), acl_sources AS (
    SELECT 'schema' AS kind, n.nspname::text AS object_key,
           n.nspacl IS NOT NULL AS explicit,
           coalesce(n.nspacl, pg_catalog.acldefault('n', n.nspowner)) AS acl
    FROM namespaces n
    UNION ALL
    SELECT CASE WHEN r.relkind = 'S' THEN 'sequence' ELSE 'relation' END,
           r.object_key, r.relacl IS NOT NULL, coalesce(r.relacl, pg_catalog.acldefault(
               CASE WHEN r.relkind = 'S' THEN 's'::"char" ELSE 'r'::"char" END, r.relowner))
    FROM relations r
    UNION ALL
    SELECT 'column', r.object_key || '.' || pg_catalog.quote_ident(a.attname), true, a.attacl
    FROM relations r
    JOIN pg_catalog.pg_attribute a ON a.attrelid = r.oid
    WHERE a.attnum > 0 AND NOT a.attisdropped AND a.attacl IS NOT NULL
    UNION ALL
    SELECT 'routine', r.object_key, r.proacl IS NOT NULL,
           coalesce(r.proacl, pg_catalog.acldefault('f', r.proowner))
    FROM routines r
    UNION ALL
    SELECT 'default', coalesce(n.nspname, '<global>') || ':' ||
           pg_catalog.pg_get_userbyid(d.defaclrole) || ':' || d.defaclobjtype::text,
           true, d.defaclacl
    FROM pg_catalog.pg_default_acl d
    LEFT JOIN namespaces n ON n.oid = d.defaclnamespace
    WHERE n.oid IS NOT NULL OR
          (d.defaclnamespace = 0 AND d.defaclrole IN (SELECT oid FROM observed_owners))
), acl_entries AS (
    SELECT s.kind, s.object_key, s.explicit, a.privilege_type, a.is_grantable,
           pg_catalog.pg_get_userbyid(a.grantor)::text AS grantor,
           CASE WHEN a.grantee = 0 THEN 'PUBLIC'
                ELSE pg_catalog.pg_get_userbyid(a.grantee)::text END AS grantee
    FROM acl_sources s
    CROSS JOIN LATERAL pg_catalog.aclexplode(s.acl) a
), optional_sources AS (
    SELECT
        (SELECT count(*) = 5 AND coalesce(bool_and(
            pg_catalog.has_schema_privilege(n.oid, 'USAGE')
            AND pg_catalog.has_column_privilege(c.oid, a.attnum, 'SELECT')), false)
         FROM pg_catalog.pg_namespace n
         JOIN pg_catalog.pg_class c ON c.relnamespace = n.oid
         JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid AND NOT a.attisdropped
         WHERE n.nspname = 'storage' AND c.relname = 'buckets' AND c.relkind IN ('r', 'p')
           AND a.attname IN ('id', 'name', 'public', 'file_size_limit', 'allowed_mime_types')
        ) AS buckets_readable,
        EXISTS (
            SELECT 1
            FROM pg_catalog.pg_namespace n
            JOIN pg_catalog.pg_class c ON c.relnamespace = n.oid
            JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid AND NOT a.attisdropped
            WHERE n.nspname = 'supabase_migrations' AND c.relname = 'schema_migrations'
              AND c.relkind IN ('r', 'p') AND a.attname = 'version'
              AND pg_catalog.has_schema_privilege(n.oid, 'USAGE')
              AND pg_catalog.has_column_privilege(c.oid, a.attnum, 'SELECT')
        ) AS history_readable
), optional_metadata AS MATERIALIZED (
    -- Literal SELECTs resolve only when their optional catalog tables are available.
    -- The ledger query deliberately omits statements and migration bodies.
    SELECT CASE WHEN buckets_readable THEN pg_catalog.query_to_xml(
        $bucket$
            SELECT id, name, public, file_size_limit,
                   pg_catalog.to_jsonb(allowed_mime_types)::text AS allowed_mime_types
            FROM storage.buckets
            WHERE id IN ('profile-media', 'verification-private')
            ORDER BY id
        $bucket$, false, false, '') END AS bucket_xml,
        CASE WHEN history_readable THEN pg_catalog.query_to_xml(
        $ledger$
            SELECT version::text AS version
            FROM supabase_migrations.schema_migrations
            ORDER BY version
        $ledger$, false, false, '') END AS history_xml
    FROM optional_sources
), records AS (
    SELECT 'manifest'::text AS section, 'scope'::text AS object_key, jsonb_build_object(
        'format_version', 1,
        'postgres_major', pg_catalog.current_setting('server_version_num')::integer / 10000,
        'expected_application_schemas', (SELECT array_agg(name ORDER BY name) FROM application_schemas),
        'missing_application_schemas', coalesce((SELECT jsonb_agg(s.name ORDER BY s.name)
            FROM application_schemas s WHERE NOT EXISTS (SELECT 1 FROM namespaces n WHERE n.nspname = s.name)
        ), '[]'::jsonb),
        'bucket_metadata', CASE WHEN buckets_readable THEN 'available' ELSE 'unavailable' END,
        'migration_history', CASE WHEN history_readable THEN 'available' ELSE 'unavailable' END
    ) AS payload
    FROM optional_sources
    UNION ALL
    SELECT 'schemas', n.nspname, jsonb_build_object('owner', pg_catalog.pg_get_userbyid(n.nspowner))
    FROM namespaces n
    UNION ALL
    SELECT 'relations', r.object_key, jsonb_build_object(
        'schema', r.schema_name, 'name', r.relname, 'kind', r.relkind,
        'owner', pg_catalog.pg_get_userbyid(r.relowner), 'row_security', r.relrowsecurity,
        'force_row_security', r.relforcerowsecurity, 'options', r.reloptions,
        'partition_key', CASE WHEN r.relkind = 'p' THEN pg_catalog.pg_get_partkeydef(r.oid) END,
        'partition_bound', pg_catalog.pg_get_expr(r.relpartbound, r.oid),
        'parents', ARRAY(SELECT pg_catalog.format('%I.%I', pn.nspname, parent.relname)
            FROM pg_catalog.pg_inherits h JOIN pg_catalog.pg_class parent ON parent.oid = h.inhparent
            JOIN pg_catalog.pg_namespace pn ON pn.oid = parent.relnamespace
            WHERE h.inhrelid = r.oid ORDER BY h.inhseqno),
        'view_definition', CASE WHEN r.relkind IN ('v', 'm') THEN pg_catalog.pg_get_viewdef(r.oid) END)
    FROM relations r
    UNION ALL
    SELECT 'columns', r.object_key || '.' || pg_catalog.quote_ident(a.attname), jsonb_build_object(
        'ordinal', a.attnum, 'type', pg_catalog.format_type(a.atttypid, a.atttypmod),
        'type_schema', tn.nspname, 'type_name', t.typname, 'not_null', a.attnotnull,
        'default', pg_catalog.pg_get_expr(d.adbin, d.adrelid), 'identity', a.attidentity,
        'generated', a.attgenerated, 'collation', CASE WHEN col.oid IS NOT NULL
            THEN pg_catalog.format('%I.%I', cn.nspname, col.collname) END)
    FROM relations r
    JOIN pg_catalog.pg_attribute a ON a.attrelid = r.oid
    JOIN pg_catalog.pg_type t ON t.oid = a.atttypid
    JOIN pg_catalog.pg_namespace tn ON tn.oid = t.typnamespace
    LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid = r.oid AND d.adnum = a.attnum
    LEFT JOIN pg_catalog.pg_collation col ON col.oid = a.attcollation
    LEFT JOIN pg_catalog.pg_namespace cn ON cn.oid = col.collnamespace
    WHERE r.relkind <> 'S' AND a.attnum > 0 AND NOT a.attisdropped
    UNION ALL
    SELECT 'types', pg_catalog.format('%I.%I', n.nspname, t.typname), jsonb_build_object(
        'kind', t.typtype, 'owner', pg_catalog.pg_get_userbyid(t.typowner),
        'enum_labels', ARRAY(SELECT e.enumlabel FROM pg_catalog.pg_enum e
            WHERE e.enumtypid = t.oid ORDER BY e.enumsortorder),
        'base_type', CASE WHEN t.typbasetype <> 0 THEN pg_catalog.format_type(t.typbasetype, t.typtypmod) END,
        'default', t.typdefault, 'not_null', t.typnotnull,
        'domain_constraints', ARRAY(SELECT pg_catalog.pg_get_constraintdef(c.oid)
            FROM pg_catalog.pg_constraint c WHERE c.contypid = t.oid ORDER BY c.conname),
        'composite_fields', (SELECT jsonb_agg(jsonb_build_object('name', a.attname,
             'type', pg_catalog.format_type(a.atttypid, a.atttypmod)) ORDER BY a.attnum)
             FROM pg_catalog.pg_attribute a
             WHERE a.attrelid = t.typrelid AND a.attnum > 0 AND NOT a.attisdropped))
    FROM pg_catalog.pg_type t
    JOIN namespaces n ON n.oid = t.typnamespace
    LEFT JOIN pg_catalog.pg_class c ON c.oid = t.typrelid
    WHERE (t.typtype IN ('e', 'd') OR (t.typtype = 'c' AND c.relkind = 'c'))
      AND n.nspname NOT IN ('auth', 'storage')
      AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_depend d
          WHERE d.classid = 'pg_catalog.pg_type'::pg_catalog.regclass
            AND d.objid = t.oid AND d.deptype = 'e')
    UNION ALL
    SELECT 'constraints', r.object_key || '.' || pg_catalog.quote_ident(c.conname),
           jsonb_build_object('type', c.contype, 'definition', pg_catalog.pg_get_constraintdef(c.oid),
                              'validated', c.convalidated)
    FROM relations r JOIN pg_catalog.pg_constraint c ON c.conrelid = r.oid
    UNION ALL
    SELECT 'indexes', r.object_key || '.' || pg_catalog.quote_ident(i.relname),
           jsonb_build_object('definition', pg_catalog.pg_get_indexdef(i.oid),
                              'valid', x.indisvalid, 'ready', x.indisready)
    FROM relations r
    JOIN pg_catalog.pg_index x ON x.indrelid = r.oid
    JOIN pg_catalog.pg_class i ON i.oid = x.indexrelid
    UNION ALL
    SELECT 'sequences', r.object_key, to_jsonb(s) - 'seqrelid' - 'seqtypid' ||
        jsonb_build_object('type', pg_catalog.format_type(s.seqtypid, NULL),
            'owned_by', (SELECT pg_catalog.format('%I.%I.%I', n.nspname, c.relname, a.attname)
                FROM pg_catalog.pg_depend d
                JOIN pg_catalog.pg_class c ON c.oid = d.refobjid
                JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
                JOIN pg_catalog.pg_attribute a ON a.attrelid = c.oid AND a.attnum = d.refobjsubid
                WHERE d.classid = 'pg_catalog.pg_class'::pg_catalog.regclass
                  AND d.refclassid = 'pg_catalog.pg_class'::pg_catalog.regclass
                  AND d.objid = r.oid AND d.deptype IN ('a', 'i')
                ORDER BY n.nspname, c.relname, a.attnum LIMIT 1))
    FROM relations r JOIN pg_catalog.pg_sequence s ON s.seqrelid = r.oid
    UNION ALL
    SELECT 'policies', r.object_key || '.' || pg_catalog.quote_ident(p.polname), jsonb_build_object(
        'command', p.polcmd, 'permissive', p.polpermissive,
        'roles', ARRAY(SELECT CASE WHEN role_oid = 0 THEN 'PUBLIC'
            ELSE pg_catalog.pg_get_userbyid(role_oid)::text END FROM unnest(p.polroles) AS role_oid ORDER BY 1),
        'using', pg_catalog.pg_get_expr(p.polqual, p.polrelid),
        'with_check', pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid))
    FROM relations r JOIN pg_catalog.pg_policy p ON p.polrelid = r.oid
    UNION ALL
    SELECT 'routines', r.object_key, jsonb_build_object(
        'return_type', pg_catalog.pg_get_function_result(r.oid), 'language', l.lanname,
        'owner', pg_catalog.pg_get_userbyid(r.proowner), 'security_definer', r.prosecdef,
        'volatility', r.provolatile, 'configuration', r.proconfig,
        'search_path', (SELECT substr(config, length('search_path=') + 1)
            FROM unnest(r.proconfig) AS config WHERE left(config, length('search_path=')) = 'search_path=' LIMIT 1),
        'definition', pg_catalog.pg_get_functiondef(r.oid))
    FROM routines r JOIN pg_catalog.pg_language l ON l.oid = r.prolang
    UNION ALL
    SELECT 'triggers', pg_catalog.format('%I.%I.%I', n.nspname, c.relname, t.tgname),
           jsonb_build_object('enabled', t.tgenabled, 'definition', pg_catalog.pg_get_triggerdef(t.oid))
    FROM pg_catalog.pg_trigger t
    JOIN pg_catalog.pg_class c ON c.oid = t.tgrelid
    JOIN namespaces n ON n.oid = c.relnamespace
    WHERE NOT t.tgisinternal AND (
        EXISTS (SELECT 1 FROM relations r WHERE r.oid = t.tgrelid AND r.schema_name <> 'storage')
        OR (n.nspname IN ('auth', 'storage') AND (
            left(t.tgname, 11) = 'shubhmangal'
            OR EXISTS (SELECT 1 FROM routines r WHERE r.oid = t.tgfoid)
        ))
    )
    UNION ALL
    SELECT 'grants', a.kind || ':' || a.object_key, jsonb_build_object(
        'grantor', a.grantor, 'grantee', a.grantee, 'privilege', a.privilege_type,
        'grantable', a.is_grantable, 'explicit_acl', a.explicit)
    FROM acl_entries a
    UNION ALL
    SELECT 'api_roles', a.rolname, jsonb_build_object(
        'inherits', a.rolinherit, 'bypasses_rls', a.rolbypassrls,
        'member_of', ARRAY(
            SELECT r.rolname FROM pg_catalog.pg_roles r
            WHERE r.oid <> a.oid AND pg_catalog.pg_has_role(a.oid, r.oid, 'MEMBER')
            ORDER BY r.rolname))
    FROM api_roles a
    UNION ALL
    SELECT 'effective_rpc_access', r.object_key || ':' || a.rolname,
           jsonb_build_object('execute', pg_catalog.has_function_privilege(a.oid, r.oid, 'EXECUTE'),
                             'schema_usage', pg_catalog.has_schema_privilege(a.oid, r.pronamespace, 'USAGE'))
    FROM routines r CROSS JOIN api_roles a
    UNION ALL
    SELECT 'storage_buckets', b.id, jsonb_build_object(
        'name', b.name, 'public', b.public, 'file_size_limit', b.file_size_limit,
        'allowed_mime_types', b.allowed_mime_types::jsonb)
    FROM optional_metadata m
    CROSS JOIN LATERAL XMLTABLE('/table/row' PASSING m.bucket_xml
        COLUMNS id text, name text, public boolean, file_size_limit bigint, allowed_mime_types text) b
    UNION ALL
    SELECT 'migration_history', h.version, '{}'::jsonb
    FROM optional_metadata m
    CROSS JOIN LATERAL XMLTABLE('/table/row' PASSING m.history_xml COLUMNS version text) h
), screening AS (
    -- Whole records with suspect metadata are withheld. False positives are intentional.
    SELECT $screen$(?x)
        -----BEGIN[ ][A-Z ]*PRIVATE[ ]KEY-----
        | sb_(secret|publishable)_[a-z0-9_-]{8,}
        | eyJ[a-z0-9_-]{8,}[.][a-z0-9_-]{8,}[.][a-z0-9_-]{8,}
        | (AKIA|ASIA)[A-Z0-9]{16}
        | (gh[pousr]_|github_pat_|xox[baprs]-|sk_live_|rk_live_|sk_test_|re_)[a-z0-9_-]{16,}
        | [a-z0-9+.-]+://[^[:space:]<>'"]+:[^[:space:]<>'"]+@
        | [[:alnum:]_.%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,}
        | (db[.])?[a-z0-9]{16,}[.]supabase[.]co
        | aws-[a-z0-9-]+[.]pooler[.]supabase[.]com
        | (password|passwd|pwd|secret|api[_-]?key|access[_-]?key|access[_-]?token|refresh[_-]?token|private[_-]?key)
          ['"\\]*[[:space:]]*([:=,]|=>)[[:space:]]*['"\\]+[^'"\\[:space:]]{4,}
        | authorization['"\\]*[[:space:]]*([:=,]|=>)[[:space:]]*['"\\]+(basic|bearer)[[:space:]]+[a-z0-9._+/=-]+
        | ['](basic|bearer)[[:space:]]+[a-z0-9._+/=-]{6,}
        | ['][a-z0-9_+/=-]{36,}[']
    $screen$ AS pattern
), screened AS (
    SELECT r.*, r.object_key ~* s.pattern AS key_withheld,
           (r.payload::text ~* s.pattern OR (
               r.section = 'columns'
               AND r.payload->>'default' IS NOT NULL
               AND r.object_key ~* '[.]"?[a-z0-9_]*(password|passwd|secret|api[_-]?key|private[_-]?key|token)[a-z0-9_]*"?$'
           )) AS payload_withheld
    FROM records r CROSS JOIN screening s
), export_rows AS (
    SELECT section,
           CASE WHEN key_withheld THEN NULL ELSE object_key END AS safe_key,
           key_withheld OR payload_withheld AS withheld,
           CASE WHEN key_withheld OR payload_withheld THEN NULL ELSE payload END AS safe_payload
    FROM screened
)
SELECT section, count(*) AS item_count, count(*) FILTER (WHERE withheld) AS withheld_count,
       jsonb_agg(jsonb_build_object('key', safe_key, 'withheld', withheld, 'metadata', safe_payload)
                 ORDER BY safe_key, safe_payload) AS records
FROM export_rows
GROUP BY section
ORDER BY CASE WHEN section = 'manifest' THEN 0 ELSE 1 END, section;
