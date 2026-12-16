-- Shubhmangal Matrimony: development migration 02. Run once after 01.
BEGIN;
CREATE TABLE catalog.education_levels (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, name text NOT NULL, is_active boolean NOT NULL DEFAULT true);
CREATE TABLE catalog.occupations (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, name text NOT NULL, is_active boolean NOT NULL DEFAULT true);
CREATE TABLE catalog.employment_types (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, name text NOT NULL);
CREATE TABLE catalog.income_bands (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), currency text NOT NULL CHECK(currency ~ '^[A-Z]{3}$'), minimum_minor bigint NOT NULL CHECK(minimum_minor>=0), maximum_minor bigint CHECK(maximum_minor>minimum_minor), label text NOT NULL);
CREATE TABLE catalog.marital_statuses (code text PRIMARY KEY, name text NOT NULL);
INSERT INTO catalog.marital_statuses VALUES ('never_married','Never married'),('divorced','Divorced'),('widowed','Widowed'),('separated','Separated');
INSERT INTO catalog.education_levels(code,name) VALUES ('secondary','Secondary'),('higher_secondary','Higher secondary'),('diploma','Diploma'),('undergraduate','Undergraduate'),('postgraduate','Postgraduate'),('doctorate','Doctorate'),('other','Other');
INSERT INTO catalog.employment_types(code,name) VALUES ('employed','Employed'),('self_employed','Self-employed'),('business','Business'),('student','Student'),('not_employed','Not employed'),('other','Other');
ALTER TABLE matrimony.matrimonial_profiles ADD CONSTRAINT fk_profile_marital_status FOREIGN KEY(marital_status) REFERENCES catalog.marital_statuses(code);
CREATE TABLE matrimony.profile_education (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, education_level_id uuid NOT NULL REFERENCES catalog.education_levels(id), degree_name text, field_of_study text, institution_name text, completion_year integer CHECK(completion_year BETWEEN 1900 AND 2200), is_primary boolean NOT NULL DEFAULT false);
CREATE UNIQUE INDEX uq_primary_education ON matrimony.profile_education(profile_id) WHERE is_primary;
CREATE TABLE matrimony.profile_employment (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, employment_type_id uuid REFERENCES catalog.employment_types(id), occupation_id uuid REFERENCES catalog.occupations(id), job_title text, organisation_name text, income_band_id uuid REFERENCES catalog.income_bands(id), work_city_id uuid REFERENCES catalog.cities(id), is_current boolean NOT NULL DEFAULT true);
CREATE INDEX idx_employment_profile ON matrimony.profile_employment(profile_id);
CREATE TABLE matrimony.profile_family (profile_id uuid PRIMARY KEY REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, family_type text, family_values text, father_occupation text, mother_occupation text, siblings_count integer CHECK(siblings_count>=0), family_city_id uuid REFERENCES catalog.cities(id), family_description text);
CREATE TABLE matrimony.profile_lifestyle (profile_id uuid PRIMARY KEY REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, dietary_preference text, smoking_preference text, drinking_preference text, hobbies text, relocation_willingness text CHECK(relocation_willingness IN ('yes','no','open_to_discussion')));
CREATE TABLE matrimony.profile_languages (profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, language_id uuid REFERENCES catalog.languages(id), PRIMARY KEY(profile_id,language_id));
CREATE TABLE matrimony.profile_cultural_details (profile_id uuid PRIMARY KEY REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, bedagu text, gotra text, cultural_notes text);
ALTER TABLE matrimony.partner_preferences ADD COLUMN minimum_height_cm integer CHECK(minimum_height_cm BETWEEN 50 AND 300), ADD COLUMN maximum_height_cm integer CHECK(maximum_height_cm BETWEEN 50 AND 300), ADD COLUMN relocation_preference text CHECK(relocation_preference IN ('yes','no','any')), ADD COLUMN version integer NOT NULL DEFAULT 1 CHECK(version>0), ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now(), ADD CONSTRAINT chk_preferred_height CHECK(minimum_height_cm<=maximum_height_cm);
CREATE TABLE matrimony.preference_rules (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, dimension text CHECK(dimension IN ('height','location','education','occupation','language','marital_status','subcommunity','lifestyle','relocation')), mode text NOT NULL CHECK(mode IN ('strict','flexible','any')), PRIMARY KEY(profile_id,dimension));
CREATE TABLE matrimony.preferred_locations (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, city_id uuid REFERENCES catalog.cities(id), PRIMARY KEY(profile_id,city_id));
CREATE TABLE matrimony.preferred_education_levels (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, education_level_id uuid REFERENCES catalog.education_levels(id), PRIMARY KEY(profile_id,education_level_id));
CREATE TABLE matrimony.preferred_occupations (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, occupation_id uuid REFERENCES catalog.occupations(id), PRIMARY KEY(profile_id,occupation_id));
CREATE TABLE matrimony.preferred_languages (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, language_id uuid REFERENCES catalog.languages(id), PRIMARY KEY(profile_id,language_id));
CREATE TABLE matrimony.preferred_marital_statuses (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, marital_status_code text REFERENCES catalog.marital_statuses(code), PRIMARY KEY(profile_id,marital_status_code));
CREATE TABLE matrimony.preferred_subcommunities (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, subcommunity_id uuid REFERENCES catalog.subcommunities(id), PRIMARY KEY(profile_id,subcommunity_id));
CREATE TABLE matrimony.preferred_lifestyles (profile_id uuid REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE, dimension text CHECK(dimension IN ('dietary_preference','smoking_preference','drinking_preference')), preferred_value text NOT NULL, PRIMARY KEY(profile_id,dimension,preferred_value));
-- All tables remain inaccessible to ordinary clients until reviewed API policies exist.
DO $$ DECLARE r record; BEGIN
 FOR r IN SELECT schemaname,tablename FROM pg_tables WHERE schemaname IN ('catalog','matrimony') LOOP
 EXECUTE format('ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY',r.schemaname,r.tablename);
 EXECUTE format('REVOKE ALL ON TABLE %I.%I FROM PUBLIC, anon, authenticated',r.schemaname,r.tablename);
 END LOOP;
END $$;
COMMIT;
