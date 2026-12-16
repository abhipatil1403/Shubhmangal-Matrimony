-- Shubhmangal Matrimony: private media and verification metadata.
-- Run once after SQL 01 and 02. No client access is granted.
BEGIN;
CREATE TABLE media.media_assets (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 owner_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 bucket_id text NOT NULL CHECK(bucket_id IN ('profile-media','verification-private')),
 storage_path text NOT NULL CHECK(length(storage_path)>0),
 mime_type text NOT NULL, size_bytes bigint NOT NULL CHECK(size_bytes>0),
 width integer CHECK(width>0), height integer CHECK(height>0), checksum text,
 moderation_status text NOT NULL DEFAULT 'pending' CHECK(moderation_status IN ('pending','approved','rejected','revoked')),
 created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(bucket_id,storage_path), UNIQUE(id,bucket_id)
);
CREATE TABLE media.profile_photos (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE,
 media_asset_id uuid NOT NULL UNIQUE, bucket_id text NOT NULL DEFAULT 'profile-media' CHECK(bucket_id='profile-media'),
 FOREIGN KEY(media_asset_id,bucket_id) REFERENCES media.media_assets(id,bucket_id),
 display_order integer NOT NULL CHECK(display_order BETWEEN 0 AND 5), is_primary boolean NOT NULL DEFAULT false,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','rejected','revoked')),
 created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(profile_id,display_order), UNIQUE(id,profile_id)
);
CREATE UNIQUE INDEX uq_primary_approved_photo ON media.profile_photos(profile_id) WHERE is_primary AND status='approved';
CREATE TABLE media.media_variants (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), media_asset_id uuid NOT NULL, bucket_id text NOT NULL DEFAULT 'profile-media' CHECK(bucket_id='profile-media'),
 FOREIGN KEY(media_asset_id,bucket_id) REFERENCES media.media_assets(id,bucket_id) ON DELETE CASCADE,
 variant_type text NOT NULL CHECK(variant_type IN ('thumbnail','card','display')), storage_path text NOT NULL,
 width integer NOT NULL CHECK(width>0), height integer NOT NULL CHECK(height>0), size_bytes bigint NOT NULL CHECK(size_bytes>0),
 UNIQUE(media_asset_id,variant_type), UNIQUE(bucket_id,storage_path)
);
CREATE TABLE media.photo_access_requests (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), requester_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE,
 target_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE,
 actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','declined','withdrawn','expired')),
 created_at timestamptz NOT NULL DEFAULT now(), responded_at timestamptz,
 CHECK(requester_profile_id<>target_profile_id), UNIQUE(id,requester_profile_id,target_profile_id)
);
CREATE UNIQUE INDEX uq_pending_photo_request ON media.photo_access_requests(requester_profile_id,target_profile_id) WHERE status='pending';
CREATE TABLE media.photo_access_grants (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), request_id uuid NOT NULL UNIQUE,
 requester_profile_id uuid NOT NULL, target_profile_id uuid NOT NULL,
 FOREIGN KEY(request_id,requester_profile_id,target_profile_id) REFERENCES media.photo_access_requests(id,requester_profile_id,target_profile_id) ON DELETE CASCADE,
 granted_by_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 granted_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz, revoked_at timestamptz,
 CHECK(expires_at IS NULL OR expires_at>granted_at), CHECK(revoked_at IS NULL OR revoked_at>=granted_at)
);
CREATE TABLE security.moderation_reason_codes (
 code text PRIMARY KEY, description text NOT NULL, is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE media.media_moderation_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), media_asset_id uuid NOT NULL REFERENCES media.media_assets(id) ON DELETE CASCADE,
 reviewer_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 decision text NOT NULL CHECK(decision IN ('approved','rejected','revoked','pending')),
 reason_code text REFERENCES security.moderation_reason_codes(code), created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE security.verification_cases (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE,
 verification_type text NOT NULL CHECK(verification_type IN ('phone','photo','identity')),
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','under_review','approved','rejected','expired','revoked')),
 assigned_reviewer_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 submitted_at timestamptz NOT NULL DEFAULT now(), reviewed_at timestamptz, expires_at timestamptz,
 decision_reason_code text REFERENCES security.moderation_reason_codes(code), UNIQUE(id,profile_id,verification_type)
);
CREATE INDEX idx_verification_queue ON security.verification_cases(status,submitted_at);
CREATE TABLE security.verification_documents (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), case_id uuid NOT NULL REFERENCES security.verification_cases(id) ON DELETE CASCADE,
 media_asset_id uuid NOT NULL UNIQUE, bucket_id text NOT NULL DEFAULT 'verification-private' CHECK(bucket_id='verification-private'),
 FOREIGN KEY(media_asset_id,bucket_id) REFERENCES media.media_assets(id,bucket_id), document_type text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE security.verification_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), case_id uuid NOT NULL REFERENCES security.verification_cases(id) ON DELETE CASCADE,
 actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL,
 event_code text NOT NULL, reason_code text REFERENCES security.moderation_reason_codes(code), created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE security.verification_assertions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), case_id uuid NOT NULL UNIQUE, profile_id uuid NOT NULL, verification_type text NOT NULL,
 FOREIGN KEY(case_id,profile_id,verification_type) REFERENCES security.verification_cases(id,profile_id,verification_type) ON DELETE CASCADE,
 issued_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz, revoked_at timestamptz,
 CHECK(expires_at IS NULL OR expires_at>issued_at), CHECK(revoked_at IS NULL OR revoked_at>=issued_at)
);
-- Assertions are not proof of verification by themselves. Later transactional functions must validate case status, actor and expiry.
DO $$ DECLARE r record; BEGIN
 FOR r IN SELECT schemaname,tablename FROM pg_tables WHERE schemaname IN ('media','security') LOOP
 EXECUTE format('ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY',r.schemaname,r.tablename);
 EXECUTE format('REVOKE ALL ON TABLE %I.%I FROM PUBLIC, anon, authenticated',r.schemaname,r.tablename);
 END LOOP;
END $$;
REVOKE ALL ON SCHEMA media,security FROM PUBLIC,anon,authenticated;
-- Private buckets; no client upload/download policies in this migration.
-- Do not upload real identity documents until retention and verification processes are approved.
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES
 ('profile-media','profile-media',false,10485760,ARRAY['image/jpeg','image/png','image/webp']),
 ('verification-private','verification-private',false,10485760,ARRAY['image/jpeg','image/png','application/pdf']);
COMMIT;
