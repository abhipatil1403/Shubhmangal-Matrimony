# Founder console

This isolated React workspace manages profile-review access. It signs in through GoTrue with email, password, and an enrolled TOTP authenticator. The database requires AAL2, a confirmed email, an active account, and an explicit founder operator entry on every request. A staff account must have a roster entry, confirmed email, a password, and verified TOTP before the founder can grant the verifier role.

## Isolated setup

1. Use a disposable loopback GoTrue and PostgREST stack with the earlier application candidates and [the founder candidate](../../supabase/candidates/20261217000600_founder_staff.sql). Expose only the `public` schema through PostgREST.
2. Create synthetic founder and staff Auth users, confirm their emails, and enroll verified TOTP using GoTrue. Through the isolated database administrator, insert the exact synthetic founder Auth UUID into `security.founder_operators` and approved staff Auth UUIDs into `security.staff_review_roster`.
3. Verify there is exactly one `security.roles` row with code `verifier`, one `security.permissions` row with code `profile_review`, and one mapping from that role to that permission. The verifier role must carry only that one permission. If the fixture lacks the role, permission or mapping, create the missing records through the isolated administrator before opening the console.
4. Run `npm ci` and `npm run dev` in this directory. Open `http://127.0.0.1:4177`. The loopback defaults are Auth on port `55431` and REST on port `55436`. Override them with `FOUNDER_LOCAL_AUTH_URL` and `FOUNDER_LOCAL_REST_URL` when using a separate fixture.

The console checks the selected account's UUID, current assignment ID and state token. Revoke waits for authorized in-flight reviews and releases any open assignment to the queue. A revoked staff member's existing access token can no longer open profile-review data. The assignment changes, release and profile transition are audited. Founder and staff provisioning remain explicit administrator operations, unavailable through public signup and browser RPCs.

The Vite proxy serves isolated development only. Founder approval, a separately validated production gateway and hosted Auth verification are required before production bootstrap. The candidate seeds no identities, roster or permissions.

## Public enquiry triage

Install the [isolated enquiry intake candidate](../../supabase/candidates/20261217000800_public_enquiries.sql) and the [founder enquiry candidate](../../supabase/candidates/20261217001000_founder_enquiries.sql) in candidate order. Use the founder console's **Public enquiries** workspace or open `http://127.0.0.1:4177/?workspace=enquiries` to sign in directly to triage. The queue uses the existing founder operator allowlist and TOTP AAL2. Its summaries omit contacts and messages. Opening a specific enquiry retrieves its details and records an audit event.

Closing an enquiry or marking it do not contact updates the linked lead. The console checks the status and version captured when the enquiry was opened before saving a decision. It records the change in lead activity and the audit log. This workspace has no outbound messaging or staff assignment actions. Hosted rollout requires separate approval, the hosted Auth checks, and the production intake and console gateways.

## Browser regression

Install the pinned dependencies in both web workspaces. Start `python -B supabase/tests/auth_mail_smoke.py --android-fixture` from the repository root and run the console dev server. Set `FOUNDER_SMOKE_DB` to the fresh unpublished `sm-auth-…-db` container and `FOUNDER_BROWSER_PATH` to a local Chrome or Chromium executable. Run `npm run test:browser` from this workspace. The test installs the candidate, provisions only synthetic accounts on that fixture, and exercises sign-in, TOTP, grant, revoke and staff-token denial. Dispose of the fixture after the run. The script requires a fresh stack with no founder candidate installed.

Set `FOUNDER_SMOKE_ENQUIRIES=1` before running the browser regression to also exercise a synthetic intake, private queue and detail, a stale decision and a persisted do-not-contact transition.
