-- Remaining schema migration after verified SQL 01-03.
BEGIN;
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES ('profile-media','profile-media',false,10485760,ARRAY['image/jpeg','image/png','image/webp']) ON CONFLICT (id) DO UPDATE SET public=false, file_size_limit=EXCLUDED.file_size_limit, allowed_mime_types=EXCLUDED.allowed_mime_types;
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES ('verification-private','verification-private',false,10485760,ARRAY['image/jpeg','image/png','application/pdf']) ON CONFLICT (id) DO UPDATE SET public=false, file_size_limit=EXCLUDED.file_size_limit, allowed_mime_types=EXCLUDED.allowed_mime_types;
CREATE TABLE IF NOT EXISTS matching.interests (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), sender_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, recipient_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','accepted','declined','withdrawn','expired')), responded_at timestamptz, expires_at timestamptz, idempotency_key uuid NOT NULL, UNIQUE(actor_account_id,idempotency_key), CHECK(sender_profile_id<>recipient_profile_id), created_at timestamptz NOT NULL DEFAULT now());

CREATE UNIQUE INDEX IF NOT EXISTS uq_pending_interest_pair ON matching.interests(least(sender_profile_id,recipient_profile_id),greatest(sender_profile_id,recipient_profile_id)) WHERE status='pending';
CREATE TABLE IF NOT EXISTS matching.connections (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_a_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, profile_b_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, interest_id uuid UNIQUE REFERENCES matching.interests(id) ON DELETE SET NULL, status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','closed','restricted')), CHECK(profile_a_id<profile_b_id), UNIQUE(profile_a_id,profile_b_id), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matching.shortlists (profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, target_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(profile_id,target_profile_id), CHECK(profile_id<>target_profile_id));

CREATE TABLE IF NOT EXISTS matching.blocks (profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, target_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(profile_id,target_profile_id), CHECK(profile_id<>target_profile_id));

CREATE TABLE IF NOT EXISTS matching.interest_events (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), interest_id uuid NOT NULL REFERENCES matching.interests(id) ON DELETE CASCADE, actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, event_code text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matching.contact_requests (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), requester_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, target_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','declined','withdrawn','expired')), CHECK(requester_profile_id<>target_profile_id), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matching.contact_access_grants (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), request_id uuid NOT NULL UNIQUE REFERENCES matching.contact_requests(id) ON DELETE CASCADE, granted_by_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, expires_at timestamptz, revoked_at timestamptz, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matching.saved_searches (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, name text NOT NULL, filters jsonb NOT NULL DEFAULT '{}', alerts_enabled boolean NOT NULL DEFAULT false, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matching.ranking_configurations (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), version integer UNIQUE NOT NULL, weights jsonb NOT NULL, is_active boolean NOT NULL DEFAULT false, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matching.recommendation_events (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, candidate_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, configuration_id uuid REFERENCES matching.ranking_configurations(id), score numeric, CHECK(profile_id<>candidate_profile_id), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matching.recommendation_feedback (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, candidate_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, feedback text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS messaging.conversations (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), connection_id uuid NOT NULL UNIQUE REFERENCES matching.connections(id) ON DELETE CASCADE, status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','restricted','closed')), last_message_at timestamptz, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS messaging.conversation_participants (conversation_id uuid REFERENCES messaging.conversations(id) ON DELETE CASCADE, profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, last_read_at timestamptz, PRIMARY KEY(conversation_id,profile_id));

CREATE TABLE IF NOT EXISTS messaging.messages (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), conversation_id uuid NOT NULL REFERENCES messaging.conversations(id) ON DELETE CASCADE, sender_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, sender_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, client_message_id uuid NOT NULL, body text NOT NULL CHECK(length(body) BETWEEN 1 AND 4000), deleted_at timestamptz, UNIQUE(conversation_id,sender_profile_id,client_message_id), FOREIGN KEY(conversation_id,sender_profile_id) REFERENCES messaging.conversation_participants(conversation_id,profile_id), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.membership_plans (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, display_name text NOT NULL, is_active boolean NOT NULL DEFAULT false, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.plan_versions (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), plan_id uuid NOT NULL REFERENCES billing.membership_plans(id), version integer NOT NULL, duration_days integer NOT NULL CHECK(duration_days>0), amount_minor bigint NOT NULL CHECK(amount_minor>=0), currency text NOT NULL DEFAULT 'INR', UNIQUE(plan_id,version), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.store_products (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), plan_version_id uuid NOT NULL REFERENCES billing.plan_versions(id), provider text NOT NULL, product_code text NOT NULL, UNIQUE(provider,product_code), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.entitlement_definitions (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), code text UNIQUE NOT NULL, description text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.plan_entitlements (plan_version_id uuid REFERENCES billing.plan_versions(id), entitlement_id uuid REFERENCES billing.entitlement_definitions(id), allowance integer CHECK(allowance>=0), PRIMARY KEY(plan_version_id,entitlement_id));

CREATE TABLE IF NOT EXISTS billing.orders (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL, plan_version_id uuid NOT NULL REFERENCES billing.plan_versions(id), amount_minor bigint NOT NULL CHECK(amount_minor>=0), currency text NOT NULL, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','verified','failed','cancelled')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.payment_transactions (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), order_id uuid NOT NULL REFERENCES billing.orders(id), provider text NOT NULL, provider_transaction_id text NOT NULL, amount_minor bigint NOT NULL CHECK(amount_minor>=0), currency text NOT NULL, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','verified','failed','reversed')), verified_at timestamptz, UNIQUE(provider,provider_transaction_id), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.memberships (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), order_id uuid UNIQUE REFERENCES billing.orders(id), profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL, plan_version_id uuid NOT NULL REFERENCES billing.plan_versions(id), starts_at timestamptz NOT NULL, expires_at timestamptz NOT NULL, status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','expired','revoked')), CHECK(expires_at>starts_at), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.entitlement_grants (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), membership_id uuid NOT NULL REFERENCES billing.memberships(id), entitlement_id uuid NOT NULL REFERENCES billing.entitlement_definitions(id), allowance integer CHECK(allowance>=0), revoked_at timestamptz, UNIQUE(membership_id,entitlement_id), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.entitlement_usage (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), grant_id uuid NOT NULL REFERENCES billing.entitlement_grants(id), idempotency_key uuid NOT NULL, UNIQUE(grant_id,idempotency_key), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.billing_events (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), provider text NOT NULL, event_key text NOT NULL, processed_at timestamptz, UNIQUE(provider,event_key), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.refunds (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), payment_id uuid NOT NULL REFERENCES billing.payment_transactions(id), amount_minor bigint NOT NULL CHECK(amount_minor>0), provider_reference text UNIQUE, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','verified','failed')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS billing.invoices (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), order_id uuid NOT NULL REFERENCES billing.orders(id), invoice_number text UNIQUE NOT NULL, amount_minor bigint NOT NULL CHECK(amount_minor>=0), currency text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.leads (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), contact_name text, contact_phone text, source text, assigned_to_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, converted_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, status text NOT NULL DEFAULT 'new' CHECK(status IN ('new','contacted','interested','registration_pending','converted','closed','do_not_contact')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.lead_activities (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), lead_id uuid NOT NULL REFERENCES operations.leads(id) ON DELETE CASCADE, actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, activity text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.follow_up_tasks (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), lead_id uuid REFERENCES operations.leads(id) ON DELETE CASCADE, assigned_to_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, due_at timestamptz NOT NULL, completed_at timestamptz, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.support_tickets (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), requester_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL, assigned_to_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, subject text NOT NULL, category text NOT NULL, priority text NOT NULL DEFAULT 'normal', status text NOT NULL DEFAULT 'open' CHECK(status IN ('open','assigned','in_progress','awaiting_member','resolved','closed','reopened')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.support_messages (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), ticket_id uuid NOT NULL REFERENCES operations.support_tickets(id) ON DELETE CASCADE, author_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, body text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.support_internal_notes (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), ticket_id uuid NOT NULL REFERENCES operations.support_tickets(id) ON DELETE CASCADE, author_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, body text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.matchmaker_assignments (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, matchmaker_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, ended_at timestamptz, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.curated_shortlists (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), assignment_id uuid NOT NULL REFERENCES operations.matchmaker_assignments(id) ON DELETE CASCADE, title text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.curated_shortlist_items (shortlist_id uuid REFERENCES operations.curated_shortlists(id) ON DELETE CASCADE, candidate_profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, PRIMARY KEY(shortlist_id,candidate_profile_id));

CREATE TABLE IF NOT EXISTS security.reports (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), reporter_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, target_profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL, category text NOT NULL, description text, status text NOT NULL DEFAULT 'open' CHECK(status IN ('open','reviewing','resolved','dismissed')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS security.moderation_cases (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), report_id uuid REFERENCES security.reports(id), assigned_to_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, status text NOT NULL DEFAULT 'open' CHECK(status IN ('open','investigating','resolved','closed')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS security.enforcement_actions (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), case_id uuid REFERENCES security.moderation_cases(id), profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL, actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, action_code text NOT NULL, reason text NOT NULL, expires_at timestamptz, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS security.appeals (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), action_id uuid NOT NULL REFERENCES security.enforcement_actions(id), requester_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, reason text NOT NULL, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','rejected')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS compliance.privacy_requests (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL, request_type text NOT NULL, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','processing','completed','rejected')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS compliance.deletion_jobs (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), request_id uuid NOT NULL REFERENCES compliance.privacy_requests(id), status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','processing','completed','failed')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.import_batches (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, source text NOT NULL, status text NOT NULL DEFAULT 'staged' CHECK(status IN ('staged','reviewing','completed','rejected')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS operations.import_records (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), batch_id uuid NOT NULL REFERENCES operations.import_batches(id) ON DELETE CASCADE, source_data jsonb NOT NULL, claimed_profile_id uuid REFERENCES matrimony.matrimonial_profiles(id) ON DELETE SET NULL, status text NOT NULL DEFAULT 'staged' CHECK(status IN ('staged','invalid','consent_pending','claimed','rejected')), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS notification.notifications (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), account_id uuid NOT NULL REFERENCES identity.accounts(id) ON DELETE CASCADE, event_code text NOT NULL, resource_id uuid, read_at timestamptz, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS notification.device_registrations (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), account_id uuid NOT NULL REFERENCES identity.accounts(id) ON DELETE CASCADE, token text UNIQUE NOT NULL, revoked_at timestamptz, created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS notification.notification_preferences (account_id uuid REFERENCES identity.accounts(id) ON DELETE CASCADE, category text, enabled boolean NOT NULL DEFAULT true, PRIMARY KEY(account_id,category));

CREATE TABLE IF NOT EXISTS notification.notification_outbox (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), notification_id uuid NOT NULL REFERENCES notification.notifications(id) ON DELETE CASCADE, status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','processing','sent','failed')), attempts integer NOT NULL DEFAULT 0 CHECK(attempts>=0), next_attempt_at timestamptz NOT NULL DEFAULT now(), created_at timestamptz NOT NULL DEFAULT now());

CREATE TABLE IF NOT EXISTS matrimony.profile_status_history (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), profile_id uuid NOT NULL REFERENCES matrimony.matrimonial_profiles(id) ON DELETE CASCADE, actor_account_id uuid REFERENCES identity.accounts(id) ON DELETE SET NULL, previous_status text NOT NULL, new_status text NOT NULL, reason text, created_at timestamptz NOT NULL DEFAULT now());


CREATE INDEX IF NOT EXISTS idx_messages_cursor ON messaging.messages(conversation_id,created_at DESC,id DESC);
CREATE INDEX IF NOT EXISTS idx_interests_inbox ON matching.interests(recipient_profile_id,status,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_account ON notification.notifications(account_id,created_at DESC);
CREATE INDEX IF NOT EXISTS idx_support_queue ON operations.support_tickets(status,created_at);
CREATE INDEX IF NOT EXISTS idx_outbox_queue ON notification.notification_outbox(status,next_attempt_at);
-- Fail closed: no direct client access. Reviewed RPCs/API must be added before launch.
DO $$ DECLARE r record; BEGIN
 FOR r IN SELECT schemaname,tablename FROM pg_tables WHERE schemaname IN ('identity','catalog','matrimony','security','compliance','matching','messaging','media','billing','operations','notification','internal') LOOP
 EXECUTE format('ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY',r.schemaname,r.tablename);
 EXECUTE format('REVOKE ALL ON TABLE %I.%I FROM PUBLIC, anon, authenticated',r.schemaname,r.tablename);
 END LOOP;
END $$;
REVOKE ALL ON SCHEMA identity,catalog,matrimony,security,compliance,matching,messaging,media,billing,operations,notification,internal FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION internal.sync_account() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$ BEGIN
 INSERT INTO identity.accounts(id) VALUES (NEW.id) ON CONFLICT (id) DO NOTHING;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION internal.sync_account() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS shubhmangal_sync_account ON auth.users;
CREATE TRIGGER shubhmangal_sync_account AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION internal.sync_account();
INSERT INTO identity.accounts(id) SELECT id FROM auth.users ON CONFLICT (id) DO NOTHING;
INSERT INTO security.roles(code) VALUES ('owner'),('support'),('verifier'),('finance'),('sales'),('matchmaker'),('moderator') ON CONFLICT DO NOTHING;
DO $$ BEGIN
 IF EXISTS (SELECT 1 FROM pg_tables WHERE schemaname IN ('identity','catalog','matrimony','security','compliance','matching','messaging','media','billing','operations','notification','internal') AND NOT rowsecurity) THEN RAISE EXCEPTION 'RLS validation failed'; END IF;
 IF (SELECT count(*) FROM storage.buckets WHERE id IN ('profile-media','verification-private') AND NOT public) <> 2 THEN RAISE EXCEPTION 'Private bucket validation failed'; END IF;
END $$;
DO $$ BEGIN
 IF to_regclass('matching.interests') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.interests'; END IF;
 IF to_regclass('matching.connections') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.connections'; END IF;
 IF to_regclass('matching.shortlists') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.shortlists'; END IF;
 IF to_regclass('matching.blocks') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.blocks'; END IF;
 IF to_regclass('matching.interest_events') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.interest_events'; END IF;
 IF to_regclass('matching.contact_requests') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.contact_requests'; END IF;
 IF to_regclass('matching.contact_access_grants') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.contact_access_grants'; END IF;
 IF to_regclass('matching.saved_searches') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.saved_searches'; END IF;
 IF to_regclass('matching.ranking_configurations') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.ranking_configurations'; END IF;
 IF to_regclass('matching.recommendation_events') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.recommendation_events'; END IF;
 IF to_regclass('matching.recommendation_feedback') IS NULL THEN RAISE EXCEPTION 'Missing table: matching.recommendation_feedback'; END IF;
 IF to_regclass('messaging.conversations') IS NULL THEN RAISE EXCEPTION 'Missing table: messaging.conversations'; END IF;
 IF to_regclass('messaging.conversation_participants') IS NULL THEN RAISE EXCEPTION 'Missing table: messaging.conversation_participants'; END IF;
 IF to_regclass('messaging.messages') IS NULL THEN RAISE EXCEPTION 'Missing table: messaging.messages'; END IF;
 IF to_regclass('billing.membership_plans') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.membership_plans'; END IF;
 IF to_regclass('billing.plan_versions') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.plan_versions'; END IF;
 IF to_regclass('billing.store_products') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.store_products'; END IF;
 IF to_regclass('billing.entitlement_definitions') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.entitlement_definitions'; END IF;
 IF to_regclass('billing.plan_entitlements') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.plan_entitlements'; END IF;
 IF to_regclass('billing.orders') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.orders'; END IF;
 IF to_regclass('billing.payment_transactions') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.payment_transactions'; END IF;
 IF to_regclass('billing.memberships') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.memberships'; END IF;
 IF to_regclass('billing.entitlement_grants') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.entitlement_grants'; END IF;
 IF to_regclass('billing.entitlement_usage') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.entitlement_usage'; END IF;
 IF to_regclass('billing.billing_events') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.billing_events'; END IF;
 IF to_regclass('billing.refunds') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.refunds'; END IF;
 IF to_regclass('billing.invoices') IS NULL THEN RAISE EXCEPTION 'Missing table: billing.invoices'; END IF;
 IF to_regclass('operations.leads') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.leads'; END IF;
 IF to_regclass('operations.lead_activities') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.lead_activities'; END IF;
 IF to_regclass('operations.follow_up_tasks') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.follow_up_tasks'; END IF;
 IF to_regclass('operations.support_tickets') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.support_tickets'; END IF;
 IF to_regclass('operations.support_messages') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.support_messages'; END IF;
 IF to_regclass('operations.support_internal_notes') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.support_internal_notes'; END IF;
 IF to_regclass('operations.matchmaker_assignments') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.matchmaker_assignments'; END IF;
 IF to_regclass('operations.curated_shortlists') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.curated_shortlists'; END IF;
 IF to_regclass('operations.curated_shortlist_items') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.curated_shortlist_items'; END IF;
 IF to_regclass('security.reports') IS NULL THEN RAISE EXCEPTION 'Missing table: security.reports'; END IF;
 IF to_regclass('security.moderation_cases') IS NULL THEN RAISE EXCEPTION 'Missing table: security.moderation_cases'; END IF;
 IF to_regclass('security.enforcement_actions') IS NULL THEN RAISE EXCEPTION 'Missing table: security.enforcement_actions'; END IF;
 IF to_regclass('security.appeals') IS NULL THEN RAISE EXCEPTION 'Missing table: security.appeals'; END IF;
 IF to_regclass('compliance.privacy_requests') IS NULL THEN RAISE EXCEPTION 'Missing table: compliance.privacy_requests'; END IF;
 IF to_regclass('compliance.deletion_jobs') IS NULL THEN RAISE EXCEPTION 'Missing table: compliance.deletion_jobs'; END IF;
 IF to_regclass('operations.import_batches') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.import_batches'; END IF;
 IF to_regclass('operations.import_records') IS NULL THEN RAISE EXCEPTION 'Missing table: operations.import_records'; END IF;
 IF to_regclass('notification.notifications') IS NULL THEN RAISE EXCEPTION 'Missing table: notification.notifications'; END IF;
 IF to_regclass('notification.device_registrations') IS NULL THEN RAISE EXCEPTION 'Missing table: notification.device_registrations'; END IF;
 IF to_regclass('notification.notification_preferences') IS NULL THEN RAISE EXCEPTION 'Missing table: notification.notification_preferences'; END IF;
 IF to_regclass('notification.notification_outbox') IS NULL THEN RAISE EXCEPTION 'Missing table: notification.notification_outbox'; END IF;
 IF to_regclass('matrimony.profile_status_history') IS NULL THEN RAISE EXCEPTION 'Missing table: matrimony.profile_status_history'; END IF;
END $$;
COMMIT;
SELECT schemaname AS schema_name,count(*) AS total_tables,count(*) FILTER (WHERE rowsecurity) AS rls_enabled_tables FROM pg_tables WHERE schemaname IN ('identity','catalog','matrimony','security','compliance','matching','messaging','media','billing','operations','notification','internal') GROUP BY schemaname ORDER BY schemaname;
