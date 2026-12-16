# Shubhmangal Matrimony public enquiry site

The site introduces Shubhmangal Matrimony and provides an enquiry form in English, Marathi and Kannada. It uses the approved transparent wordmark and welcome artwork without altering the source assets. The form collects a reply email, optional name, topic, message and explicit consent to use the details for a reply.

## Run and verify locally

Use Node 22.16+, Python 3.11+ and the cached PostgreSQL 17 and PostgREST images used by the [isolated test tooling](../../supabase/tests/auth_mail_smoke.py).

1. In `apps/web-public`, run `npm ci`, `npm test` and `npm run build`.
2. From the repository root, run `python -B apps/web-public/smoke/enquiries.py --sql-only` for the SQL checks. The script creates a uniquely named disposable PostgreSQL container without publishing a database port. It uses no hosted database, Auth service or Storage service.
3. From the repository root, run `python -B apps/web-public/smoke/enquiries.py` for the real website gateway and PostgREST check. The script starts PostgREST on `127.0.0.1:55876` and the local Vite gateway on `127.0.0.1:4180`. It generates its own short-lived credentials and removes the temporary services when it finishes. Add `--browser` with the path to an installed Chromium executable to exercise the actual form, translations and responsive layout. Synthetic screenshots are saved under the ignored `test-results/` directory.

`npm run preview:design` shows the page without the fixture. `npm run dev` enables the loopback intake gateway and requires the disposable fixture's `PUBLIC_ENQUIRY_FIXTURE_TOKEN` in the server process environment. The smoke runner provides it without printing or storing it. Use `@example.test` addresses and synthetic messages in the fixture.

## Intake boundary

The browser submits to `POST /api/enquiries` on the same origin. The gateway allowlists the method and origin, validates the body and explicit consent, bounds size and intake attempts, and sends a fixed command to the gateway-only RPC. It returns a receipt containing only `received`. The database writes one CRM lead and a separate, RLS-protected enquiry detail atomically, records the specific consent version and bounds the number of enquiries per reply address and across the fixture. Retries of the same request are idempotent. The client's submitted details stay in the current form until a receipt arrives. [Isolated SQL candidate](../../supabase/candidates/20261217000800_public_enquiries.sql)

The only credentialed path in this workspace is the isolated gateway. The disposable token and SQL candidate require the fixture issuer. The browser receives no service credential. Anonymous and member roles have neither the intake grant nor a customer read route. A CRM staff workspace requires a dedicated, audited permission for access to enquiry details and is pending review.

Before publication, choose a reviewed constrained gateway identity and a production anti-abuse control that remains effective across application instances and behind the approved proxy. Agree retention, deletion, consent wording and translations, response ownership, access audit and independently verified hosting settings. The isolated token, synthetic address allowlist and loopback server are confined to tests. Hosted database changes, site publication, domain changes and any expenditure require separate founder approval.
