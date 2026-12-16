# Security and privacy

## Trust boundaries

- The app uses Supabase email/password Auth, a publishable key and member access tokens. Service-role or secret keys, database credentials, signing keys and local settings stay out of the app and Git. Keep passwords, tokens, identity data, chats and private media URLs out of logs and crash reports.
- The server derives identity from the session and enforces active-account, ownership, adult eligibility, voluntary community declaration, consent, privacy, block and staff checks as applicable. Treat client inputs, including profile IDs and role assertions, as untrusted.
- Expose only the required public RPCs. Keep sensitive schemas private, require RLS, and deny direct client writes to sensitive data. Verify function owners, least-privilege grants and explicit safe `search_path` for `SECURITY DEFINER` functions. Staff access requires MFA, scoped RBAC and an audit trail. Staff cannot elevate their own roles.
- Discovery excludes exact birth dates, contact details and identity documents. Keep member media and verification documents in private buckets with authorised delivery. Verify that blocking works in both directions and overrides interactions and grants, including revocation and the lifetime of issued media access.
- Keep state changes atomic. Test duplicate requests, stale versions and races across interests, messaging, blocks, consent and publication. Review explicit response fields before exposing them to the app.

## Before backend integration

With authorised access, reconcile live metadata and dashboard settings against the archive through read-only inspection. Capture redacted evidence and stop on unexpected schema or credential issues. Confirm Auth settings for email confirmation and recovery, API schema exposure, grants, policies and bucket visibility. See the [archive reconciliation notes](../supabase/history/README.md).

Use an isolated test environment with synthetic data to check anonymous denial, two users' cross-account reads and writes, underage and restricted accounts, current and withdrawn consent, staff claims, media access and block races. Structural catalog checks alone cover none of those runtime interactions. Founder approval is required for remote database changes and production deployment.

Production launch also requires founder review of policy copy, data retention and deletion handling, and the support and privacy-request workflow.
