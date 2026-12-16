# Production implementation and continuation

Use the [Android screen inventory](ANDROID-SCREENS.md) and [API inventory](API.md) alongside this matrix. Every unlisted operation in a planned area inherits that area's status until it has its own implementation and evidence.

| Surface or workflow | Status | Next dependency and acceptance evidence |
| --- | --- | --- |
| Branded Android launch and appearance | Security validated for preview isolation | Founder approved the M03.1 design at `e09d983`. The founder-supplied artwork follow-up `f504ec7` passed Android CI. Physical devices, TalkBack and regional copy remain open. |
| Android member account entry and session | Integrated in opt-in debug build | The account screens call isolated GoTrue and the protected member-entry RPC. Device confirmation, recovery and Keystore restore checks are tracked in [AUTH.md](AUTH.md). Hosted App Links and release wiring remain gated. |
| Isolated email and password protocol | Locally functional | Disposable GoTrue and Mailpit passed confirmation, sign-in, refresh rotation, logout revocation and single-use PKCE password recovery. Confirmed password sessions also passed the application account guard through PostgREST. |
| Member-entry server check | Security validated in isolation | PostgreSQL 17 passed the M02 baseline and hardening followed by the M04 entry candidate. Actual GoTrue and PostgREST validated confirmed password entry and recovery denial. SQL tests covered missing method, unconfirmed, restricted and unknown accounts. Legacy RPC restrictions remain open. |
| Persistent self-created draft | Integrated in opt-in debug build | Android uses the guarded read/save RPCs. PostgREST validated create, reload, edit and rejection of stale and cross-account operations. Versioned consent, submission and private photos have separate checks. |
| Profile lifecycle and private photos | UI foundation | Create and persist drafts through owned RPCs, accept approved policies, enforce eligibility, validate and strip photos before private upload, authorise delivery, and submit for review. |
| Founder and staff console | Planned | Implement shared server-side AAL2 and scoped permissions before building role workspaces. Validate invitation, activation, assignment, revocation and audit. |
| Public site | Planned | Home, about, community, how it works, membership, assistance, registration and download, contact, FAQ, safety, terms, privacy, grievance, deletion and Auth-link landing pages. Persist consent-aware inquiries and verify the lead handoff. Legal review, domain changes and publication require approval. |
| Review and verification | Planned | Assign review work, inspect authorised profile and photo evidence, request corrections, approve or reject, record audit and publish eligible profiles. Identity evidence requires approved purpose and retention. |
| Discover, search, matchmaking, saved searches and shortlist | UI foundation | Consume minimised, paginated backend results with bilateral eligibility, consent, blocks and privacy applied before result selection. |
| Interests, connections, messages and contact access | UI foundation | Bind isolated persistent records and test concurrent decisions, reconnect, idempotency and revocation. |
| Member notifications | Planned | Persist read state for review, interests, connections, messages, contact requests, membership, support and security events. Document optional push limits. |
| Support, moderation, privacy, safety and deletion | UI foundation | Test real case queues, reports, blocks, visibility, pausing, appeals, consent withdrawal, authorised data requests and deletion across every surface. |
| Membership, entitlement and finance | Planned | Model a configurable catalogue, reconciliation, invoices, receipts and refunds, with verified server-side entitlement activation. Payment gateway, billing terms and distribution remain gated. |
| CRM and assisted matchmaking | Planned | Persist consent-aware leads and assignments, follow-ups, curated profiles and authorised introductions. |
| Family access and biodata | Planned | Enforce explicit scoped grants, revocation and audit. Export only fields the member authorises. |
| Release, operations and distribution | Blocked | Require hosted evidence, separate migration and release approvals, restore readiness, signing, monitoring, quotas and operational ownership. |

## Shared staff workspace inventory

All workspaces are planned. A staff identity may hold multiple assignments. Each server operation must check current scope and AAL2 and record applicable audit events before taking effect.

| Role | Initial operations to wire and validate |
| --- | --- |
| Founder / Super Admin | Business oversight, member and employee lifecycle, role and permission grants, reviews, safety, sales, finance, membership, content, configuration, analytics and audit |
| Operations Manager | Workload, task assignment, queue progress, escalations and service delivery |
| Verification Executive | Assigned profiles and evidence, photo review, decisions, notes and history |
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
