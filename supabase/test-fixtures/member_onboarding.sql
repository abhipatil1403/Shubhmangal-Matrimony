-- Synthetic local fixture. Never apply to a hosted database.
BEGIN;

WITH city_state AS (
    INSERT INTO catalog.states (country_id, name)
    SELECT id, 'Fixture State' FROM catalog.countries WHERE code = 'IN' RETURNING id
), city_district AS (
    INSERT INTO catalog.districts (state_id, name)
    SELECT id, 'Fixture District' FROM city_state RETURNING id
)
INSERT INTO catalog.cities (district_id, name)
SELECT id, 'Fixture City' FROM city_district;

INSERT INTO compliance.policy_versions (policy_type, version, content_reference, content_hash, effective_at)
SELECT kind, 'local-v1', 'fixture://onboarding/' || kind || '-v1',
       encode(sha256(convert_to(body, 'UTF8')), 'hex'), now()
FROM (VALUES
    ('privacy', 'Synthetic privacy document for isolated testing only.'),
    ('terms', 'Synthetic terms document for isolated testing only.')
) AS documents(kind, body);

COMMIT;
