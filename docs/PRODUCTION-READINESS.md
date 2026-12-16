# Production implementation and continuation

Use the [Android screen inventory](ANDROID-SCREENS.md) and [API inventory](API.md) alongside this matrix. Every unlisted operation in a planned area inherits that area's status until it has its own implementation and evidence.

| Surface or workflow | Status | Next dependency and acceptance evidence |
| --- | --- | --- |
| Branded Android launch and appearance | Security validated for preview isolation | Founder approved the M03.1 design at `e09d983`. The founder-supplied artwork follow-up `f504ec7` passed Android CI. Physical devices, TalkBack and regional copy remain open. |
| Android member account entry and session | Isolated sign-in and restore verified on device | Android signed in against GoTrue, persisted an encrypted refresh record, reopened the owned draft after force-stop and recovered an edit after a transient service failure. Confirmation and recovery passed over HTTP. Device completion and hosted App Links remain open. See [AUTH.md](AUTH.md). |
| Isolated email and password protocol | Locally functional | Disposable GoTrue and Mailpit passed confirmation, sign-in, refresh rotation, logout revocation and single-use PKCE password recovery. Confirmed password sessions also passed the application account guard through PostgREST. |
| Member-entry server check | Security validated in isolation | PostgreSQL 17 passed the M02 baseline and hardening followed by the M04 entry candidate. Actual GoTrue and PostgREST validated confirmed password entry and recovery denial. SQL tests covered missing method, unconfirmed, restricted and unknown accounts. Legacy RPC restrictions remain open. |
| Persistent self-created draft | Integrated in opt-in debug build | Android uses the guarded read/save RPCs. PostgREST validated create, reload, edit and rejection of stale and cross-account operations. Versioned consent, submission and private photos have separate checks. |
| Profile basics, consent, privacy and submission | Verified in isolated Android checkpoint | The Android device saved basics, privacy and both current synthetic policy versions, submitted the profile and restored its review status after relaunch. Approved legal content and hosted release still need verification. |
| Private photos | Android, Storage and reviewer API verified in isolation | Native selection, upload and preview passed with a synthetic JPEG. Real Storage and the trusted worker verified malformed JPEG rejection, scoped retrieval, moderation, activation, cleanup and reviewer access revocation. Integrated browser moderation still needs evidence. |
| Founder and staff console | Verification and founder access slices implemented in isolation | Verification uses actual GoTrue TOTP and assigned review actions. The founder directory grants or revokes the review role for allowlisted staff. Broader founder operations, employee invitation, other roles, factor enrollment and recovery remain open. |
| Public site | Enquiry intake functional in isolation | The multilingual landing page and consented contact form write one CRM lead through a redacted gateway. Other public pages, a scoped staff handoff, approved legal content, production abuse controls, Auth-link landing and publication remain open. |
| Review and verification | Browser workflow verified in isolation | Actual member submissions passed claim, correction, resubmission and activation using synthetic approved photo metadata. Separate Storage evidence is required for photo review and activation. Identity evidence requires approved purpose and retention. |
| Discover, search, matchmaking, saved searches and shortlist | Guarded discovery list implemented in isolation | The paginated API passed native verification for bilateral eligibility, consent, block directions and trusted primary photo. Android has a guarded list for approved members. Search/filter controls, profile details, shortlist, saved searches and media sharing remain open. |
| Interests and connections | Guarded interest actions implemented in isolation | Android discovers an eligible member, sends an interest and shows received and sent statuses. Accepting creates an existing connection record. End-to-end device acceptance, independent connection views and contact grants remain open. |
| Connections and messaging | Guarded persistent chat implemented in isolation | Android can open an accepted connection and load or send messages through authenticated RPCs. Native tests covered same-key retries, compound pagination, block, withdrawal and account restriction. Device chat, authenticated Realtime, durable offline outbox and contact access remain open. |
| Member notifications | Planned | Persist read state for review, interests, connections, messages, contact requests, membership, support and security events. Document optional push limits. |
| Support, moderation, privacy, safety and deletion | UI foundation | Test real case queues, reports, blocks, visibility, pausing, appeals, consent withdrawal, authorised data requests and deletion across every surface. |
| Membership, entitlement and finance | Planned | Model a configurable catalogue, reconciliation, invoices, receipts and refunds, with verified server-side entitlement activation. Payment gateway, billing terms and distribution remain gated. |
| CRM and assisted matchmaking | Isolated lead intake and founder triage implemented | The public form creates a consented lead. Founder AAL2 can inspect an audited case, close it or record do-not-contact. Sales access, assignment and follow-up workflows, curated profiles and authorised introductions remain open. |
| Family access and biodata | Planned | Enforce explicit scoped grants, revocation and audit. Export only fields the member authorises. |
| Release, operations and distribution | Blocked | Require hosted evidence, separate migration and release approvals, restore readiness, signing, monitoring, quotas and operational ownership. |

## Shared staff workspace inventory

The Verification Executive workspace has an isolated review workflow. Other role workflows remain planned. Each privileged operation must check current scope and AAL2 and record applicable audit events before taking effect.

| Role | Initial operations to wire and validate |
| --- | --- |
| Founder / Super Admin | The isolated founder workspace manages access to the verifier role through an allowlisted roster. Business oversight, other permissions, member and employee lifecycle, safety, sales, finance, membership, content, configuration and analytics remain open. |
| Operations Manager | Workload, task assignment, queue progress, escalations and service delivery |
| Verification Executive | Isolated claim, assigned profile detail, correction, approval and audit are functional. Private evidence viewing, notes, staff reassignment and hosted access remain open. |
| Matchmaker | Assigned members, minimised candidate discovery, scoped shortlists, consent-based introductions and appointments |
| Sales Executive | Assigned leads, enquiries, consent-aware follow-up and conversion |
| Finance Executive | Transaction review, reconciliation, activation requests, receipts, invoices, refunds and financial reports |
| Customer Support Executive | Assigned tickets, responses, status, escalation and permitted member context |
| Trust and Safety Moderator | Assigned reports, authorised evidence, moderation and restriction escalation |
| Marketing and Content Executive | Draft website content, announcements, campaigns, consent-aware audiences and publication requests |
| Privacy and Compliance Officer | Data and consent requests, correction, deletion, retention and case audit |
| Auditor | Scoped read-only reports and policy-controlled exports |

Validate cross-platform journeys in this order. Start with registration to profile review and member-visible status, then employee access and revocation. Follow with website enquiry to sales, assisted matchmaking handoff, support, safety and finance reconciliation. Dashboards must calculate metrics from actual authorised records and display genuine empty states.

## Hosted decisions

- Supply the remaining redacted [Auth evidence](AUTH.md#remaining-dashboard-checks) and follow the [founder action package](HOSTED-FOUNDER-ACTIONS.md) before hosted signup or recovery. Default shared SMTP is limited to project-team addresses and two email sends per hour.
- The exact M02 forward file is `supabase/candidates/20261216000200_security_hardening.sql` at accepted commit `743ad7bc6af4cdd663717e4109efd168d88dac2b`. Separate approval must cover this version, rollout window, restore readiness and operating owner. The [M02 release runbook](M02-RELEASE.md#approval-and-execution-sequence) specifies guards, compatibility, safe order, verification and compensating rollback.
- The founder directly authorised the exact fast-forward from `743ad7b` to `f504ec7`. GitHub `main` was verified at `f504ec7`. The Auth work branches from that commit.
