# Supabase API inventory

The Android integration will use the existing Supabase project. Use email/password Auth and verified public RPCs with the member access token. Keep backend secrets out of the client. Verify email confirmation, allowed redirects and recovery in isolated development before enabling production registration.

The table lists candidate `public` functions found in the archived SQL. It describes source evidence. Live signatures, grants, responses and behaviour still need reconciliation and functional tests before client binding.

| Area | Candidate RPCs | Historical source |
| --- | --- | --- |
| Account and self profile | `sm_my_account`, `sm_update_account`, `sm_my_profiles`, `sm_create_self_profile`, `sm_update_draft_intro` | [06A](../supabase/history/06A_shubhmangal_account_profile_api.sql) |
| Draft, preferences, consent and submission | `sm_update_draft_basics`, `sm_update_age_preferences`, `sm_record_onboarding_consent`, `sm_submit_profile` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |
| Discovery and blocks | `sm_discover`, `sm_block_profile` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |
| Interests, chat and reporting | `sm_send_interest`, `sm_respond_interest`, `sm_my_interests`, `sm_send_message`, `sm_read_messages`, `sm_report_profile` | [Business logic](../supabase/history/06_07_shubhmangal_business_logic_and_validation.sql) |
| Notifications | `sm_notifications`, `sm_mark_notification_read` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql), [06A](../supabase/history/06A_shubhmangal_account_profile_api.sql) |
| Support, privacy and verification | `sm_open_support_ticket`, `sm_request_privacy`, `sm_my_verification` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |
| Deferred membership and family features | `sm_my_memberships`, `sm_revoke_family_access` | [Consolidated core](../supabase/history/06_shubhmangal_consolidated_core_api.sql) |

The archives define 24 distinct candidate public `sm_` functions. The [archive security review](SECURITY.md#m02-archive-security-review) maps their access controls and gaps. Full onboarding, staff approval and authorised media delivery still need contracts. Limit discovery to the explicitly approved response fields `id`, `display_name`, `age` and `city_id`. The [discovery draft](../supabase/drafts/discovery-eligibility.sql) is a review candidate, with no client binding. Verify and minimise whole-row responses such as `sm_my_profiles` and `sm_notifications`.

For each integration slice, record the verified signature, the allowed actor and resource states, request and response fields, errors the app can act on, and pagination, concurrency or retry semantics where applicable. Include a negative access test and an isolated success test before enabling the corresponding client flow. Keep version conflicts and authorization failures explicit in the UI. Use stable client-generated request identifiers for retries where the verified RPC supports them.

See the [Auth and Android session contract](AUTH.md) for local configuration and production gates.
