# Supabase API inventory

The Android integration will use the existing Supabase project. Use email/password Auth and verified public RPCs with the member access token. Keep backend secrets out of the client. Verify email confirmation, allowed redirects and recovery in isolated development before enabling production registration.

The founder's hosted export matched all 24 archived `public.sm_*` signatures and bodies. All 24 have authenticated EXECUTE and neither anonymous nor PUBLIC EXECUTE in the snapshot. The native SQL fixture tests verify selected outcomes. Actual PostgREST exposure and the network Auth, JWT, recovery and Storage flows need verification before client binding.

| Area | Candidate RPCs | Historical source |
| --- | --- | --- |
| Account and self profile | `sm_my_account`, `sm_update_account`, `sm_my_profiles`, `sm_create_self_profile`, `sm_update_draft_intro` | [06A](../supabase/history/06A_shubhmangal_account_profile_api.sql) |
| Draft, preferences, consent and submission | `sm_update_draft_basics`, `sm_update_age_preferences`, `sm_record_onboarding_consent`, `sm_submit_profile` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |
| Discovery and blocks | `sm_discover`, `sm_block_profile` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |
| Interests, chat and reporting | `sm_send_interest`, `sm_respond_interest`, `sm_my_interests`, `sm_send_message`, `sm_read_messages`, `sm_report_profile` | [Business logic](../supabase/history/06_07_shubhmangal_business_logic_and_validation.sql) |
| Notifications | `sm_notifications`, `sm_mark_notification_read` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql), [06A](../supabase/history/06A_shubhmangal_account_profile_api.sql) |
| Support, privacy and verification | `sm_open_support_ticket`, `sm_request_privacy`, `sm_my_verification` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |
| Deferred membership and family features | `sm_my_memberships`, `sm_revoke_family_access` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |

The [security review](SECURITY.md#m02-reconciled-security-review) maps access controls and gaps. Full onboarding, staff approval and authorised media delivery still need contracts. Keep discovery limited to `id`, `display_name`, `age` and `city_id`. The [consolidated hardening draft](../supabase/drafts/reconciled-security-hardening.sql) proposes stricter discovery eligibility and consent and consistent SQLSTATE `42501` for chat authorisation denials. The current hosted chat guard uses a generic `P0001` error for a nonparticipant. Verify and minimise whole-row responses such as `sm_my_profiles` and `sm_notifications` before exposing them in Android.

The [forward candidate](../supabase/candidates/20261216000200_security_hardening.sql) keeps public signatures and discovery response fields stable. Discovery's stricter rules can reduce results. Android currently has no discovery or chat RPC call sites. Hosted Auth and Data API checks remain required before M04.

For each integration slice, record the verified signature, the allowed actor and resource states, request and response fields, errors the app can act on, and pagination, concurrency or retry semantics where applicable. Include a negative access test and an isolated success test before enabling the corresponding client flow. Keep version conflicts and authorization failures explicit in the UI. Use stable client-generated request identifiers for retries where the verified RPC supports them.

The Android session foundation implements the password and refresh grants and current-session logout. The isolated Auth and PostgREST harness validates account synchronisation, member entry and persistent self-drafts using actual issued tokens, including denial of cross-account reads and edits.

The additive [member-entry candidate](../supabase/candidates/20261217000100_member_entry.sql) defines `sm_member_entry()` for confirmed, active password-session members. It returns only the caller's account ID, display name and preferred locale, with zero rows when confirmation, account status or the authentication-method claim fails. Anonymous callers lack EXECUTE. The Android client must call this after sign-in and restore before opening member navigation. Keep recovery credentials out of the regular session store.

This candidate adds a 25th public RPC, so the existing M02 preflight and verification must run first against their expected 24-RPC surface. The new endpoint passed isolated GoTrue and PostgREST tests. Enforce the same session boundary on existing member operations before exposing them to the Android client.

The [guarded draft candidate](../supabase/candidates/20261217000200_member_drafts.sql) adds two authenticated profile calls after member entry:

| RPC | Request and result |
| --- | --- |
| `sm_member_drafts()` | Lists the caller's owned drafts and drafts returned for correction. Returns `profile_id`, `display_name`, `birth_date`, `about_me`, `profile_version` and `profile_status`. |
| `sm_save_member_draft` | Pass both `p_profile` and `p_version` as null to create. Send both values to update with `p_display_name`, `p_birth_date` and `p_about`. Returns the profile ID. Date of birth is fixed after creation. |

Both calls require an active account with a confirmed email and a password session. Draft writes require self-ownership and an editable state. SQLSTATE `40001` indicates an edit conflict and requires reloading the draft. SQLSTATE `42501` denies access. The isolated Android app reloads the draft list after a successful save.

## Member submission and staff review

Apply the isolated [submission candidate](../supabase/candidates/20261217000300_member_submission.sql) after member drafts. All six RPCs require an active, confirmed password session. Profile operations require self-ownership. The candidate removes direct authenticated execution from the five superseded write RPCs, including legacy submission. Existing clients must migrate to the guarded endpoints before hosted approval.

| RPC | Contract |
| --- | --- |
| `sm_member_onboarding_catalog(p_city_query)` | Returns languages and up to 30 Indian cities matching a literal search of at least two characters. |
| `sm_member_submission(p_profile)` | Returns status, version, saved basics, privacy flags and the two uniquely current policy references, hashes and acceptance flags. |
| `sm_save_member_onboarding_basics` | Saves gender, marital status, language and city, plus optional height, against `p_profile` and `p_version`. Returns the new version. |
| `sm_set_member_draft_privacy` | Saves discoverability, photo scope and three optional visibility flags against `p_profile` and `p_version`. Returns the new version. Defaults are non-discoverable, photos for connections and optional flags off. |
| `sm_accept_member_policy(p_profile, p_policy)` | Records acceptance of the specified current policy. Repeated acceptance is safe. Android displays only the exact verified fixture policy in the isolated app. |
| `sm_submit_member_profile(p_profile, p_version)` | Requires current terms and privacy consent and a complete adult profile. Returns the next version. Identical retries while still submitted return the original result. |

The [staff review candidate](../supabase/candidates/20261217000400_staff_review.sql) requires an active account, confirmed email, explicit current `profile_review` assignment permission, password and TOTP authentication methods and AAL2. A reviewer can hold one open assignment. The review projection contains no exact birth date, contact details or Storage paths. The member can independently refresh their owned status through `sm_member_review_outcome`.

| Staff operation | RPC |
| --- | --- |
| Check access and manage assigned work | `sm_staff_review_access()`, `sm_claim_staff_profile_review()`, `sm_staff_profile_reviews()` |
| Load an assigned case | `sm_staff_profile_review(p_review)` |
| Record an audited correction or approve activation | `sm_decide_staff_profile_review(p_review, p_version, p_decision, p_reason)` |

Approval requires complete adult eligibility, current consent and an approved primary photo in private Storage. Correction uses a reason code, increments the version and returns the draft to the member. Activation preserves the member's discovery preference. PostgreSQL and isolated browser validation cover access and retry semantics. The browser regression uses a synthetic approved photo fixture. See the [verification workspace](../apps/web-staff/README.md).

The [private member photos candidate](../supabase/candidates/20261217000500_private_member_photos.sql) adds six draft slots, isolated upload and trusted normalization. `sm_reserve_member_photo(p_profile, p_slot, p_request)` returns a server-owned upload path and a 15-minute expiry. The client sends a bounded JPEG to the exact private bucket path with upsert disabled, then calls `sm_finalize_member_photo(p_photo)`. `sm_member_photos(p_profile)` returns slot, status and an authorised normalized path where available. `sm_remove_member_photo(p_photo)` revokes access and queues cleanup.

The worker reads raw objects using a server-only token, verifies and decodes the bytes, removes metadata and registers the immutable derivative. Members and assigned AAL2 reviewers can read only the admitted derivative through an authenticated Storage request. Signing, listing, unauthorized uploads and raw reads by members are denied. Reviewers use `sm_staff_review_photos(p_review)` and `sm_moderate_staff_review_photo(p_review, p_photo, p_decision)`. Activation requires a trusted approved primary image. Hosted service credentials stay server-side. See the [worker runbook](../tools/photo-worker/README.md).

The [founder staff candidate](../supabase/candidates/20261217000600_founder_staff.sql) exposes `sm_founder_review_staff()` and `sm_set_founder_review_staff(p_account,p_state_token,p_assignment,p_grant)` to a separately provisioned founder with a password and TOTP AAL2 session. The target must be on the staff roster. A rotating state token and assignment ID bind each decision to the reviewed state. Revocation takes effect on the next privileged call and returns an open review to the queue. See the [founder workspace](../apps/web-founder/README.md).

The [guarded discovery candidate](../supabase/candidates/20261217000700_member_discovery.sql) adds `sm_member_discover(p_profile,p_after,p_limit,p_city)`. It returns `profiles` containing ID, name, age, city ID and city label, with a UUID `next_cursor` or null. The caller supplies the same filter when paging. Both profiles must meet current adult publication and consent rules, bilateral age constraints, block checks and the trusted primary-photo requirement. The legacy `sm_discover(uuid,int)` keeps its projection and ordering with the stronger verified-member guard. Neither endpoint returns cross-member media paths.

The [member interest candidate](../supabase/candidates/20261217000900_member_interests.sql) exposes `sm_send_member_interest(p_profile,p_target,p_request)`, `sm_member_interests(p_profile)` and `sm_respond_member_interest(p_profile,p_interest,p_accept)`. Send and response return interest ID, status and a connection ID when accepted. The list returns the latest 100 eligible records across both directions with a minimal peer projection. Reuse the same request identifier for a send retry. A repeated response with the same decision returns the original transition outcome. Blocked or ineligible peers leave the list. Direct client access to the superseded RPCs is removed by the candidate. An accepted interest creates a connection, and conversation creation and message delivery remain separate workflows.

The [public enquiry workspace](../apps/web-public/README.md) submits through a same-origin gateway to the isolated `sm_submit_public_enquiry` RPC. The gateway requires explicit consent and returns only a receipt flag. The candidate creates one CRM lead and its private detail atomically, keeps exact retries idempotent and denies direct anonymous or member access. A production gateway identity, deployment abuse controls and scoped CRM reads require separate implementation and verification.

Founder triage uses `sm_founder_enquiry_queue` with a compound time and lead cursor, `sm_read_founder_enquiry` for an individually audited detail, and `sm_set_founder_enquiry_status` with the expected status and version. The list contains four non-contact fields. The selected detail and state transitions require current founder TOTP AAL2. Close and do-not-contact persist the decision and audit. Sales access and outbound communication remain separate workflows.

The [conversation candidate](../supabase/candidates/20261217001100_member_conversations.sql) exposes `sm_member_connections`, `sm_open_member_conversation`, `sm_member_messages` and `sm_send_member_message`. A verified member can open one conversation per currently eligible accepted connection. History returns an explicit message projection and a timestamp plus message ID cursor for older pages. Exact send retries return the same message ID, and an idempotency key reused for a different body returns `40001`. Blocks, revoked consent and account restrictions deny further access. Android reads and refreshes through the RPCs. Authenticated Realtime and contact information are outside the current contract.

The optional [Realtime message signal candidate](../supabase/candidates/20261217001200_member_message_signals.sql) reserves a private `member-chat:<account_id>` topic. Only that verified active member can subscribe. The `messages_changed` signal has no application payload. It prompts a new guarded history read, which applies current membership and block rules. The debug Android subscriber runs while the conversation screen is active. Hosted Realtime settings and Android socket validation remain rollout gates. [Supabase Realtime authorization](https://supabase.com/docs/guides/realtime/authorization)

The [community declaration candidate](../supabase/candidates/20261217001300_community_declaration.sql) exposes `sm_member_community_declaration(p_profile)` and `sm_record_member_community_declaration(p_profile,p_declaration_version,p_declared)`. Only a verified owner with an editable profile can read or record the declaration. Recording requires explicit `true` against the displayed version. Submission and publication require the current declaration. Native tests cover repeat, stale, ownership, recovery and staff approval paths. Existing profiles need separate review before hosted rollout if any are present.

See the [Auth and Android session contract](AUTH.md) for local configuration and production gates.
