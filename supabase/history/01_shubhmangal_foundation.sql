-- Shubhmangal Matrimony: foundation only, development project.
-- Run once on an empty project. All application tables are private by default.
BEGIN;
CREATE SCHEMA identity;
CREATE SCHEMA catalog;
CREATE SCHEMA matrimony;
CREATE SCHEMA security;
CREATE SCHEMA compliance;
CREATE SCHEMA matching;
CREATE SCHEMA messaging;
CREATE SCHEMA media;
CREATE SCHEMA billing;
CREATE SCHEMA operations;
CREATE SCHEMA notification;
CREATE SCHEMA internal;
CREATE TABLE identity.accounts (
 id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 display_name text, preferred_locale text NOT NULL DEFAULT 'en' CHECK(preferred_locale IN ('en','mr','kn')),
 status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','restricted','deletion_pending')),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE catalog.communities (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, name text NOT NULL, is_active boolean NOT NULL DEFAULT true);
INSERT INTO catalog.communities(code,name) VALUES ('lingayat','Lingayat');
CREATE TABLE catalog.subcommunities (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), community_id uuid NOT NULL REFERENCES catalog.communities(id), name text NOT NULL, UNIQUE(community_id,name), UNIQUE(id,community_id));
CREATE TABLE catalog.languages (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, name text NOT NULL);
INSERT INTO catalog.languages(code,name) VALUES ('en','English'),('mr','Marathi'),('kn','Kannada');
CREATE TABLE catalog.countries (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, name text NOT NULL);
INSERT INTO catalog.countries(code,name) VALUES ('IN','India');
CREATE TABLE catalog.states (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), country_id uuid NOT NULL REFERENCES catalog.countries(id), name text NOT NULL, UNIQUE(country_id,name));
CREATE TABLE catalog.districts (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), state_id uuid NOT NULL REFERENCES catalog.states(id), name text NOT NULL, UNIQUE(state_id,name));
CREATE TABLE catalog.cities (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), district_id uuid NOT NULL REFERENCES catalog.districts(id), name text NOT NULL, UNIQUE(district_id,name));
CREATE TABLE matrimony.matrimonial_profiles (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_code text UNIQUE NOT NULL DEFAULT ('SM-'||upper(replace(gen_random_uuid()::text,'-',''))),
 created_by_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 subject_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 display_name text NOT NULL, gender_code text, date_of_birth date NOT NULL,
 community_id uuid NOT NULL REFERENCES catalog.communities(id), subcommunity_id uuid,
 mother_tongue_id uuid REFERENCES catalog.languages(id), current_city_id uuid REFERENCES catalog.cities(id), native_city_id uuid REFERENCES catalog.cities(id),
 height_cm integer CHECK(height_cm BETWEEN 50 AND 300), marital_status text, about_me text,
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','submitted','under_review','correction_required','approved','rejected','active','paused','suspended','match_found','deletion_pending')),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), published_at timestamptz, version integer NOT NULL DEFAULT 1 CHECK(version>0),
 FOREIGN KEY(subcommunity_id,community_id) REFERENCES catalog.subcommunities(id,community_id), CHECK(date_of_birth >= DATE '1900-01-01')
);
CREATE TABLE compliance.policy_versions (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), policy_type text NOT NULL, version text NOT NULL, content_reference text NOT NULL, content_hash text NOT NULL, effective_at timestamptz NOT NULL, UNIQUE(policy_type,version));
CREATE TABLE compliance.consent_records (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, purpose_code text NOT NULL, policy_version_id uuid NOT NULL REFERENCES compliance.policy_versions(id), recorded_at timestamptz NOT NULL DEFAULT now(), withdrawn_at timestamptz, CHECK(withdrawn_at IS NULL OR withdrawn_at>=recorded_at));
CREATE TABLE identity.profile_access_grants (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, account_id uuid NOT NULL REFERENCES identity.accounts(id) ON DELETE CASCADE, relationship_type text NOT NULL, access_role text NOT NULL CHECK(access_role IN ('subject','manager','representative')), consent_record_id uuid REFERENCES compliance.consent_records(id), granted_at timestamptz NOT NULL DEFAULT now(), revoked_at timestamptz, CHECK(access_role='subject' OR consent_record_id IS NOT NULL));
CREATE UNIQUE INDEX uq_active_profile_grant ON identity.profile_access_grants(profile_id,account_id) WHERE revoked_at IS NULL;
CREATE TABLE matrimony.profile_privacy_settings (profile_id uuid PRIMARY KEY REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, discoverable boolean NOT NULL DEFAULT false, photo_visibility text NOT NULL DEFAULT 'connections' CHECK(photo_visibility IN ('eligible','connections','approved_requests')), income_visible boolean NOT NULL DEFAULT false, family_visible boolean NOT NULL DEFAULT false, activity_visible boolean NOT NULL DEFAULT false);
CREATE TABLE matrimony.partner_preferences (profile_id uuid PRIMARY KEY REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, minimum_age integer CHECK(minimum_age>=18), maximum_age integer CHECK(maximum_age>=18), age_mode text NOT NULL DEFAULT 'flexible' CHECK(age_mode IN ('strict','flexible','any')), CHECK(minimum_age<=maximum_age));
CREATE TABLE security.roles (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL);
CREATE TABLE security.permissions (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL);
CREATE TABLE security.role_permissions (role_id uuid REFERENCES security.roles(id) ON DELETE CASCADE, permission_id uuid REFERENCES security.permissions(id) ON DELETE CASCADE, PRIMARY KEY(role_id,permission_id));
CREATE TABLE security.role_assignments (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), account_id uuid NOT NULL REFERENCES identity.accounts(id) ON DELETE CASCADE, role_id uuid NOT NULL REFERENCES security.roles(id), granted_at timestamptz NOT NULL DEFAULT now(), revoked_at timestamptz);
CREATE UNIQUE INDEX uq_active_role ON security.role_assignments(account_id,role_id) WHERE revoked_at IS NULL;
CREATE TABLE compliance.audit_events (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, action_code text NOT NULL, resource_type text NOT NULL, resource_id uuid, reason_code text, created_at timestamptz NOT NULL DEFAULT now());
CREATE INDEX idx_profiles_discovery ON matrimony.matrimonial_profiles(status,community_id,current_city_id,published_at);
-- Deny all direct client access until reviewed API contracts and policies exist.
DO $$ DECLARE r record; BEGIN
 FOR r IN SELECT schemaname,tablename FROM pg_tables WHERE schemaname IN ('identity','catalog','matrimony','security','compliance','matching','messaging','media','billing','operations','notification','internal') LOOP
 EXECUTE format('ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY',r.schemaname,r.tablename);
 EXECUTE format('REVOKE ALL ON TABLE %I.%I FROM PUBLIC, anon, authenticated',r.schemaname,r.tablename);
 END LOOP;
END $$;
REVOKE ALL ON SCHEMA identity,catalog,matrimony,security,compliance,matching,messaging,media,billing,operations,notification,internal FROM PUBLIC,anon,authenticated;
COMMIT;
