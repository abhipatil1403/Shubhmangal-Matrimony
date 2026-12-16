-- Run as one read-only query in the Supabase SQL Editor.
-- The result contains column names and structural flags only.
WITH target AS (
    SELECT to_regclass('billing.store_products') AS oid
), constraints AS (
    SELECT c.contype, c.convalidated, c.condeferrable, c.condeferred,
           c.confupdtype, c.confdeltype, c.confmatchtype, c.confrelid, c.conindid,
           ARRAY(SELECT a.attname::text FROM unnest(c.conkey) WITH ORDINALITY k(attnum, pos)
                 JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.attnum
                 ORDER BY k.pos) AS columns,
           ARRAY(SELECT a.attname::text FROM unnest(c.confkey) WITH ORDINALITY k(attnum, pos)
                 JOIN pg_attribute a ON a.attrelid = c.confrelid AND a.attnum = k.attnum
                 ORDER BY k.pos) AS referenced_columns
    FROM target t JOIN pg_constraint c ON c.conrelid = t.oid
    WHERE c.contype IN ('f', 'u')
)
SELECT 'scope' AS item, jsonb_build_object('table_exists', oid IS NOT NULL) AS metadata
FROM target
UNION ALL
SELECT 'plan_version_fk', jsonb_build_object(
    'references_expected_table', confrelid = to_regclass('billing.plan_versions'),
    'referenced_columns', referenced_columns, 'validated', convalidated,
    'deferrable', condeferrable, 'initially_deferred', condeferred,
    'update_action', confupdtype, 'delete_action', confdeltype, 'match', confmatchtype)
FROM constraints WHERE contype = 'f' AND columns = ARRAY['plan_version_id']
UNION ALL
SELECT 'provider_product_unique', jsonb_build_object(
    'columns', c.columns, 'validated', c.convalidated, 'deferrable', c.condeferrable,
    'initially_deferred', c.condeferred, 'index_present', i.indexrelid IS NOT NULL,
    'index_unique', i.indisunique, 'index_valid', i.indisvalid, 'index_ready', i.indisready,
    'index_partial', i.indpred IS NOT NULL, 'index_has_expressions', i.indexprs IS NOT NULL,
    'index_nulls_not_distinct', i.indnullsnotdistinct, 'index_key_count', i.indnkeyatts,
    'index_total_columns', i.indnatts, 'index_method', a.amname)
FROM constraints c
LEFT JOIN pg_index i ON i.indexrelid = c.conindid
LEFT JOIN pg_class r ON r.oid = i.indexrelid
LEFT JOIN pg_am a ON a.oid = r.relam
WHERE c.contype = 'u' AND c.columns @> ARRAY['provider', 'product_code']
ORDER BY item;
