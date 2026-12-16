-- REVIEW CANDIDATE. Validate in an empty, isolated Supabase project.
-- Never install this baseline on the existing hosted database.
-- Built from reconciled application definitions, with archived reference seeds.
-- Supabase supplies Auth, Storage and platform roles; this file adds only app integration.
-- The founder's narrow hosted metadata check confirmed the billing.store_products constraints.
BEGIN;

CREATE SCHEMA "billing";

CREATE SCHEMA "catalog";

CREATE SCHEMA "compliance";

CREATE SCHEMA "identity";

CREATE SCHEMA "internal";

CREATE SCHEMA "matching";

CREATE SCHEMA "matrimony";

CREATE SCHEMA "media";

CREATE SCHEMA "messaging";

CREATE SCHEMA "notification";

CREATE SCHEMA "operations";

CREATE SCHEMA "security";

CREATE TABLE "billing"."billing_events" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "provider" text NOT NULL, "event_key" text NOT NULL, "processed_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."billing_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."entitlement_definitions" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "description" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."entitlement_definitions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."entitlement_grants" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "membership_id" uuid NOT NULL, "entitlement_id" uuid NOT NULL, "allowance" integer, "revoked_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."entitlement_grants" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."entitlement_usage" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "grant_id" uuid NOT NULL, "idempotency_key" uuid NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."entitlement_usage" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."invoices" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "order_id" uuid NOT NULL, "invoice_number" text NOT NULL, "amount_minor" bigint NOT NULL, "currency" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."invoices" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."membership_plans" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "display_name" text NOT NULL, "is_active" boolean NOT NULL DEFAULT false, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."membership_plans" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."memberships" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "order_id" uuid, "profile_id" uuid, "plan_version_id" uuid NOT NULL, "starts_at" timestamp with time zone NOT NULL, "expires_at" timestamp with time zone NOT NULL, "status" text NOT NULL DEFAULT 'active'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."memberships" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."orders" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "account_id" uuid, "profile_id" uuid, "plan_version_id" uuid NOT NULL, "amount_minor" bigint NOT NULL, "currency" text NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."orders" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."payment_transactions" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "order_id" uuid NOT NULL, "provider" text NOT NULL, "provider_transaction_id" text NOT NULL, "amount_minor" bigint NOT NULL, "currency" text NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "verified_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."payment_transactions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."plan_entitlements" ("plan_version_id" uuid NOT NULL, "entitlement_id" uuid NOT NULL, "allowance" integer);

ALTER TABLE "billing"."plan_entitlements" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."plan_versions" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "plan_id" uuid NOT NULL, "version" integer NOT NULL, "duration_days" integer NOT NULL, "amount_minor" bigint NOT NULL, "currency" text NOT NULL DEFAULT 'INR'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."plan_versions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."refunds" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "payment_id" uuid NOT NULL, "amount_minor" bigint NOT NULL, "provider_reference" text, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."refunds" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "billing"."store_products" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "plan_version_id" uuid NOT NULL, "provider" text NOT NULL, "product_code" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "billing"."store_products" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."cities" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "district_id" uuid NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."cities" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."communities" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "name" text NOT NULL, "is_active" boolean NOT NULL DEFAULT true);

ALTER TABLE "catalog"."communities" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."countries" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."countries" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."districts" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "state_id" uuid NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."districts" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."education_levels" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "name" text NOT NULL, "is_active" boolean NOT NULL DEFAULT true);

ALTER TABLE "catalog"."education_levels" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."employment_types" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."employment_types" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."income_bands" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "currency" text NOT NULL, "minimum_minor" bigint NOT NULL, "maximum_minor" bigint, "label" text NOT NULL);

ALTER TABLE "catalog"."income_bands" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."languages" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."languages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."marital_statuses" ("code" text NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."marital_statuses" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."occupations" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL, "name" text NOT NULL, "is_active" boolean NOT NULL DEFAULT true);

ALTER TABLE "catalog"."occupations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."states" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "country_id" uuid NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."states" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "catalog"."subcommunities" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "community_id" uuid NOT NULL, "name" text NOT NULL);

ALTER TABLE "catalog"."subcommunities" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "compliance"."audit_events" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "actor_account_id" uuid, "action_code" text NOT NULL, "resource_type" text NOT NULL, "resource_id" uuid, "reason_code" text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "compliance"."audit_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "compliance"."consent_records" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "account_id" uuid, "profile_id" uuid, "purpose_code" text NOT NULL, "policy_version_id" uuid NOT NULL, "recorded_at" timestamp with time zone NOT NULL DEFAULT now(), "withdrawn_at" timestamp with time zone);

ALTER TABLE "compliance"."consent_records" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "compliance"."deletion_jobs" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "request_id" uuid NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "compliance"."deletion_jobs" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "compliance"."policy_versions" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "policy_type" text NOT NULL, "version" text NOT NULL, "content_reference" text NOT NULL, "content_hash" text NOT NULL, "effective_at" timestamp with time zone NOT NULL);

ALTER TABLE "compliance"."policy_versions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "compliance"."privacy_requests" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "account_id" uuid, "profile_id" uuid, "request_type" text NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "compliance"."privacy_requests" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "identity"."accounts" ("id" uuid NOT NULL, "display_name" text, "preferred_locale" text NOT NULL DEFAULT 'en'::text, "status" text NOT NULL DEFAULT 'active'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now(), "updated_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "identity"."accounts" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "identity"."profile_access_grants" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "account_id" uuid NOT NULL, "relationship_type" text NOT NULL, "access_role" text NOT NULL, "consent_record_id" uuid, "granted_at" timestamp with time zone NOT NULL DEFAULT now(), "revoked_at" timestamp with time zone);

ALTER TABLE "identity"."profile_access_grants" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."blocks" ("profile_id" uuid NOT NULL, "target_profile_id" uuid NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."blocks" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."connections" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_a_id" uuid NOT NULL, "profile_b_id" uuid NOT NULL, "interest_id" uuid, "status" text NOT NULL DEFAULT 'active'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."connections" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."contact_access_grants" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "request_id" uuid NOT NULL, "granted_by_account_id" uuid, "expires_at" timestamp with time zone, "revoked_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."contact_access_grants" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."contact_requests" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "requester_profile_id" uuid NOT NULL, "target_profile_id" uuid NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."contact_requests" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."interest_events" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "interest_id" uuid NOT NULL, "actor_account_id" uuid, "event_code" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."interest_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."interests" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "sender_profile_id" uuid NOT NULL, "recipient_profile_id" uuid NOT NULL, "actor_account_id" uuid, "status" text NOT NULL DEFAULT 'pending'::text, "responded_at" timestamp with time zone, "expires_at" timestamp with time zone, "idempotency_key" uuid NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."interests" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."ranking_configurations" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "version" integer NOT NULL, "weights" jsonb NOT NULL, "is_active" boolean NOT NULL DEFAULT false, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."ranking_configurations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."recommendation_events" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "candidate_profile_id" uuid NOT NULL, "configuration_id" uuid, "score" numeric, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."recommendation_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."recommendation_feedback" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "candidate_profile_id" uuid NOT NULL, "feedback" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."recommendation_feedback" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."saved_searches" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "name" text NOT NULL, "filters" jsonb NOT NULL DEFAULT '{}'::jsonb, "alerts_enabled" boolean NOT NULL DEFAULT false, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."saved_searches" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matching"."shortlists" ("profile_id" uuid NOT NULL, "target_profile_id" uuid NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matching"."shortlists" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."matrimonial_profiles" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_code" text NOT NULL DEFAULT ('SM-'::text || upper(replace((gen_random_uuid())::text, '-'::text, ''::text))), "created_by_account_id" uuid, "subject_account_id" uuid, "display_name" text NOT NULL, "gender_code" text, "date_of_birth" date NOT NULL, "community_id" uuid NOT NULL, "subcommunity_id" uuid, "mother_tongue_id" uuid, "current_city_id" uuid, "native_city_id" uuid, "height_cm" integer, "marital_status" text, "about_me" text, "status" text NOT NULL DEFAULT 'draft'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now(), "updated_at" timestamp with time zone NOT NULL DEFAULT now(), "published_at" timestamp with time zone, "version" integer NOT NULL DEFAULT 1);

ALTER TABLE "matrimony"."matrimonial_profiles" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."partner_preferences" ("profile_id" uuid NOT NULL, "minimum_age" integer, "maximum_age" integer, "age_mode" text NOT NULL DEFAULT 'flexible'::text, "minimum_height_cm" integer, "maximum_height_cm" integer, "relocation_preference" text, "version" integer NOT NULL DEFAULT 1, "updated_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matrimony"."partner_preferences" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preference_rules" ("profile_id" uuid NOT NULL, "dimension" text NOT NULL, "mode" text NOT NULL);

ALTER TABLE "matrimony"."preference_rules" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preferred_education_levels" ("profile_id" uuid NOT NULL, "education_level_id" uuid NOT NULL);

ALTER TABLE "matrimony"."preferred_education_levels" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preferred_languages" ("profile_id" uuid NOT NULL, "language_id" uuid NOT NULL);

ALTER TABLE "matrimony"."preferred_languages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preferred_lifestyles" ("profile_id" uuid NOT NULL, "dimension" text NOT NULL, "preferred_value" text NOT NULL);

ALTER TABLE "matrimony"."preferred_lifestyles" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preferred_locations" ("profile_id" uuid NOT NULL, "city_id" uuid NOT NULL);

ALTER TABLE "matrimony"."preferred_locations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preferred_marital_statuses" ("profile_id" uuid NOT NULL, "marital_status_code" text NOT NULL);

ALTER TABLE "matrimony"."preferred_marital_statuses" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preferred_occupations" ("profile_id" uuid NOT NULL, "occupation_id" uuid NOT NULL);

ALTER TABLE "matrimony"."preferred_occupations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."preferred_subcommunities" ("profile_id" uuid NOT NULL, "subcommunity_id" uuid NOT NULL);

ALTER TABLE "matrimony"."preferred_subcommunities" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_cultural_details" ("profile_id" uuid NOT NULL, "bedagu" text, "gotra" text, "cultural_notes" text);

ALTER TABLE "matrimony"."profile_cultural_details" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_education" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "education_level_id" uuid NOT NULL, "degree_name" text, "field_of_study" text, "institution_name" text, "completion_year" integer, "is_primary" boolean NOT NULL DEFAULT false);

ALTER TABLE "matrimony"."profile_education" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_employment" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "employment_type_id" uuid, "occupation_id" uuid, "job_title" text, "organisation_name" text, "income_band_id" uuid, "work_city_id" uuid, "is_current" boolean NOT NULL DEFAULT true);

ALTER TABLE "matrimony"."profile_employment" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_family" ("profile_id" uuid NOT NULL, "family_type" text, "family_values" text, "father_occupation" text, "mother_occupation" text, "siblings_count" integer, "family_city_id" uuid, "family_description" text);

ALTER TABLE "matrimony"."profile_family" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_languages" ("profile_id" uuid NOT NULL, "language_id" uuid NOT NULL);

ALTER TABLE "matrimony"."profile_languages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_lifestyle" ("profile_id" uuid NOT NULL, "dietary_preference" text, "smoking_preference" text, "drinking_preference" text, "hobbies" text, "relocation_willingness" text);

ALTER TABLE "matrimony"."profile_lifestyle" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_privacy_settings" ("profile_id" uuid NOT NULL, "discoverable" boolean NOT NULL DEFAULT false, "photo_visibility" text NOT NULL DEFAULT 'connections'::text, "income_visible" boolean NOT NULL DEFAULT false, "family_visible" boolean NOT NULL DEFAULT false, "activity_visible" boolean NOT NULL DEFAULT false);

ALTER TABLE "matrimony"."profile_privacy_settings" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "matrimony"."profile_status_history" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "actor_account_id" uuid, "previous_status" text NOT NULL, "new_status" text NOT NULL, "reason" text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "matrimony"."profile_status_history" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "media"."media_assets" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "owner_account_id" uuid, "bucket_id" text NOT NULL, "storage_path" text NOT NULL, "mime_type" text NOT NULL, "size_bytes" bigint NOT NULL, "width" integer, "height" integer, "checksum" text, "moderation_status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "media"."media_assets" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "media"."media_moderation_events" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "media_asset_id" uuid NOT NULL, "reviewer_account_id" uuid, "decision" text NOT NULL, "reason_code" text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "media"."media_moderation_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "media"."media_variants" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "media_asset_id" uuid NOT NULL, "bucket_id" text NOT NULL DEFAULT 'profile-media'::text, "variant_type" text NOT NULL, "storage_path" text NOT NULL, "width" integer NOT NULL, "height" integer NOT NULL, "size_bytes" bigint NOT NULL);

ALTER TABLE "media"."media_variants" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "media"."photo_access_grants" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "request_id" uuid NOT NULL, "requester_profile_id" uuid NOT NULL, "target_profile_id" uuid NOT NULL, "granted_by_account_id" uuid, "granted_at" timestamp with time zone NOT NULL DEFAULT now(), "expires_at" timestamp with time zone, "revoked_at" timestamp with time zone);

ALTER TABLE "media"."photo_access_grants" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "media"."photo_access_requests" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "requester_profile_id" uuid NOT NULL, "target_profile_id" uuid NOT NULL, "actor_account_id" uuid, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now(), "responded_at" timestamp with time zone);

ALTER TABLE "media"."photo_access_requests" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "media"."profile_photos" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "media_asset_id" uuid NOT NULL, "bucket_id" text NOT NULL DEFAULT 'profile-media'::text, "display_order" integer NOT NULL, "is_primary" boolean NOT NULL DEFAULT false, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "media"."profile_photos" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "messaging"."conversation_participants" ("conversation_id" uuid NOT NULL, "profile_id" uuid NOT NULL, "last_read_at" timestamp with time zone);

ALTER TABLE "messaging"."conversation_participants" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "messaging"."conversations" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "connection_id" uuid NOT NULL, "status" text NOT NULL DEFAULT 'active'::text, "last_message_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "messaging"."conversations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "messaging"."messages" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "conversation_id" uuid NOT NULL, "sender_profile_id" uuid NOT NULL, "sender_account_id" uuid, "client_message_id" uuid NOT NULL, "body" text NOT NULL, "deleted_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "messaging"."messages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "notification"."device_registrations" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "account_id" uuid NOT NULL, "token" text NOT NULL, "revoked_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "notification"."device_registrations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "notification"."notification_outbox" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "notification_id" uuid NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "attempts" integer NOT NULL DEFAULT 0, "next_attempt_at" timestamp with time zone NOT NULL DEFAULT now(), "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "notification"."notification_outbox" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "notification"."notification_preferences" ("account_id" uuid NOT NULL, "category" text NOT NULL, "enabled" boolean NOT NULL DEFAULT true);

ALTER TABLE "notification"."notification_preferences" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "notification"."notifications" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "account_id" uuid NOT NULL, "event_code" text NOT NULL, "resource_id" uuid, "read_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "notification"."notifications" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."curated_shortlist_items" ("shortlist_id" uuid NOT NULL, "candidate_profile_id" uuid NOT NULL);

ALTER TABLE "operations"."curated_shortlist_items" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."curated_shortlists" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "assignment_id" uuid NOT NULL, "title" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."curated_shortlists" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."follow_up_tasks" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "lead_id" uuid, "assigned_to_account_id" uuid, "due_at" timestamp with time zone NOT NULL, "completed_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."follow_up_tasks" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."import_batches" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "actor_account_id" uuid, "source" text NOT NULL, "status" text NOT NULL DEFAULT 'staged'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."import_batches" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."import_records" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "batch_id" uuid NOT NULL, "source_data" jsonb NOT NULL, "claimed_profile_id" uuid, "status" text NOT NULL DEFAULT 'staged'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."import_records" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."lead_activities" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "lead_id" uuid NOT NULL, "actor_account_id" uuid, "activity" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."lead_activities" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."leads" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "contact_name" text, "contact_phone" text, "source" text, "assigned_to_account_id" uuid, "converted_account_id" uuid, "status" text NOT NULL DEFAULT 'new'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."leads" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."matchmaker_assignments" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "matchmaker_account_id" uuid, "ended_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."matchmaker_assignments" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."support_internal_notes" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "ticket_id" uuid NOT NULL, "author_account_id" uuid, "body" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."support_internal_notes" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."support_messages" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "ticket_id" uuid NOT NULL, "author_account_id" uuid, "body" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."support_messages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "operations"."support_tickets" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "requester_account_id" uuid, "profile_id" uuid, "assigned_to_account_id" uuid, "subject" text NOT NULL, "category" text NOT NULL, "priority" text NOT NULL DEFAULT 'normal'::text, "status" text NOT NULL DEFAULT 'open'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "operations"."support_tickets" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."appeals" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "action_id" uuid NOT NULL, "requester_account_id" uuid, "reason" text NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "security"."appeals" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."enforcement_actions" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "case_id" uuid, "profile_id" uuid, "actor_account_id" uuid, "action_code" text NOT NULL, "reason" text NOT NULL, "expires_at" timestamp with time zone, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "security"."enforcement_actions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."moderation_cases" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "report_id" uuid, "assigned_to_account_id" uuid, "status" text NOT NULL DEFAULT 'open'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "security"."moderation_cases" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."moderation_reason_codes" ("code" text NOT NULL, "description" text NOT NULL, "is_active" boolean NOT NULL DEFAULT true);

ALTER TABLE "security"."moderation_reason_codes" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."permissions" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL);

ALTER TABLE "security"."permissions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."reports" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "reporter_account_id" uuid, "target_profile_id" uuid, "category" text NOT NULL, "description" text, "status" text NOT NULL DEFAULT 'open'::text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "security"."reports" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."role_assignments" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "account_id" uuid NOT NULL, "role_id" uuid NOT NULL, "granted_at" timestamp with time zone NOT NULL DEFAULT now(), "revoked_at" timestamp with time zone);

ALTER TABLE "security"."role_assignments" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."role_permissions" ("role_id" uuid NOT NULL, "permission_id" uuid NOT NULL);

ALTER TABLE "security"."role_permissions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."roles" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "code" text NOT NULL);

ALTER TABLE "security"."roles" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."verification_assertions" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "case_id" uuid NOT NULL, "profile_id" uuid NOT NULL, "verification_type" text NOT NULL, "issued_at" timestamp with time zone NOT NULL DEFAULT now(), "expires_at" timestamp with time zone, "revoked_at" timestamp with time zone);

ALTER TABLE "security"."verification_assertions" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."verification_cases" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "profile_id" uuid NOT NULL, "verification_type" text NOT NULL, "status" text NOT NULL DEFAULT 'pending'::text, "assigned_reviewer_id" uuid, "submitted_at" timestamp with time zone NOT NULL DEFAULT now(), "reviewed_at" timestamp with time zone, "expires_at" timestamp with time zone, "decision_reason_code" text);

ALTER TABLE "security"."verification_cases" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."verification_documents" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "case_id" uuid NOT NULL, "media_asset_id" uuid NOT NULL, "bucket_id" text NOT NULL DEFAULT 'verification-private'::text, "document_type" text NOT NULL, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "security"."verification_documents" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "security"."verification_events" ("id" uuid NOT NULL DEFAULT gen_random_uuid(), "case_id" uuid NOT NULL, "actor_account_id" uuid, "event_code" text NOT NULL, "reason_code" text, "created_at" timestamp with time zone NOT NULL DEFAULT now());

ALTER TABLE "security"."verification_events" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "billing"."billing_events" ADD CONSTRAINT "billing_events_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."billing_events" ADD CONSTRAINT "billing_events_provider_event_key_key" UNIQUE (provider, event_key);

ALTER TABLE "billing"."entitlement_definitions" ADD CONSTRAINT "entitlement_definitions_code_key" UNIQUE (code);

ALTER TABLE "billing"."entitlement_definitions" ADD CONSTRAINT "entitlement_definitions_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."entitlement_grants" ADD CONSTRAINT "entitlement_grants_allowance_check" CHECK ((allowance >= 0));

ALTER TABLE "billing"."entitlement_grants" ADD CONSTRAINT "entitlement_grants_membership_id_entitlement_id_key" UNIQUE (membership_id, entitlement_id);

ALTER TABLE "billing"."entitlement_grants" ADD CONSTRAINT "entitlement_grants_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."entitlement_usage" ADD CONSTRAINT "entitlement_usage_grant_id_idempotency_key_key" UNIQUE (grant_id, idempotency_key);

ALTER TABLE "billing"."entitlement_usage" ADD CONSTRAINT "entitlement_usage_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."invoices" ADD CONSTRAINT "invoices_amount_minor_check" CHECK ((amount_minor >= 0));

ALTER TABLE "billing"."invoices" ADD CONSTRAINT "invoices_invoice_number_key" UNIQUE (invoice_number);

ALTER TABLE "billing"."invoices" ADD CONSTRAINT "invoices_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."membership_plans" ADD CONSTRAINT "membership_plans_code_key" UNIQUE (code);

ALTER TABLE "billing"."membership_plans" ADD CONSTRAINT "membership_plans_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."memberships" ADD CONSTRAINT "memberships_check" CHECK ((expires_at > starts_at));

ALTER TABLE "billing"."memberships" ADD CONSTRAINT "memberships_order_id_key" UNIQUE (order_id);

ALTER TABLE "billing"."memberships" ADD CONSTRAINT "memberships_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."memberships" ADD CONSTRAINT "memberships_status_check" CHECK ((status = ANY (ARRAY['active'::text, 'expired'::text, 'revoked'::text])));

ALTER TABLE "billing"."orders" ADD CONSTRAINT "orders_amount_minor_check" CHECK ((amount_minor >= 0));

ALTER TABLE "billing"."orders" ADD CONSTRAINT "orders_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."orders" ADD CONSTRAINT "orders_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'verified'::text, 'failed'::text, 'cancelled'::text])));

ALTER TABLE "billing"."payment_transactions" ADD CONSTRAINT "payment_transactions_amount_minor_check" CHECK ((amount_minor >= 0));

ALTER TABLE "billing"."payment_transactions" ADD CONSTRAINT "payment_transactions_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."payment_transactions" ADD CONSTRAINT "payment_transactions_provider_provider_transaction_id_key" UNIQUE (provider, provider_transaction_id);

ALTER TABLE "billing"."payment_transactions" ADD CONSTRAINT "payment_transactions_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'verified'::text, 'failed'::text, 'reversed'::text])));

ALTER TABLE "billing"."plan_entitlements" ADD CONSTRAINT "plan_entitlements_allowance_check" CHECK ((allowance >= 0));

ALTER TABLE "billing"."plan_entitlements" ADD CONSTRAINT "plan_entitlements_pkey" PRIMARY KEY (plan_version_id, entitlement_id);

ALTER TABLE "billing"."plan_versions" ADD CONSTRAINT "plan_versions_amount_minor_check" CHECK ((amount_minor >= 0));

ALTER TABLE "billing"."plan_versions" ADD CONSTRAINT "plan_versions_duration_days_check" CHECK ((duration_days > 0));

ALTER TABLE "billing"."plan_versions" ADD CONSTRAINT "plan_versions_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."plan_versions" ADD CONSTRAINT "plan_versions_plan_id_version_key" UNIQUE (plan_id, version);

ALTER TABLE "billing"."refunds" ADD CONSTRAINT "refunds_amount_minor_check" CHECK ((amount_minor > 0));

ALTER TABLE "billing"."refunds" ADD CONSTRAINT "refunds_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."refunds" ADD CONSTRAINT "refunds_provider_reference_key" UNIQUE (provider_reference);

ALTER TABLE "billing"."refunds" ADD CONSTRAINT "refunds_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'verified'::text, 'failed'::text])));

ALTER TABLE "billing"."store_products" ADD CONSTRAINT "store_products_pkey" PRIMARY KEY (id);

-- The foreign key and the unique constraint and its backing index match the hosted check.
ALTER TABLE billing.store_products ADD CONSTRAINT store_products_plan_version_id_fkey
    FOREIGN KEY (plan_version_id) REFERENCES billing.plan_versions(id);
ALTER TABLE billing.store_products ADD CONSTRAINT store_products_provider_product_code_key
    UNIQUE (provider, product_code);

ALTER TABLE "catalog"."cities" ADD CONSTRAINT "cities_district_id_name_key" UNIQUE (district_id, name);

ALTER TABLE "catalog"."cities" ADD CONSTRAINT "cities_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."communities" ADD CONSTRAINT "communities_code_key" UNIQUE (code);

ALTER TABLE "catalog"."communities" ADD CONSTRAINT "communities_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."countries" ADD CONSTRAINT "countries_code_key" UNIQUE (code);

ALTER TABLE "catalog"."countries" ADD CONSTRAINT "countries_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."districts" ADD CONSTRAINT "districts_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."districts" ADD CONSTRAINT "districts_state_id_name_key" UNIQUE (state_id, name);

ALTER TABLE "catalog"."education_levels" ADD CONSTRAINT "education_levels_code_key" UNIQUE (code);

ALTER TABLE "catalog"."education_levels" ADD CONSTRAINT "education_levels_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."employment_types" ADD CONSTRAINT "employment_types_code_key" UNIQUE (code);

ALTER TABLE "catalog"."employment_types" ADD CONSTRAINT "employment_types_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."income_bands" ADD CONSTRAINT "income_bands_check" CHECK ((maximum_minor > minimum_minor));

ALTER TABLE "catalog"."income_bands" ADD CONSTRAINT "income_bands_currency_check" CHECK ((currency ~ '^[A-Z]{3}$'::text));

ALTER TABLE "catalog"."income_bands" ADD CONSTRAINT "income_bands_minimum_minor_check" CHECK ((minimum_minor >= 0));

ALTER TABLE "catalog"."income_bands" ADD CONSTRAINT "income_bands_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."languages" ADD CONSTRAINT "languages_code_key" UNIQUE (code);

ALTER TABLE "catalog"."languages" ADD CONSTRAINT "languages_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."marital_statuses" ADD CONSTRAINT "marital_statuses_pkey" PRIMARY KEY (code);

ALTER TABLE "catalog"."occupations" ADD CONSTRAINT "occupations_code_key" UNIQUE (code);

ALTER TABLE "catalog"."occupations" ADD CONSTRAINT "occupations_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."states" ADD CONSTRAINT "states_country_id_name_key" UNIQUE (country_id, name);

ALTER TABLE "catalog"."states" ADD CONSTRAINT "states_pkey" PRIMARY KEY (id);

ALTER TABLE "catalog"."subcommunities" ADD CONSTRAINT "subcommunities_community_id_name_key" UNIQUE (community_id, name);

ALTER TABLE "catalog"."subcommunities" ADD CONSTRAINT "subcommunities_id_community_id_key" UNIQUE (id, community_id);

ALTER TABLE "catalog"."subcommunities" ADD CONSTRAINT "subcommunities_pkey" PRIMARY KEY (id);

ALTER TABLE "compliance"."audit_events" ADD CONSTRAINT "audit_events_pkey" PRIMARY KEY (id);

ALTER TABLE "compliance"."consent_records" ADD CONSTRAINT "consent_records_check" CHECK (((withdrawn_at IS NULL) OR (withdrawn_at >= recorded_at)));

ALTER TABLE "compliance"."consent_records" ADD CONSTRAINT "consent_records_pkey" PRIMARY KEY (id);

ALTER TABLE "compliance"."deletion_jobs" ADD CONSTRAINT "deletion_jobs_pkey" PRIMARY KEY (id);

ALTER TABLE "compliance"."deletion_jobs" ADD CONSTRAINT "deletion_jobs_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'processing'::text, 'completed'::text, 'failed'::text])));

ALTER TABLE "compliance"."policy_versions" ADD CONSTRAINT "policy_versions_pkey" PRIMARY KEY (id);

ALTER TABLE "compliance"."policy_versions" ADD CONSTRAINT "policy_versions_policy_type_version_key" UNIQUE (policy_type, version);

ALTER TABLE "compliance"."privacy_requests" ADD CONSTRAINT "privacy_requests_pkey" PRIMARY KEY (id);

ALTER TABLE "compliance"."privacy_requests" ADD CONSTRAINT "privacy_requests_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'processing'::text, 'completed'::text, 'rejected'::text])));

ALTER TABLE "identity"."accounts" ADD CONSTRAINT "accounts_pkey" PRIMARY KEY (id);

ALTER TABLE "identity"."accounts" ADD CONSTRAINT "accounts_preferred_locale_check" CHECK ((preferred_locale = ANY (ARRAY['en'::text, 'mr'::text, 'kn'::text])));

ALTER TABLE "identity"."accounts" ADD CONSTRAINT "accounts_status_check" CHECK ((status = ANY (ARRAY['active'::text, 'restricted'::text, 'deletion_pending'::text])));

ALTER TABLE "identity"."profile_access_grants" ADD CONSTRAINT "profile_access_grants_access_role_check" CHECK ((access_role = ANY (ARRAY['subject'::text, 'manager'::text, 'representative'::text])));

ALTER TABLE "identity"."profile_access_grants" ADD CONSTRAINT "profile_access_grants_check" CHECK (((access_role = 'subject'::text) OR (consent_record_id IS NOT NULL)));

ALTER TABLE "identity"."profile_access_grants" ADD CONSTRAINT "profile_access_grants_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."blocks" ADD CONSTRAINT "blocks_check" CHECK ((profile_id <> target_profile_id));

ALTER TABLE "matching"."blocks" ADD CONSTRAINT "blocks_pkey" PRIMARY KEY (profile_id, target_profile_id);

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_check" CHECK ((profile_a_id < profile_b_id));

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_interest_id_key" UNIQUE (interest_id);

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_profile_a_id_profile_b_id_key" UNIQUE (profile_a_id, profile_b_id);

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_status_check" CHECK ((status = ANY (ARRAY['active'::text, 'closed'::text, 'restricted'::text])));

ALTER TABLE "matching"."contact_access_grants" ADD CONSTRAINT "contact_access_grants_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."contact_access_grants" ADD CONSTRAINT "contact_access_grants_request_id_key" UNIQUE (request_id);

ALTER TABLE "matching"."contact_requests" ADD CONSTRAINT "contact_requests_check" CHECK ((requester_profile_id <> target_profile_id));

ALTER TABLE "matching"."contact_requests" ADD CONSTRAINT "contact_requests_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."contact_requests" ADD CONSTRAINT "contact_requests_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'declined'::text, 'withdrawn'::text, 'expired'::text])));

ALTER TABLE "matching"."interest_events" ADD CONSTRAINT "interest_events_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."interests" ADD CONSTRAINT "interests_actor_account_id_idempotency_key_key" UNIQUE (actor_account_id, idempotency_key);

ALTER TABLE "matching"."interests" ADD CONSTRAINT "interests_check" CHECK ((sender_profile_id <> recipient_profile_id));

ALTER TABLE "matching"."interests" ADD CONSTRAINT "interests_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."interests" ADD CONSTRAINT "interests_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'declined'::text, 'withdrawn'::text, 'expired'::text])));

ALTER TABLE "matching"."ranking_configurations" ADD CONSTRAINT "ranking_configurations_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."ranking_configurations" ADD CONSTRAINT "ranking_configurations_version_key" UNIQUE (version);

ALTER TABLE "matching"."recommendation_events" ADD CONSTRAINT "recommendation_events_check" CHECK ((profile_id <> candidate_profile_id));

ALTER TABLE "matching"."recommendation_events" ADD CONSTRAINT "recommendation_events_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."recommendation_feedback" ADD CONSTRAINT "recommendation_feedback_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."saved_searches" ADD CONSTRAINT "saved_searches_pkey" PRIMARY KEY (id);

ALTER TABLE "matching"."shortlists" ADD CONSTRAINT "shortlists_check" CHECK ((profile_id <> target_profile_id));

ALTER TABLE "matching"."shortlists" ADD CONSTRAINT "shortlists_pkey" PRIMARY KEY (profile_id, target_profile_id);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_date_of_birth_check" CHECK ((date_of_birth >= '1900-01-01'::date));

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_height_cm_check" CHECK (((height_cm >= 50) AND (height_cm <= 300)));

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_pkey" PRIMARY KEY (id);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_profile_code_key" UNIQUE (profile_code);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_status_check" CHECK ((status = ANY (ARRAY['draft'::text, 'submitted'::text, 'under_review'::text, 'correction_required'::text, 'approved'::text, 'rejected'::text, 'active'::text, 'paused'::text, 'suspended'::text, 'match_found'::text, 'deletion_pending'::text])));

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_version_check" CHECK ((version > 0));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "chk_preferred_height" CHECK ((minimum_height_cm <= maximum_height_cm));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_age_mode_check" CHECK ((age_mode = ANY (ARRAY['strict'::text, 'flexible'::text, 'any'::text])));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_check" CHECK ((minimum_age <= maximum_age));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_maximum_age_check" CHECK ((maximum_age >= 18));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_maximum_height_cm_check" CHECK (((maximum_height_cm >= 50) AND (maximum_height_cm <= 300)));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_minimum_age_check" CHECK ((minimum_age >= 18));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_minimum_height_cm_check" CHECK (((minimum_height_cm >= 50) AND (minimum_height_cm <= 300)));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_pkey" PRIMARY KEY (profile_id);

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_relocation_preference_check" CHECK ((relocation_preference = ANY (ARRAY['yes'::text, 'no'::text, 'any'::text])));

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_version_check" CHECK ((version > 0));

ALTER TABLE "matrimony"."preference_rules" ADD CONSTRAINT "preference_rules_dimension_check" CHECK ((dimension = ANY (ARRAY['height'::text, 'location'::text, 'education'::text, 'occupation'::text, 'language'::text, 'marital_status'::text, 'subcommunity'::text, 'lifestyle'::text, 'relocation'::text])));

ALTER TABLE "matrimony"."preference_rules" ADD CONSTRAINT "preference_rules_mode_check" CHECK ((mode = ANY (ARRAY['strict'::text, 'flexible'::text, 'any'::text])));

ALTER TABLE "matrimony"."preference_rules" ADD CONSTRAINT "preference_rules_pkey" PRIMARY KEY (profile_id, dimension);

ALTER TABLE "matrimony"."preferred_education_levels" ADD CONSTRAINT "preferred_education_levels_pkey" PRIMARY KEY (profile_id, education_level_id);

ALTER TABLE "matrimony"."preferred_languages" ADD CONSTRAINT "preferred_languages_pkey" PRIMARY KEY (profile_id, language_id);

ALTER TABLE "matrimony"."preferred_lifestyles" ADD CONSTRAINT "preferred_lifestyles_dimension_check" CHECK ((dimension = ANY (ARRAY['dietary_preference'::text, 'smoking_preference'::text, 'drinking_preference'::text])));

ALTER TABLE "matrimony"."preferred_lifestyles" ADD CONSTRAINT "preferred_lifestyles_pkey" PRIMARY KEY (profile_id, dimension, preferred_value);

ALTER TABLE "matrimony"."preferred_locations" ADD CONSTRAINT "preferred_locations_pkey" PRIMARY KEY (profile_id, city_id);

ALTER TABLE "matrimony"."preferred_marital_statuses" ADD CONSTRAINT "preferred_marital_statuses_pkey" PRIMARY KEY (profile_id, marital_status_code);

ALTER TABLE "matrimony"."preferred_occupations" ADD CONSTRAINT "preferred_occupations_pkey" PRIMARY KEY (profile_id, occupation_id);

ALTER TABLE "matrimony"."preferred_subcommunities" ADD CONSTRAINT "preferred_subcommunities_pkey" PRIMARY KEY (profile_id, subcommunity_id);

ALTER TABLE "matrimony"."profile_cultural_details" ADD CONSTRAINT "profile_cultural_details_pkey" PRIMARY KEY (profile_id);

ALTER TABLE "matrimony"."profile_education" ADD CONSTRAINT "profile_education_completion_year_check" CHECK (((completion_year >= 1900) AND (completion_year <= 2200)));

ALTER TABLE "matrimony"."profile_education" ADD CONSTRAINT "profile_education_pkey" PRIMARY KEY (id);

ALTER TABLE "matrimony"."profile_employment" ADD CONSTRAINT "profile_employment_pkey" PRIMARY KEY (id);

ALTER TABLE "matrimony"."profile_family" ADD CONSTRAINT "profile_family_pkey" PRIMARY KEY (profile_id);

ALTER TABLE "matrimony"."profile_family" ADD CONSTRAINT "profile_family_siblings_count_check" CHECK ((siblings_count >= 0));

ALTER TABLE "matrimony"."profile_languages" ADD CONSTRAINT "profile_languages_pkey" PRIMARY KEY (profile_id, language_id);

ALTER TABLE "matrimony"."profile_lifestyle" ADD CONSTRAINT "profile_lifestyle_pkey" PRIMARY KEY (profile_id);

ALTER TABLE "matrimony"."profile_lifestyle" ADD CONSTRAINT "profile_lifestyle_relocation_willingness_check" CHECK ((relocation_willingness = ANY (ARRAY['yes'::text, 'no'::text, 'open_to_discussion'::text])));

ALTER TABLE "matrimony"."profile_privacy_settings" ADD CONSTRAINT "profile_privacy_settings_photo_visibility_check" CHECK ((photo_visibility = ANY (ARRAY['eligible'::text, 'connections'::text, 'approved_requests'::text])));

ALTER TABLE "matrimony"."profile_privacy_settings" ADD CONSTRAINT "profile_privacy_settings_pkey" PRIMARY KEY (profile_id);

ALTER TABLE "matrimony"."profile_status_history" ADD CONSTRAINT "profile_status_history_pkey" PRIMARY KEY (id);

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_bucket_id_check" CHECK ((bucket_id = ANY (ARRAY['profile-media'::text, 'verification-private'::text])));

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_bucket_id_storage_path_key" UNIQUE (bucket_id, storage_path);

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_height_check" CHECK ((height > 0));

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_id_bucket_id_key" UNIQUE (id, bucket_id);

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_moderation_status_check" CHECK ((moderation_status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text, 'revoked'::text])));

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_pkey" PRIMARY KEY (id);

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_size_bytes_check" CHECK ((size_bytes > 0));

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_storage_path_check" CHECK ((length(storage_path) > 0));

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_width_check" CHECK ((width > 0));

ALTER TABLE "media"."media_moderation_events" ADD CONSTRAINT "media_moderation_events_decision_check" CHECK ((decision = ANY (ARRAY['approved'::text, 'rejected'::text, 'revoked'::text, 'pending'::text])));

ALTER TABLE "media"."media_moderation_events" ADD CONSTRAINT "media_moderation_events_pkey" PRIMARY KEY (id);

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_bucket_id_check" CHECK ((bucket_id = 'profile-media'::text));

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_bucket_id_storage_path_key" UNIQUE (bucket_id, storage_path);

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_height_check" CHECK ((height > 0));

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_media_asset_id_variant_type_key" UNIQUE (media_asset_id, variant_type);

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_pkey" PRIMARY KEY (id);

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_size_bytes_check" CHECK ((size_bytes > 0));

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_variant_type_check" CHECK ((variant_type = ANY (ARRAY['thumbnail'::text, 'card'::text, 'display'::text])));

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_width_check" CHECK ((width > 0));

ALTER TABLE "media"."photo_access_grants" ADD CONSTRAINT "photo_access_grants_check" CHECK (((expires_at IS NULL) OR (expires_at > granted_at)));

ALTER TABLE "media"."photo_access_grants" ADD CONSTRAINT "photo_access_grants_check1" CHECK (((revoked_at IS NULL) OR (revoked_at >= granted_at)));

ALTER TABLE "media"."photo_access_grants" ADD CONSTRAINT "photo_access_grants_pkey" PRIMARY KEY (id);

ALTER TABLE "media"."photo_access_grants" ADD CONSTRAINT "photo_access_grants_request_id_key" UNIQUE (request_id);

ALTER TABLE "media"."photo_access_requests" ADD CONSTRAINT "photo_access_requests_check" CHECK ((requester_profile_id <> target_profile_id));

ALTER TABLE "media"."photo_access_requests" ADD CONSTRAINT "photo_access_requests_id_requester_profile_id_target_profil_key" UNIQUE (id, requester_profile_id, target_profile_id);

ALTER TABLE "media"."photo_access_requests" ADD CONSTRAINT "photo_access_requests_pkey" PRIMARY KEY (id);

ALTER TABLE "media"."photo_access_requests" ADD CONSTRAINT "photo_access_requests_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'declined'::text, 'withdrawn'::text, 'expired'::text])));

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_bucket_id_check" CHECK ((bucket_id = 'profile-media'::text));

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_display_order_check" CHECK (((display_order >= 0) AND (display_order <= 5)));

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_id_profile_id_key" UNIQUE (id, profile_id);

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_media_asset_id_key" UNIQUE (media_asset_id);

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_pkey" PRIMARY KEY (id);

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_profile_id_display_order_key" UNIQUE (profile_id, display_order);

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text, 'revoked'::text])));

ALTER TABLE "messaging"."conversation_participants" ADD CONSTRAINT "conversation_participants_pkey" PRIMARY KEY (conversation_id, profile_id);

ALTER TABLE "messaging"."conversations" ADD CONSTRAINT "conversations_connection_id_key" UNIQUE (connection_id);

ALTER TABLE "messaging"."conversations" ADD CONSTRAINT "conversations_pkey" PRIMARY KEY (id);

ALTER TABLE "messaging"."conversations" ADD CONSTRAINT "conversations_status_check" CHECK ((status = ANY (ARRAY['active'::text, 'restricted'::text, 'closed'::text])));

ALTER TABLE "messaging"."messages" ADD CONSTRAINT "messages_body_check" CHECK (((length(body) >= 1) AND (length(body) <= 4000)));

ALTER TABLE "messaging"."messages" ADD CONSTRAINT "messages_conversation_id_sender_profile_id_client_message_i_key" UNIQUE (conversation_id, sender_profile_id, client_message_id);

ALTER TABLE "messaging"."messages" ADD CONSTRAINT "messages_pkey" PRIMARY KEY (id);

ALTER TABLE "notification"."device_registrations" ADD CONSTRAINT "device_registrations_pkey" PRIMARY KEY (id);

ALTER TABLE "notification"."device_registrations" ADD CONSTRAINT "device_registrations_token_key" UNIQUE (token);

ALTER TABLE "notification"."notification_outbox" ADD CONSTRAINT "notification_outbox_attempts_check" CHECK ((attempts >= 0));

ALTER TABLE "notification"."notification_outbox" ADD CONSTRAINT "notification_outbox_pkey" PRIMARY KEY (id);

ALTER TABLE "notification"."notification_outbox" ADD CONSTRAINT "notification_outbox_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'processing'::text, 'sent'::text, 'failed'::text])));

ALTER TABLE "notification"."notification_preferences" ADD CONSTRAINT "notification_preferences_pkey" PRIMARY KEY (account_id, category);

ALTER TABLE "notification"."notifications" ADD CONSTRAINT "notifications_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."curated_shortlist_items" ADD CONSTRAINT "curated_shortlist_items_pkey" PRIMARY KEY (shortlist_id, candidate_profile_id);

ALTER TABLE "operations"."curated_shortlists" ADD CONSTRAINT "curated_shortlists_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."follow_up_tasks" ADD CONSTRAINT "follow_up_tasks_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."import_batches" ADD CONSTRAINT "import_batches_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."import_batches" ADD CONSTRAINT "import_batches_status_check" CHECK ((status = ANY (ARRAY['staged'::text, 'reviewing'::text, 'completed'::text, 'rejected'::text])));

ALTER TABLE "operations"."import_records" ADD CONSTRAINT "import_records_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."import_records" ADD CONSTRAINT "import_records_status_check" CHECK ((status = ANY (ARRAY['staged'::text, 'invalid'::text, 'consent_pending'::text, 'claimed'::text, 'rejected'::text])));

ALTER TABLE "operations"."lead_activities" ADD CONSTRAINT "lead_activities_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."leads" ADD CONSTRAINT "leads_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."leads" ADD CONSTRAINT "leads_status_check" CHECK ((status = ANY (ARRAY['new'::text, 'contacted'::text, 'interested'::text, 'registration_pending'::text, 'converted'::text, 'closed'::text, 'do_not_contact'::text])));

ALTER TABLE "operations"."matchmaker_assignments" ADD CONSTRAINT "matchmaker_assignments_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."support_internal_notes" ADD CONSTRAINT "support_internal_notes_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."support_messages" ADD CONSTRAINT "support_messages_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."support_tickets" ADD CONSTRAINT "support_tickets_pkey" PRIMARY KEY (id);

ALTER TABLE "operations"."support_tickets" ADD CONSTRAINT "support_tickets_status_check" CHECK ((status = ANY (ARRAY['open'::text, 'assigned'::text, 'in_progress'::text, 'awaiting_member'::text, 'resolved'::text, 'closed'::text, 'reopened'::text])));

ALTER TABLE "security"."appeals" ADD CONSTRAINT "appeals_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."appeals" ADD CONSTRAINT "appeals_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])));

ALTER TABLE "security"."enforcement_actions" ADD CONSTRAINT "enforcement_actions_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."moderation_cases" ADD CONSTRAINT "moderation_cases_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."moderation_cases" ADD CONSTRAINT "moderation_cases_status_check" CHECK ((status = ANY (ARRAY['open'::text, 'investigating'::text, 'resolved'::text, 'closed'::text])));

ALTER TABLE "security"."moderation_reason_codes" ADD CONSTRAINT "moderation_reason_codes_pkey" PRIMARY KEY (code);

ALTER TABLE "security"."permissions" ADD CONSTRAINT "permissions_code_key" UNIQUE (code);

ALTER TABLE "security"."permissions" ADD CONSTRAINT "permissions_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."reports" ADD CONSTRAINT "reports_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."reports" ADD CONSTRAINT "reports_status_check" CHECK ((status = ANY (ARRAY['open'::text, 'reviewing'::text, 'resolved'::text, 'dismissed'::text])));

ALTER TABLE "security"."role_assignments" ADD CONSTRAINT "role_assignments_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."role_permissions" ADD CONSTRAINT "role_permissions_pkey" PRIMARY KEY (role_id, permission_id);

ALTER TABLE "security"."roles" ADD CONSTRAINT "roles_code_key" UNIQUE (code);

ALTER TABLE "security"."roles" ADD CONSTRAINT "roles_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."verification_assertions" ADD CONSTRAINT "verification_assertions_case_id_key" UNIQUE (case_id);

ALTER TABLE "security"."verification_assertions" ADD CONSTRAINT "verification_assertions_check" CHECK (((expires_at IS NULL) OR (expires_at > issued_at)));

ALTER TABLE "security"."verification_assertions" ADD CONSTRAINT "verification_assertions_check1" CHECK (((revoked_at IS NULL) OR (revoked_at >= issued_at)));

ALTER TABLE "security"."verification_assertions" ADD CONSTRAINT "verification_assertions_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."verification_cases" ADD CONSTRAINT "verification_cases_id_profile_id_verification_type_key" UNIQUE (id, profile_id, verification_type);

ALTER TABLE "security"."verification_cases" ADD CONSTRAINT "verification_cases_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."verification_cases" ADD CONSTRAINT "verification_cases_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'under_review'::text, 'approved'::text, 'rejected'::text, 'expired'::text, 'revoked'::text])));

ALTER TABLE "security"."verification_cases" ADD CONSTRAINT "verification_cases_verification_type_check" CHECK ((verification_type = ANY (ARRAY['phone'::text, 'photo'::text, 'identity'::text])));

ALTER TABLE "security"."verification_documents" ADD CONSTRAINT "verification_documents_bucket_id_check" CHECK ((bucket_id = 'verification-private'::text));

ALTER TABLE "security"."verification_documents" ADD CONSTRAINT "verification_documents_media_asset_id_key" UNIQUE (media_asset_id);

ALTER TABLE "security"."verification_documents" ADD CONSTRAINT "verification_documents_pkey" PRIMARY KEY (id);

ALTER TABLE "security"."verification_events" ADD CONSTRAINT "verification_events_pkey" PRIMARY KEY (id);

ALTER TABLE "billing"."entitlement_grants" ADD CONSTRAINT "entitlement_grants_entitlement_id_fkey" FOREIGN KEY (entitlement_id) REFERENCES billing.entitlement_definitions(id);

ALTER TABLE "billing"."entitlement_grants" ADD CONSTRAINT "entitlement_grants_membership_id_fkey" FOREIGN KEY (membership_id) REFERENCES billing.memberships(id);

ALTER TABLE "billing"."entitlement_usage" ADD CONSTRAINT "entitlement_usage_grant_id_fkey" FOREIGN KEY (grant_id) REFERENCES billing.entitlement_grants(id);

ALTER TABLE "billing"."invoices" ADD CONSTRAINT "invoices_order_id_fkey" FOREIGN KEY (order_id) REFERENCES billing.orders(id);

ALTER TABLE "billing"."memberships" ADD CONSTRAINT "memberships_order_id_fkey" FOREIGN KEY (order_id) REFERENCES billing.orders(id);

ALTER TABLE "billing"."memberships" ADD CONSTRAINT "memberships_plan_version_id_fkey" FOREIGN KEY (plan_version_id) REFERENCES billing.plan_versions(id);

ALTER TABLE "billing"."memberships" ADD CONSTRAINT "memberships_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL;

ALTER TABLE "billing"."orders" ADD CONSTRAINT "orders_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "billing"."orders" ADD CONSTRAINT "orders_plan_version_id_fkey" FOREIGN KEY (plan_version_id) REFERENCES billing.plan_versions(id);

ALTER TABLE "billing"."orders" ADD CONSTRAINT "orders_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL;

ALTER TABLE "billing"."payment_transactions" ADD CONSTRAINT "payment_transactions_order_id_fkey" FOREIGN KEY (order_id) REFERENCES billing.orders(id);

ALTER TABLE "billing"."plan_entitlements" ADD CONSTRAINT "plan_entitlements_entitlement_id_fkey" FOREIGN KEY (entitlement_id) REFERENCES billing.entitlement_definitions(id);

ALTER TABLE "billing"."plan_entitlements" ADD CONSTRAINT "plan_entitlements_plan_version_id_fkey" FOREIGN KEY (plan_version_id) REFERENCES billing.plan_versions(id);

ALTER TABLE "billing"."plan_versions" ADD CONSTRAINT "plan_versions_plan_id_fkey" FOREIGN KEY (plan_id) REFERENCES billing.membership_plans(id);

ALTER TABLE "billing"."refunds" ADD CONSTRAINT "refunds_payment_id_fkey" FOREIGN KEY (payment_id) REFERENCES billing.payment_transactions(id);

ALTER TABLE "catalog"."cities" ADD CONSTRAINT "cities_district_id_fkey" FOREIGN KEY (district_id) REFERENCES catalog.districts(id);

ALTER TABLE "catalog"."districts" ADD CONSTRAINT "districts_state_id_fkey" FOREIGN KEY (state_id) REFERENCES catalog.states(id);

ALTER TABLE "catalog"."states" ADD CONSTRAINT "states_country_id_fkey" FOREIGN KEY (country_id) REFERENCES catalog.countries(id);

ALTER TABLE "catalog"."subcommunities" ADD CONSTRAINT "subcommunities_community_id_fkey" FOREIGN KEY (community_id) REFERENCES catalog.communities(id);

ALTER TABLE "compliance"."audit_events" ADD CONSTRAINT "audit_events_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "compliance"."consent_records" ADD CONSTRAINT "consent_records_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "compliance"."consent_records" ADD CONSTRAINT "consent_records_policy_version_id_fkey" FOREIGN KEY (policy_version_id) REFERENCES compliance.policy_versions(id);

ALTER TABLE "compliance"."consent_records" ADD CONSTRAINT "consent_records_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "compliance"."deletion_jobs" ADD CONSTRAINT "deletion_jobs_request_id_fkey" FOREIGN KEY (request_id) REFERENCES compliance.privacy_requests(id);

ALTER TABLE "compliance"."privacy_requests" ADD CONSTRAINT "privacy_requests_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "compliance"."privacy_requests" ADD CONSTRAINT "privacy_requests_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL;

ALTER TABLE "identity"."accounts" ADD CONSTRAINT "accounts_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "identity"."profile_access_grants" ADD CONSTRAINT "profile_access_grants_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE CASCADE;

ALTER TABLE "identity"."profile_access_grants" ADD CONSTRAINT "profile_access_grants_consent_record_id_fkey" FOREIGN KEY (consent_record_id) REFERENCES compliance.consent_records(id);

ALTER TABLE "identity"."profile_access_grants" ADD CONSTRAINT "profile_access_grants_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."blocks" ADD CONSTRAINT "blocks_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."blocks" ADD CONSTRAINT "blocks_target_profile_id_fkey" FOREIGN KEY (target_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_interest_id_fkey" FOREIGN KEY (interest_id) REFERENCES matching.interests(id) ON DELETE SET NULL;

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_profile_a_id_fkey" FOREIGN KEY (profile_a_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."connections" ADD CONSTRAINT "connections_profile_b_id_fkey" FOREIGN KEY (profile_b_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."contact_access_grants" ADD CONSTRAINT "contact_access_grants_granted_by_account_id_fkey" FOREIGN KEY (granted_by_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "matching"."contact_access_grants" ADD CONSTRAINT "contact_access_grants_request_id_fkey" FOREIGN KEY (request_id) REFERENCES matching.contact_requests(id) ON DELETE CASCADE;

ALTER TABLE "matching"."contact_requests" ADD CONSTRAINT "contact_requests_requester_profile_id_fkey" FOREIGN KEY (requester_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."contact_requests" ADD CONSTRAINT "contact_requests_target_profile_id_fkey" FOREIGN KEY (target_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."interest_events" ADD CONSTRAINT "interest_events_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "matching"."interest_events" ADD CONSTRAINT "interest_events_interest_id_fkey" FOREIGN KEY (interest_id) REFERENCES matching.interests(id) ON DELETE CASCADE;

ALTER TABLE "matching"."interests" ADD CONSTRAINT "interests_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "matching"."interests" ADD CONSTRAINT "interests_recipient_profile_id_fkey" FOREIGN KEY (recipient_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."interests" ADD CONSTRAINT "interests_sender_profile_id_fkey" FOREIGN KEY (sender_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."recommendation_events" ADD CONSTRAINT "recommendation_events_candidate_profile_id_fkey" FOREIGN KEY (candidate_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."recommendation_events" ADD CONSTRAINT "recommendation_events_configuration_id_fkey" FOREIGN KEY (configuration_id) REFERENCES matching.ranking_configurations(id);

ALTER TABLE "matching"."recommendation_events" ADD CONSTRAINT "recommendation_events_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."recommendation_feedback" ADD CONSTRAINT "recommendation_feedback_candidate_profile_id_fkey" FOREIGN KEY (candidate_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."recommendation_feedback" ADD CONSTRAINT "recommendation_feedback_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."saved_searches" ADD CONSTRAINT "saved_searches_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."shortlists" ADD CONSTRAINT "shortlists_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matching"."shortlists" ADD CONSTRAINT "shortlists_target_profile_id_fkey" FOREIGN KEY (target_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "fk_profile_marital_status" FOREIGN KEY (marital_status) REFERENCES catalog.marital_statuses(code);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_community_id_fkey" FOREIGN KEY (community_id) REFERENCES catalog.communities(id);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_created_by_account_id_fkey" FOREIGN KEY (created_by_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_current_city_id_fkey" FOREIGN KEY (current_city_id) REFERENCES catalog.cities(id);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_mother_tongue_id_fkey" FOREIGN KEY (mother_tongue_id) REFERENCES catalog.languages(id);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_native_city_id_fkey" FOREIGN KEY (native_city_id) REFERENCES catalog.cities(id);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_subcommunity_id_community_id_fkey" FOREIGN KEY (subcommunity_id, community_id) REFERENCES catalog.subcommunities(id, community_id);

ALTER TABLE "matrimony"."matrimonial_profiles" ADD CONSTRAINT "matrimonial_profiles_subject_account_id_fkey" FOREIGN KEY (subject_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "matrimony"."partner_preferences" ADD CONSTRAINT "partner_preferences_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preference_rules" ADD CONSTRAINT "preference_rules_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_education_levels" ADD CONSTRAINT "preferred_education_levels_education_level_id_fkey" FOREIGN KEY (education_level_id) REFERENCES catalog.education_levels(id);

ALTER TABLE "matrimony"."preferred_education_levels" ADD CONSTRAINT "preferred_education_levels_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_languages" ADD CONSTRAINT "preferred_languages_language_id_fkey" FOREIGN KEY (language_id) REFERENCES catalog.languages(id);

ALTER TABLE "matrimony"."preferred_languages" ADD CONSTRAINT "preferred_languages_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_lifestyles" ADD CONSTRAINT "preferred_lifestyles_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_locations" ADD CONSTRAINT "preferred_locations_city_id_fkey" FOREIGN KEY (city_id) REFERENCES catalog.cities(id);

ALTER TABLE "matrimony"."preferred_locations" ADD CONSTRAINT "preferred_locations_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_marital_statuses" ADD CONSTRAINT "preferred_marital_statuses_marital_status_code_fkey" FOREIGN KEY (marital_status_code) REFERENCES catalog.marital_statuses(code);

ALTER TABLE "matrimony"."preferred_marital_statuses" ADD CONSTRAINT "preferred_marital_statuses_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_occupations" ADD CONSTRAINT "preferred_occupations_occupation_id_fkey" FOREIGN KEY (occupation_id) REFERENCES catalog.occupations(id);

ALTER TABLE "matrimony"."preferred_occupations" ADD CONSTRAINT "preferred_occupations_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_subcommunities" ADD CONSTRAINT "preferred_subcommunities_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.partner_preferences(profile_id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."preferred_subcommunities" ADD CONSTRAINT "preferred_subcommunities_subcommunity_id_fkey" FOREIGN KEY (subcommunity_id) REFERENCES catalog.subcommunities(id);

ALTER TABLE "matrimony"."profile_cultural_details" ADD CONSTRAINT "profile_cultural_details_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."profile_education" ADD CONSTRAINT "profile_education_education_level_id_fkey" FOREIGN KEY (education_level_id) REFERENCES catalog.education_levels(id);

ALTER TABLE "matrimony"."profile_education" ADD CONSTRAINT "profile_education_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."profile_employment" ADD CONSTRAINT "profile_employment_employment_type_id_fkey" FOREIGN KEY (employment_type_id) REFERENCES catalog.employment_types(id);

ALTER TABLE "matrimony"."profile_employment" ADD CONSTRAINT "profile_employment_income_band_id_fkey" FOREIGN KEY (income_band_id) REFERENCES catalog.income_bands(id);

ALTER TABLE "matrimony"."profile_employment" ADD CONSTRAINT "profile_employment_occupation_id_fkey" FOREIGN KEY (occupation_id) REFERENCES catalog.occupations(id);

ALTER TABLE "matrimony"."profile_employment" ADD CONSTRAINT "profile_employment_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."profile_employment" ADD CONSTRAINT "profile_employment_work_city_id_fkey" FOREIGN KEY (work_city_id) REFERENCES catalog.cities(id);

ALTER TABLE "matrimony"."profile_family" ADD CONSTRAINT "profile_family_family_city_id_fkey" FOREIGN KEY (family_city_id) REFERENCES catalog.cities(id);

ALTER TABLE "matrimony"."profile_family" ADD CONSTRAINT "profile_family_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."profile_languages" ADD CONSTRAINT "profile_languages_language_id_fkey" FOREIGN KEY (language_id) REFERENCES catalog.languages(id);

ALTER TABLE "matrimony"."profile_languages" ADD CONSTRAINT "profile_languages_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."profile_lifestyle" ADD CONSTRAINT "profile_lifestyle_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."profile_privacy_settings" ADD CONSTRAINT "profile_privacy_settings_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "matrimony"."profile_status_history" ADD CONSTRAINT "profile_status_history_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "matrimony"."profile_status_history" ADD CONSTRAINT "profile_status_history_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "media"."media_assets" ADD CONSTRAINT "media_assets_owner_account_id_fkey" FOREIGN KEY (owner_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "media"."media_moderation_events" ADD CONSTRAINT "media_moderation_events_media_asset_id_fkey" FOREIGN KEY (media_asset_id) REFERENCES media.media_assets(id) ON DELETE CASCADE;

ALTER TABLE "media"."media_moderation_events" ADD CONSTRAINT "media_moderation_events_reason_code_fkey" FOREIGN KEY (reason_code) REFERENCES security.moderation_reason_codes(code);

ALTER TABLE "media"."media_moderation_events" ADD CONSTRAINT "media_moderation_events_reviewer_account_id_fkey" FOREIGN KEY (reviewer_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "media"."media_variants" ADD CONSTRAINT "media_variants_media_asset_id_bucket_id_fkey" FOREIGN KEY (media_asset_id, bucket_id) REFERENCES media.media_assets(id, bucket_id) ON DELETE CASCADE;

ALTER TABLE "media"."photo_access_grants" ADD CONSTRAINT "photo_access_grants_granted_by_account_id_fkey" FOREIGN KEY (granted_by_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "media"."photo_access_grants" ADD CONSTRAINT "photo_access_grants_request_id_requester_profile_id_target_fkey" FOREIGN KEY (request_id, requester_profile_id, target_profile_id) REFERENCES media.photo_access_requests(id, requester_profile_id, target_profile_id) ON DELETE CASCADE;

ALTER TABLE "media"."photo_access_requests" ADD CONSTRAINT "photo_access_requests_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "media"."photo_access_requests" ADD CONSTRAINT "photo_access_requests_requester_profile_id_fkey" FOREIGN KEY (requester_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "media"."photo_access_requests" ADD CONSTRAINT "photo_access_requests_target_profile_id_fkey" FOREIGN KEY (target_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_media_asset_id_bucket_id_fkey" FOREIGN KEY (media_asset_id, bucket_id) REFERENCES media.media_assets(id, bucket_id);

ALTER TABLE "media"."profile_photos" ADD CONSTRAINT "profile_photos_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "messaging"."conversation_participants" ADD CONSTRAINT "conversation_participants_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES messaging.conversations(id) ON DELETE CASCADE;

ALTER TABLE "messaging"."conversation_participants" ADD CONSTRAINT "conversation_participants_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "messaging"."conversations" ADD CONSTRAINT "conversations_connection_id_fkey" FOREIGN KEY (connection_id) REFERENCES matching.connections(id) ON DELETE CASCADE;

ALTER TABLE "messaging"."messages" ADD CONSTRAINT "messages_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES messaging.conversations(id) ON DELETE CASCADE;

ALTER TABLE "messaging"."messages" ADD CONSTRAINT "messages_conversation_id_sender_profile_id_fkey" FOREIGN KEY (conversation_id, sender_profile_id) REFERENCES messaging.conversation_participants(conversation_id, profile_id);

ALTER TABLE "messaging"."messages" ADD CONSTRAINT "messages_sender_account_id_fkey" FOREIGN KEY (sender_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "messaging"."messages" ADD CONSTRAINT "messages_sender_profile_id_fkey" FOREIGN KEY (sender_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "notification"."device_registrations" ADD CONSTRAINT "device_registrations_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE CASCADE;

ALTER TABLE "notification"."notification_outbox" ADD CONSTRAINT "notification_outbox_notification_id_fkey" FOREIGN KEY (notification_id) REFERENCES notification.notifications(id) ON DELETE CASCADE;

ALTER TABLE "notification"."notification_preferences" ADD CONSTRAINT "notification_preferences_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE CASCADE;

ALTER TABLE "notification"."notifications" ADD CONSTRAINT "notifications_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE CASCADE;

ALTER TABLE "operations"."curated_shortlist_items" ADD CONSTRAINT "curated_shortlist_items_candidate_profile_id_fkey" FOREIGN KEY (candidate_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "operations"."curated_shortlist_items" ADD CONSTRAINT "curated_shortlist_items_shortlist_id_fkey" FOREIGN KEY (shortlist_id) REFERENCES operations.curated_shortlists(id) ON DELETE CASCADE;

ALTER TABLE "operations"."curated_shortlists" ADD CONSTRAINT "curated_shortlists_assignment_id_fkey" FOREIGN KEY (assignment_id) REFERENCES operations.matchmaker_assignments(id) ON DELETE CASCADE;

ALTER TABLE "operations"."follow_up_tasks" ADD CONSTRAINT "follow_up_tasks_assigned_to_account_id_fkey" FOREIGN KEY (assigned_to_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."follow_up_tasks" ADD CONSTRAINT "follow_up_tasks_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES operations.leads(id) ON DELETE CASCADE;

ALTER TABLE "operations"."import_batches" ADD CONSTRAINT "import_batches_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."import_records" ADD CONSTRAINT "import_records_batch_id_fkey" FOREIGN KEY (batch_id) REFERENCES operations.import_batches(id) ON DELETE CASCADE;

ALTER TABLE "operations"."import_records" ADD CONSTRAINT "import_records_claimed_profile_id_fkey" FOREIGN KEY (claimed_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL;

ALTER TABLE "operations"."lead_activities" ADD CONSTRAINT "lead_activities_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."lead_activities" ADD CONSTRAINT "lead_activities_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES operations.leads(id) ON DELETE CASCADE;

ALTER TABLE "operations"."leads" ADD CONSTRAINT "leads_assigned_to_account_id_fkey" FOREIGN KEY (assigned_to_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."leads" ADD CONSTRAINT "leads_converted_account_id_fkey" FOREIGN KEY (converted_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."matchmaker_assignments" ADD CONSTRAINT "matchmaker_assignments_matchmaker_account_id_fkey" FOREIGN KEY (matchmaker_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."matchmaker_assignments" ADD CONSTRAINT "matchmaker_assignments_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "operations"."support_internal_notes" ADD CONSTRAINT "support_internal_notes_author_account_id_fkey" FOREIGN KEY (author_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."support_internal_notes" ADD CONSTRAINT "support_internal_notes_ticket_id_fkey" FOREIGN KEY (ticket_id) REFERENCES operations.support_tickets(id) ON DELETE CASCADE;

ALTER TABLE "operations"."support_messages" ADD CONSTRAINT "support_messages_author_account_id_fkey" FOREIGN KEY (author_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."support_messages" ADD CONSTRAINT "support_messages_ticket_id_fkey" FOREIGN KEY (ticket_id) REFERENCES operations.support_tickets(id) ON DELETE CASCADE;

ALTER TABLE "operations"."support_tickets" ADD CONSTRAINT "support_tickets_assigned_to_account_id_fkey" FOREIGN KEY (assigned_to_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "operations"."support_tickets" ADD CONSTRAINT "support_tickets_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL;

ALTER TABLE "operations"."support_tickets" ADD CONSTRAINT "support_tickets_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "security"."appeals" ADD CONSTRAINT "appeals_action_id_fkey" FOREIGN KEY (action_id) REFERENCES security.enforcement_actions(id);

ALTER TABLE "security"."appeals" ADD CONSTRAINT "appeals_requester_account_id_fkey" FOREIGN KEY (requester_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "security"."enforcement_actions" ADD CONSTRAINT "enforcement_actions_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "security"."enforcement_actions" ADD CONSTRAINT "enforcement_actions_case_id_fkey" FOREIGN KEY (case_id) REFERENCES security.moderation_cases(id);

ALTER TABLE "security"."enforcement_actions" ADD CONSTRAINT "enforcement_actions_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL;

ALTER TABLE "security"."moderation_cases" ADD CONSTRAINT "moderation_cases_assigned_to_account_id_fkey" FOREIGN KEY (assigned_to_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "security"."moderation_cases" ADD CONSTRAINT "moderation_cases_report_id_fkey" FOREIGN KEY (report_id) REFERENCES security.reports(id);

ALTER TABLE "security"."reports" ADD CONSTRAINT "reports_reporter_account_id_fkey" FOREIGN KEY (reporter_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "security"."reports" ADD CONSTRAINT "reports_target_profile_id_fkey" FOREIGN KEY (target_profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL;

ALTER TABLE "security"."role_assignments" ADD CONSTRAINT "role_assignments_account_id_fkey" FOREIGN KEY (account_id) REFERENCES identity.accounts(id) ON DELETE CASCADE;

ALTER TABLE "security"."role_assignments" ADD CONSTRAINT "role_assignments_role_id_fkey" FOREIGN KEY (role_id) REFERENCES security.roles(id);

ALTER TABLE "security"."role_permissions" ADD CONSTRAINT "role_permissions_permission_id_fkey" FOREIGN KEY (permission_id) REFERENCES security.permissions(id) ON DELETE CASCADE;

ALTER TABLE "security"."role_permissions" ADD CONSTRAINT "role_permissions_role_id_fkey" FOREIGN KEY (role_id) REFERENCES security.roles(id) ON DELETE CASCADE;

ALTER TABLE "security"."verification_assertions" ADD CONSTRAINT "verification_assertions_case_id_profile_id_verification_ty_fkey" FOREIGN KEY (case_id, profile_id, verification_type) REFERENCES security.verification_cases(id, profile_id, verification_type) ON DELETE CASCADE;

ALTER TABLE "security"."verification_cases" ADD CONSTRAINT "verification_cases_assigned_reviewer_id_fkey" FOREIGN KEY (assigned_reviewer_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "security"."verification_cases" ADD CONSTRAINT "verification_cases_decision_reason_code_fkey" FOREIGN KEY (decision_reason_code) REFERENCES security.moderation_reason_codes(code);

ALTER TABLE "security"."verification_cases" ADD CONSTRAINT "verification_cases_profile_id_fkey" FOREIGN KEY (profile_id) REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE;

ALTER TABLE "security"."verification_documents" ADD CONSTRAINT "verification_documents_case_id_fkey" FOREIGN KEY (case_id) REFERENCES security.verification_cases(id) ON DELETE CASCADE;

ALTER TABLE "security"."verification_documents" ADD CONSTRAINT "verification_documents_media_asset_id_bucket_id_fkey" FOREIGN KEY (media_asset_id, bucket_id) REFERENCES media.media_assets(id, bucket_id);

ALTER TABLE "security"."verification_events" ADD CONSTRAINT "verification_events_actor_account_id_fkey" FOREIGN KEY (actor_account_id) REFERENCES identity.accounts(id) ON DELETE SET NULL;

ALTER TABLE "security"."verification_events" ADD CONSTRAINT "verification_events_case_id_fkey" FOREIGN KEY (case_id) REFERENCES security.verification_cases(id) ON DELETE CASCADE;

ALTER TABLE "security"."verification_events" ADD CONSTRAINT "verification_events_reason_code_fkey" FOREIGN KEY (reason_code) REFERENCES security.moderation_reason_codes(code);

CREATE UNIQUE INDEX uq_active_profile_grant ON identity.profile_access_grants USING btree (profile_id, account_id) WHERE (revoked_at IS NULL);

CREATE INDEX idx_interests_inbox ON matching.interests USING btree (recipient_profile_id, status, created_at DESC);

CREATE UNIQUE INDEX uq_pending_interest_pair ON matching.interests USING btree (LEAST(sender_profile_id, recipient_profile_id), GREATEST(sender_profile_id, recipient_profile_id)) WHERE (status = 'pending'::text);

CREATE INDEX idx_profiles_discovery ON matrimony.matrimonial_profiles USING btree (status, community_id, current_city_id, published_at);

CREATE UNIQUE INDEX uq_primary_education ON matrimony.profile_education USING btree (profile_id) WHERE is_primary;

CREATE INDEX idx_employment_profile ON matrimony.profile_employment USING btree (profile_id);

CREATE UNIQUE INDEX uq_pending_photo_request ON media.photo_access_requests USING btree (requester_profile_id, target_profile_id) WHERE (status = 'pending'::text);

CREATE UNIQUE INDEX uq_primary_approved_photo ON media.profile_photos USING btree (profile_id) WHERE (is_primary AND (status = 'approved'::text));

CREATE INDEX idx_messages_cursor ON messaging.messages USING btree (conversation_id, created_at DESC, id DESC);

CREATE INDEX idx_outbox_queue ON notification.notification_outbox USING btree (status, next_attempt_at);

CREATE INDEX idx_notifications_account ON notification.notifications USING btree (account_id, created_at DESC);

CREATE INDEX idx_support_queue ON operations.support_tickets USING btree (status, created_at);

CREATE UNIQUE INDEX uq_active_role ON security.role_assignments USING btree (account_id, role_id) WHERE (revoked_at IS NULL);

CREATE INDEX idx_verification_queue ON security.verification_cases USING btree (status, submitted_at);

CREATE OR REPLACE FUNCTION internal.sm_active_account()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ SELECT EXISTS (SELECT 1 FROM identity.accounts a WHERE a.id = auth.uid() AND a.status = 'active') $function$;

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

CREATE OR REPLACE FUNCTION internal.sm_owns_profile(p_profile uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ SELECT internal.sm_active_account() AND EXISTS (SELECT 1 FROM matrimony.matrimonial_profiles p WHERE p.id = p_profile AND p.subject_account_id = auth.uid()) $function$;

CREATE OR REPLACE FUNCTION internal.sm_pair_guard(a uuid, b uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
IF a IS NULL OR b IS NULL OR a=b THEN RAISE EXCEPTION 'Invalid pair'; END IF;
PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(least(a,b)::text||greatest(a,b)::text,0));
IF NOT EXISTS(SELECT 1 FROM matrimony.matrimonial_profiles x JOIN matrimony.matrimonial_profiles y ON y.id=b JOIN identity.accounts ax ON ax.id=x.subject_account_id JOIN identity.accounts ay ON ay.id=y.subject_account_id WHERE x.id=a AND x.status='active' AND y.status='active' AND ax.status='active' AND ay.status='active' AND x.community_id=y.community_id AND x.subject_account_id<>y.subject_account_id AND x.date_of_birth<=current_date-interval '18 years' AND y.date_of_birth<=current_date-interval '18 years') OR EXISTS(SELECT 1 FROM matching.blocks WHERE (profile_id=a AND target_profile_id=b) OR (profile_id=b AND target_profile_id=a)) THEN RAISE EXCEPTION 'Pair unavailable' USING ERRCODE='42501'; END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION internal.sync_account()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ BEGIN
 INSERT INTO identity.accounts(id) VALUES (NEW.id) ON CONFLICT (id) DO NOTHING;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION public.sm_block_profile(p_profile uuid, p_target uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_target IS NULL OR p_target=p_profile THEN RAISE EXCEPTION 'Invalid target'; END IF;
PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(least(p_profile,p_target)::text||greatest(p_profile,p_target)::text,0));
INSERT INTO matching.blocks(profile_id,target_profile_id) VALUES(p_profile,p_target) ON CONFLICT DO NOTHING;
UPDATE matching.interests SET status='withdrawn',responded_at=now() WHERE status='pending' AND ((sender_profile_id=p_profile AND recipient_profile_id=p_target) OR (sender_profile_id=p_target AND recipient_profile_id=p_profile));
UPDATE matching.connections SET status='restricted' WHERE profile_a_id=least(p_profile,p_target) AND profile_b_id=greatest(p_profile,p_target);
UPDATE messaging.conversations SET status='restricted' WHERE connection_id IN (SELECT id FROM matching.connections WHERE profile_a_id=least(p_profile,p_target) AND profile_b_id=greatest(p_profile,p_target));
UPDATE media.photo_access_grants SET revoked_at=now() WHERE revoked_at IS NULL AND ((requester_profile_id=p_profile AND target_profile_id=p_target) OR (requester_profile_id=p_target AND target_profile_id=p_profile));
UPDATE matching.contact_access_grants SET revoked_at=now() WHERE revoked_at IS NULL AND request_id IN (SELECT id FROM matching.contact_requests WHERE (requester_profile_id=p_profile AND target_profile_id=p_target) OR (requester_profile_id=p_target AND target_profile_id=p_profile)); END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_create_self_profile(p_display_name text, p_birth_date date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_id uuid; v_community uuid;
BEGIN
 PERFORM 1 FROM identity.accounts WHERE id=auth.uid() AND status='active' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 IF p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 100 OR p_birth_date IS NULL OR p_birth_date < DATE '1900-01-01' OR p_birth_date > (current_date - interval '18 years')::date THEN RAISE EXCEPTION 'Invalid adult profile details' USING ERRCODE='22023'; END IF;
 SELECT id INTO v_id FROM matrimony.matrimonial_profiles WHERE subject_account_id=auth.uid() ORDER BY created_at,id LIMIT 1;
 IF FOUND THEN RAISE EXCEPTION 'Self profile already exists' USING ERRCODE='23505'; END IF;
 SELECT id INTO STRICT v_community FROM catalog.communities WHERE code='lingayat' AND is_active;
 INSERT INTO matrimony.matrimonial_profiles(created_by_account_id,subject_account_id,display_name,date_of_birth,community_id) VALUES(auth.uid(),auth.uid(),btrim(p_display_name),p_birth_date,v_community) RETURNING id INTO v_id;
 INSERT INTO matrimony.profile_privacy_settings(profile_id) VALUES(v_id);
 INSERT INTO matrimony.partner_preferences(profile_id) VALUES(v_id);
 INSERT INTO identity.profile_access_grants(profile_id,account_id,relationship_type,access_role) VALUES(v_id,auth.uid(),'self','subject');
 INSERT INTO compliance.audit_events(actor_account_id,action_code,resource_type,resource_id) VALUES(auth.uid(),'profile_created','profile',v_id);
 RETURN v_id;
END; $function$;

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

CREATE OR REPLACE FUNCTION public.sm_mark_notification_read(p_notification uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 UPDATE notification.notifications SET read_at=coalesce(read_at,now()) WHERE id=p_notification AND account_id=auth.uid();
 RETURN FOUND;
END; $function$;

CREATE OR REPLACE FUNCTION public.sm_my_account()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 RETURN (SELECT jsonb_build_object('id',a.id,'display_name',a.display_name,'preferred_locale',a.preferred_locale,'status',a.status) FROM identity.accounts a WHERE a.id=auth.uid());
END; $function$;

CREATE OR REPLACE FUNCTION public.sm_my_interests(p_profile uuid)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT to_jsonb(i)-'actor_account_id'-'idempotency_key' FROM matching.interests i WHERE (sender_profile_id=p_profile OR recipient_profile_id=p_profile) ORDER BY created_at DESC LIMIT 100; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_my_memberships(p_profile uuid)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT to_jsonb(m) FROM billing.memberships m WHERE m.profile_id=p_profile ORDER BY m.created_at DESC; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_my_profiles()
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT to_jsonb(p) FROM matrimony.matrimonial_profiles p WHERE p.subject_account_id=auth.uid() ORDER BY p.created_at,p.id;
END; $function$;

CREATE OR REPLACE FUNCTION public.sm_my_verification(p_profile uuid)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT jsonb_build_object('id',v.id,'type',v.verification_type,'status',v.status,'submitted_at',v.submitted_at) FROM security.verification_cases v WHERE v.profile_id=p_profile ORDER BY v.submitted_at DESC; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_notifications(p_limit integer DEFAULT 30)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; RETURN QUERY SELECT to_jsonb(n) FROM notification.notifications n WHERE n.account_id=auth.uid() ORDER BY n.created_at DESC,n.id LIMIT greatest(1,least(coalesce(p_limit,30),100)); END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_open_support_ticket(p_subject text, p_category text, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v uuid; BEGIN IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_subject IS NULL OR length(btrim(p_subject)) NOT BETWEEN 1 AND 200 OR p_category IS NULL OR length(p_category) NOT BETWEEN 1 AND 80 OR p_body IS NULL OR length(btrim(p_body)) NOT BETWEEN 1 AND 4000 THEN RAISE EXCEPTION 'Invalid ticket'; END IF; INSERT INTO operations.support_tickets(requester_account_id,subject,category) VALUES(auth.uid(),btrim(p_subject),p_category) RETURNING id INTO v; INSERT INTO operations.support_messages(ticket_id,author_account_id,body) VALUES(v,auth.uid(),p_body); RETURN v; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_read_messages(p_profile uuid, p_chat uuid, p_before timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN PERFORM internal.sm_chat_guard(p_profile,p_chat); RETURN QUERY SELECT jsonb_build_object('id',m.id,'sender_profile_id',m.sender_profile_id,'body',m.body,'created_at',m.created_at) FROM messaging.messages m WHERE conversation_id=p_chat AND deleted_at IS NULL AND (p_before IS NULL OR created_at<p_before) ORDER BY created_at DESC,id DESC LIMIT 50; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_record_onboarding_consent(p_profile uuid, p_policy uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v uuid; v_type text;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM matrimony.matrimonial_profiles WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable' USING ERRCODE='42501'; END IF;
 SELECT policy_type INTO v_type FROM compliance.policy_versions WHERE id=p_policy AND effective_at<=now() AND policy_type IN ('privacy','terms');
 IF NOT FOUND THEN RAISE EXCEPTION 'Invalid policy version' USING ERRCODE='22023'; END IF;
 IF EXISTS(SELECT 1 FROM compliance.policy_versions newer JOIN compliance.policy_versions chosen ON chosen.id=p_policy WHERE newer.policy_type=v_type AND newer.effective_at<=now() AND newer.effective_at>chosen.effective_at) THEN RAISE EXCEPTION 'Outdated policy version' USING ERRCODE='22023'; END IF;
 SELECT id INTO v FROM compliance.consent_records WHERE account_id=auth.uid() AND profile_id=p_profile AND policy_version_id=p_policy AND purpose_code=v_type AND withdrawn_at IS NULL LIMIT 1;
 IF FOUND THEN RETURN v; END IF;
 INSERT INTO compliance.consent_records(account_id,profile_id,policy_version_id,purpose_code) VALUES(auth.uid(),p_profile,p_policy,v_type) RETURNING id INTO v;
 INSERT INTO compliance.audit_events(actor_account_id,action_code,resource_type,resource_id) VALUES(auth.uid(),'consent_recorded','consent',v);
 RETURN v;
END; $function$;

CREATE OR REPLACE FUNCTION public.sm_report_profile(p_profile uuid, p_target uuid, p_category text, p_description text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_target IS NULL OR p_target=p_profile OR p_category IS NULL OR length(btrim(p_category)) NOT BETWEEN 1 AND 80 OR length(p_description)>2000 THEN RAISE EXCEPTION 'Invalid report'; END IF; INSERT INTO security.reports(reporter_account_id,target_profile_id,category,description) VALUES(auth.uid(),p_target,btrim(p_category),p_description) RETURNING id INTO v; RETURN v; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_request_privacy(p_profile uuid, p_type text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; IF p_type IS NULL OR p_type NOT IN ('access','correction','deletion') THEN RAISE EXCEPTION 'Invalid request'; END IF; INSERT INTO compliance.privacy_requests(account_id,profile_id,request_type) VALUES(auth.uid(),p_profile,p_type) RETURNING id INTO v; RETURN v; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_respond_interest(p_profile uuid, p_interest uuid, p_accept boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE r matching.interests%ROWTYPE; c uuid; chat uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
SELECT * INTO r FROM matching.interests WHERE id=p_interest AND recipient_profile_id=p_profile;
IF NOT FOUND OR p_accept IS NULL THEN RAISE EXCEPTION 'Invalid interest'; END IF;
PERFORM internal.sm_pair_guard(p_profile,r.sender_profile_id);
UPDATE matching.interests SET status=CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END,responded_at=now() WHERE id=p_interest AND status='pending' AND (expires_at IS NULL OR expires_at>now());
IF NOT FOUND THEN RAISE EXCEPTION 'Interest unavailable'; END IF;
INSERT INTO matching.interest_events(interest_id,actor_account_id,event_code) VALUES(p_interest,auth.uid(),CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END);
IF NOT p_accept THEN RETURN NULL; END IF;
INSERT INTO matching.connections(profile_a_id,profile_b_id,interest_id) VALUES(least(p_profile,r.sender_profile_id),greatest(p_profile,r.sender_profile_id),p_interest) RETURNING id INTO c;
INSERT INTO messaging.conversations(connection_id) VALUES(c) RETURNING id INTO chat;
INSERT INTO messaging.conversation_participants(conversation_id,profile_id) VALUES(chat,p_profile),(chat,r.sender_profile_id); RETURN chat; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_revoke_family_access(p_profile uuid, p_grant uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF; UPDATE identity.profile_access_grants SET revoked_at=now() WHERE id=p_grant AND profile_id=p_profile AND account_id<>auth.uid() AND revoked_at IS NULL; RETURN FOUND; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_send_interest(p_profile uuid, p_target uuid, p_key uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v uuid; BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
PERFORM internal.sm_pair_guard(p_profile,p_target);
SELECT id INTO v FROM matching.interests WHERE actor_account_id=auth.uid() AND idempotency_key=p_key AND sender_profile_id=p_profile AND recipient_profile_id=p_target;
IF FOUND THEN RETURN v; END IF;
IF NOT EXISTS(SELECT 1 FROM matrimony.profile_privacy_settings WHERE profile_id=p_target AND discoverable) OR EXISTS(SELECT 1 FROM matching.connections WHERE profile_a_id=least(p_profile,p_target) AND profile_b_id=greatest(p_profile,p_target)) THEN RAISE EXCEPTION 'Target unavailable'; END IF;
INSERT INTO matching.interests(sender_profile_id,recipient_profile_id,actor_account_id,idempotency_key) VALUES(p_profile,p_target,auth.uid(),p_key) RETURNING id INTO v;
INSERT INTO matching.interest_events(interest_id,actor_account_id,event_code) VALUES(v,auth.uid(),'sent'); RETURN v; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_send_message(p_profile uuid, p_chat uuid, p_key uuid, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v uuid; BEGIN PERFORM internal.sm_chat_guard(p_profile,p_chat); IF p_body IS NULL OR length(btrim(p_body)) NOT BETWEEN 1 AND 4000 THEN RAISE EXCEPTION 'Invalid message'; END IF;
INSERT INTO messaging.messages(conversation_id,sender_profile_id,sender_account_id,client_message_id,body) VALUES(p_chat,p_profile,auth.uid(),p_key,btrim(p_body)) ON CONFLICT(conversation_id,sender_profile_id,client_message_id) DO NOTHING RETURNING id INTO v;
IF v IS NULL THEN SELECT id INTO v FROM messaging.messages WHERE conversation_id=p_chat AND sender_profile_id=p_profile AND client_message_id=p_key; ELSE UPDATE messaging.conversations SET last_message_at=now() WHERE id=p_chat; END IF; RETURN v; END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_submit_profile(p_profile uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
UPDATE matrimony.matrimonial_profiles p SET status='submitted',version=version+1,updated_at=now() WHERE p.id=p_profile AND p.status IN ('draft','correction_required') AND p.gender_code IS NOT NULL AND p.marital_status IS NOT NULL AND p.current_city_id IS NOT NULL AND p.mother_tongue_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM (VALUES ('privacy'),('terms')) t(kind) WHERE NOT EXISTS (SELECT 1 FROM compliance.consent_records c JOIN compliance.policy_versions v ON v.id=c.policy_version_id WHERE c.profile_id=p.id AND c.account_id=auth.uid() AND c.withdrawn_at IS NULL AND c.purpose_code=t.kind AND v.policy_type=t.kind AND v.effective_at<=now() AND NOT EXISTS (SELECT 1 FROM compliance.policy_versions newer WHERE newer.policy_type=v.policy_type AND newer.effective_at<=now() AND newer.effective_at>v.effective_at)));
IF NOT FOUND THEN RAISE EXCEPTION 'Incomplete profile or consent'; END IF;
INSERT INTO compliance.audit_events(actor_account_id,action_code,resource_type,resource_id) VALUES(auth.uid(),'profile_submitted','profile',p_profile); END;
$function$;

CREATE OR REPLACE FUNCTION public.sm_update_account(p_display_name text, p_locale text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
 IF NOT internal.sm_active_account() THEN RAISE EXCEPTION 'Active account required' USING ERRCODE='42501'; END IF;
 IF p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 100 OR p_locale IS NULL OR p_locale NOT IN ('en','mr','kn') THEN RAISE EXCEPTION 'Invalid account details' USING ERRCODE='22023'; END IF;
 UPDATE identity.accounts SET display_name=btrim(p_display_name),preferred_locale=p_locale,updated_at=now() WHERE id=auth.uid() AND status='active';
END; $function$;

CREATE OR REPLACE FUNCTION public.sm_update_age_preferences(p_profile uuid, p_version integer, p_min integer, p_max integer, p_mode text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v integer;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 IF p_mode IS NULL OR p_mode NOT IN ('strict','flexible','any') OR (p_min IS NOT NULL AND p_min NOT BETWEEN 18 AND 120) OR (p_max IS NOT NULL AND p_max NOT BETWEEN 18 AND 120) OR p_min>p_max OR (p_mode='strict' AND (p_min IS NULL OR p_max IS NULL)) THEN RAISE EXCEPTION 'Invalid age preferences' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM matrimony.matrimonial_profiles WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required','active','paused') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable' USING ERRCODE='42501'; END IF;
 UPDATE matrimony.partner_preferences SET minimum_age=p_min,maximum_age=p_max,age_mode=p_mode,version=version+1,updated_at=now() WHERE profile_id=p_profile AND version=p_version RETURNING version INTO v;
 IF NOT FOUND THEN RAISE EXCEPTION 'Preference version conflict' USING ERRCODE='40001'; END IF;
 RETURN v;
END; $function$;

CREATE OR REPLACE FUNCTION public.sm_update_draft_basics(p_profile uuid, p_version integer, p_gender text, p_marital text, p_language uuid, p_city uuid, p_height integer)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v integer;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 IF p_gender IS NULL OR p_gender NOT IN ('male','female') OR p_marital IS NULL OR p_marital NOT IN ('never_married','divorced','widowed','separated') OR p_language IS NULL OR p_city IS NULL OR (p_height IS NOT NULL AND p_height NOT BETWEEN 50 AND 300) THEN RAISE EXCEPTION 'Invalid basics' USING ERRCODE='22023'; END IF;
 UPDATE matrimony.matrimonial_profiles SET gender_code=p_gender,marital_status=p_marital,mother_tongue_id=p_language,current_city_id=p_city,height_cm=p_height,version=version+1,updated_at=now() WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required') AND version=p_version RETURNING version INTO v;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE='40001'; END IF;
 RETURN v;
END; $function$;

CREATE OR REPLACE FUNCTION public.sm_update_draft_intro(p_profile uuid, p_version integer, p_display_name text, p_about text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_version integer;
BEGIN
 IF NOT internal.sm_owns_profile(p_profile) THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 IF p_display_name IS NULL OR length(btrim(p_display_name)) NOT BETWEEN 1 AND 100 OR length(coalesce(p_about,''))>2000 THEN RAISE EXCEPTION 'Invalid profile details' USING ERRCODE='22023'; END IF;
 UPDATE matrimony.matrimonial_profiles SET display_name=btrim(p_display_name),about_me=p_about,version=version+1,updated_at=now() WHERE id=p_profile AND subject_account_id=auth.uid() AND status IN ('draft','correction_required') AND version=p_version RETURNING version INTO v_version;
 IF NOT FOUND THEN RAISE EXCEPTION 'Profile not editable or version conflict' USING ERRCODE='40001'; END IF;
 RETURN v_version;
END; $function$;

REVOKE ALL ON FUNCTION internal.sm_active_account() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION internal.sm_chat_guard(p_profile uuid, p_chat uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION internal.sm_owns_profile(p_profile uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION internal.sm_pair_guard(a uuid, b uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION internal.sync_account() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_block_profile(p_profile uuid, p_target uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_create_self_profile(p_display_name text, p_birth_date date) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_discover(p_profile uuid, p_limit integer) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_mark_notification_read(p_notification uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_my_account() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_my_interests(p_profile uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_my_memberships(p_profile uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_my_profiles() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_my_verification(p_profile uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_notifications(p_limit integer) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_open_support_ticket(p_subject text, p_category text, p_body text) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_read_messages(p_profile uuid, p_chat uuid, p_before timestamp with time zone) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_record_onboarding_consent(p_profile uuid, p_policy uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_report_profile(p_profile uuid, p_target uuid, p_category text, p_description text) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_request_privacy(p_profile uuid, p_type text) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_respond_interest(p_profile uuid, p_interest uuid, p_accept boolean) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_revoke_family_access(p_profile uuid, p_grant uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_send_interest(p_profile uuid, p_target uuid, p_key uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_send_message(p_profile uuid, p_chat uuid, p_key uuid, p_body text) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_submit_profile(p_profile uuid) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_update_account(p_display_name text, p_locale text) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_update_age_preferences(p_profile uuid, p_version integer, p_min integer, p_max integer, p_mode text) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_update_draft_basics(p_profile uuid, p_version integer, p_gender text, p_marital text, p_language uuid, p_city uuid, p_height integer) FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.sm_update_draft_intro(p_profile uuid, p_version integer, p_display_name text, p_about text) FROM PUBLIC, anon, authenticated;

CREATE POLICY "sm_member_read" ON "catalog"."cities" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."communities" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."countries" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."districts" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."education_levels" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."employment_types" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."income_bands" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."languages" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."marital_statuses" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."occupations" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."states" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "catalog"."subcommunities" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_active_account());

CREATE POLICY "sm_member_read" ON "compliance"."consent_records" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((internal.sm_active_account() AND (account_id = auth.uid())));

CREATE POLICY "sm_member_read" ON "compliance"."privacy_requests" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((internal.sm_active_account() AND (account_id = auth.uid())));

CREATE POLICY "sm_member_read" ON "identity"."accounts" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((id = auth.uid()));

CREATE POLICY "sm_member_read" ON "matrimony"."matrimonial_profiles" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(id));

CREATE POLICY "sm_member_read" ON "matrimony"."partner_preferences" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preference_rules" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preferred_education_levels" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preferred_languages" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preferred_lifestyles" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preferred_locations" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preferred_marital_statuses" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preferred_occupations" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."preferred_subcommunities" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_cultural_details" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_education" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_employment" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_family" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_languages" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_lifestyle" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_privacy_settings" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "matrimony"."profile_status_history" AS PERMISSIVE FOR SELECT TO "authenticated" USING (internal.sm_owns_profile(profile_id));

CREATE POLICY "sm_member_read" ON "notification"."notification_preferences" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((internal.sm_active_account() AND (account_id = auth.uid())));

CREATE POLICY "sm_member_read" ON "notification"."notifications" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((internal.sm_active_account() AND (account_id = auth.uid())));

CREATE POLICY "sm_member_read" ON "operations"."support_tickets" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((internal.sm_active_account() AND (requester_account_id = auth.uid())));

CREATE POLICY "sm_private_bucket_guard" ON "storage"."objects" AS RESTRICTIVE FOR ALL TO "anon", "authenticated" USING ((bucket_id <> ALL (ARRAY['profile-media'::text, 'verification-private'::text]))) WITH CHECK ((bucket_id <> ALL (ARRAY['profile-media'::text, 'verification-private'::text])));

GRANT SELECT ON TABLE "catalog"."cities" TO authenticated;

GRANT SELECT ON TABLE "catalog"."communities" TO authenticated;

GRANT SELECT ON TABLE "catalog"."countries" TO authenticated;

GRANT SELECT ON TABLE "catalog"."districts" TO authenticated;

GRANT SELECT ON TABLE "catalog"."education_levels" TO authenticated;

GRANT SELECT ON TABLE "catalog"."employment_types" TO authenticated;

GRANT SELECT ON TABLE "catalog"."income_bands" TO authenticated;

GRANT SELECT ON TABLE "catalog"."languages" TO authenticated;

GRANT SELECT ON TABLE "catalog"."marital_statuses" TO authenticated;

GRANT SELECT ON TABLE "catalog"."occupations" TO authenticated;

GRANT SELECT ON TABLE "catalog"."states" TO authenticated;

GRANT SELECT ON TABLE "catalog"."subcommunities" TO authenticated;

GRANT SELECT ON TABLE "compliance"."consent_records" TO authenticated;

GRANT SELECT ON TABLE "compliance"."privacy_requests" TO authenticated;

GRANT SELECT ON TABLE "identity"."accounts" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."matrimonial_profiles" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."partner_preferences" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preference_rules" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preferred_education_levels" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preferred_languages" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preferred_lifestyles" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preferred_locations" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preferred_marital_statuses" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preferred_occupations" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."preferred_subcommunities" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_cultural_details" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_education" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_employment" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_family" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_languages" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_lifestyle" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_privacy_settings" TO authenticated;

GRANT SELECT ON TABLE "matrimony"."profile_status_history" TO authenticated;

GRANT SELECT ON TABLE "notification"."notification_preferences" TO authenticated;

GRANT SELECT ON TABLE "notification"."notifications" TO authenticated;

GRANT SELECT ON TABLE "operations"."support_tickets" TO authenticated;

GRANT EXECUTE ON FUNCTION internal.sm_active_account() TO authenticated;

GRANT EXECUTE ON FUNCTION internal.sm_owns_profile(p_profile uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_block_profile(p_profile uuid, p_target uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_create_self_profile(p_display_name text, p_birth_date date) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_discover(p_profile uuid, p_limit integer) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_mark_notification_read(p_notification uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_my_account() TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_my_interests(p_profile uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_my_memberships(p_profile uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_my_profiles() TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_my_verification(p_profile uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_notifications(p_limit integer) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_open_support_ticket(p_subject text, p_category text, p_body text) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_read_messages(p_profile uuid, p_chat uuid, p_before timestamp with time zone) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_record_onboarding_consent(p_profile uuid, p_policy uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_report_profile(p_profile uuid, p_target uuid, p_category text, p_description text) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_request_privacy(p_profile uuid, p_type text) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_respond_interest(p_profile uuid, p_interest uuid, p_accept boolean) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_revoke_family_access(p_profile uuid, p_grant uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_send_interest(p_profile uuid, p_target uuid, p_key uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_send_message(p_profile uuid, p_chat uuid, p_key uuid, p_body text) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_submit_profile(p_profile uuid) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_update_account(p_display_name text, p_locale text) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_update_age_preferences(p_profile uuid, p_version integer, p_min integer, p_max integer, p_mode text) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_update_draft_basics(p_profile uuid, p_version integer, p_gender text, p_marital text, p_language uuid, p_city uuid, p_height integer) TO authenticated;

GRANT EXECUTE ON FUNCTION public.sm_update_draft_intro(p_profile uuid, p_version integer, p_display_name text, p_about text) TO authenticated;

GRANT USAGE ON SCHEMA "catalog" TO authenticated;

GRANT USAGE ON SCHEMA "compliance" TO authenticated;

GRANT USAGE ON SCHEMA "identity" TO authenticated;

GRANT USAGE ON SCHEMA "internal" TO authenticated;

GRANT USAGE ON SCHEMA "matrimony" TO authenticated;

GRANT USAGE ON SCHEMA "notification" TO authenticated;

GRANT USAGE ON SCHEMA "operations" TO authenticated;

GRANT USAGE ON SCHEMA "public" TO anon;

GRANT USAGE ON SCHEMA "public" TO authenticated;

CREATE TRIGGER shubhmangal_sync_account AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION internal.sync_account();

INSERT INTO storage.buckets (id,name,public,file_size_limit,allowed_mime_types) VALUES ('profile-media','profile-media',false,10485760,ARRAY['image/jpeg', 'image/png', 'image/webp']);

INSERT INTO storage.buckets (id,name,public,file_size_limit,allowed_mime_types) VALUES ('verification-private','verification-private',false,10485760,ARRAY['image/jpeg', 'image/png', 'application/pdf']);

INSERT INTO catalog.communities (code, name) VALUES ('lingayat','Lingayat');

INSERT INTO catalog.languages (code, name) VALUES ('en','English'),('mr','Marathi'),('kn','Kannada');
INSERT INTO catalog.countries (code, name) VALUES ('IN','India');
INSERT INTO catalog.marital_statuses VALUES ('never_married','Never married'),('divorced','Divorced'),('widowed','Widowed'),('separated','Separated');
INSERT INTO catalog.education_levels (code, name) VALUES ('secondary','Secondary'),('higher_secondary','Higher secondary'),('diploma','Diploma'),('undergraduate','Undergraduate'),('postgraduate','Postgraduate'),('doctorate','Doctorate'),('other','Other');
INSERT INTO catalog.employment_types (code, name) VALUES ('employed','Employed'),('self_employed','Self-employed'),('business','Business'),('student','Student'),('not_employed','Not employed'),('other','Other');
INSERT INTO security.roles (code) VALUES ('owner'),('support'),('verifier'),('finance'),('sales'),('matchmaker'),('moderator');

GRANT USAGE ON SCHEMA billing, catalog, compliance, identity, internal, matching, matrimony, media, messaging, notification, operations, security TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA billing, catalog, compliance, identity, internal, matching, matrimony, media, messaging, notification, operations, security TO service_role;

COMMIT;
