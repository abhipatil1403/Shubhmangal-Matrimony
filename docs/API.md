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

Both calls require an active account with a confirmed email and a password session. Draft writes require self-ownership and an editable state. SQLSTATE `40001` indicates an edit conflict and requires reloading the draft. SQLSTATE `42501` denies access. The isolated Android app reloads the draft list after a successful save. The older profile endpoints still require separate review before client exposure.

See the [Auth and Android session contract](AUTH.md) for local configuration and production gates.
