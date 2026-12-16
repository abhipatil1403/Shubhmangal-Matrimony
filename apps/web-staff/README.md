# Shubhmangal staff verification workspace

The React and TypeScript workspace signs in through isolated Supabase Auth using email and password and steps up with an enrolled TOTP factor. The server requires an active account, a confirmed email, password and TOTP authentication methods, AAL2 and the `profile_review` permission. Eligible staff can claim a submitted profile, open their assignment and approve or request a structured correction. Approval activates eligible profiles while preserving the member's privacy choices.

## Run locally

Use Node 22.16+ and `npm ci`. Start the disposable fixture from the repository root with `python supabase/tests/auth_mail_smoke.py --android-fixture`. Wait for Auth on `55431`, Mailpit on `55434` and PostgREST on `55436`. The fixture uses cached free Docker images, loopback ports and synthetic users. Use a fresh fixture for browser checks.

The disposable database needs the member submission and staff review candidates, following member entry and drafts. Verify the database container name from `docker ps` and use its exact `sm-auth-<run>-db` name as `$env:STAFF_SMOKE_DB`. If the fixture version did not load the candidates, pipe each file below into that disposable database and reload the isolated schema cache. Keep candidate execution confined to the disposable instance.

```powershell
Get-Content -Raw supabase/candidates/20261217000300_member_submission.sql | docker exec -i $env:STAFF_SMOKE_DB psql -Xqw -h 127.0.0.1 -U postgres -d shubhmangal_m02_test -v ON_ERROR_STOP=1
Get-Content -Raw supabase/candidates/20261217000400_staff_review.sql | docker exec -i $env:STAFF_SMOKE_DB psql -Xqw -h 127.0.0.1 -U postgres -d shubhmangal_m02_test -v ON_ERROR_STOP=1
docker exec $env:STAFF_SMOKE_DB psql -Xqw -h 127.0.0.1 -U postgres -d shubhmangal_m02_test -v ON_ERROR_STOP=1 -c "NOTIFY pgrst, 'reload schema'"
```

From `apps/web-staff`, run `npm run dev` and visit `http://127.0.0.1:4175`. The proxy only forwards the review RPCs and staff Auth calls to the direct loopback services. The browser keeps each access token in memory until expiry or sign-out and discards refresh tokens. Reopening or refreshing the page requires password and TOTP again. Use a synthetic confirmed account with an enrolled authenticator and a role granting `profile_review`.

Run `npm run dev -- --mode photo-fixture` for an isolated stack that includes the private-photo candidate and worker. This mode points to Auth `55441`, REST `55446` and Storage `55437` by default. It adds only scoped list and moderation RPCs and the authenticated read route for a normalized JPEG path. Staff can load a photo explicitly and approve or reject it after it renders. The app holds a preview in memory and revokes it on close, navigation, sign-out, tab hide, or after at most one minute. The activation decision remains subject to server-side eligibility, consent, private-photo and role checks.

## Validation

Run `npm run build` for type checking and bundling and `npm test` for the client contracts. With the Vite dev server and the disposable stack running, set `STAFF_SMOKE_BROWSER` to an installed Chrome or Edge executable and run `npm run test:browser`. The runner checks the Docker port mappings before seeding synthetic accounts and requires the review queue to start empty. It verifies actual Mailpit confirmation, TOTP, server denial of password-only and wrong-role access, browser correction and activation, member-visible outcomes and clear browser storage on reload. It seeds an approved private photo metadata record in the disposable database to exercise the existing publication guard. Set `STAFF_SMOKE_SCREENSHOTS=1` to save desktop and narrow browser screenshots to the ignored `test-results/` directory.

To verify the real Storage and browser path independently of the Android fixture, run `python -B supabase/tests/photo_storage_smoke.py --alternate --keep --worker tools/photo-worker/photo_worker.py` from the repository root. When it reports readiness, use the exact `sm-photo-<run>-db` container from `docker ps` for `STAFF_SMOKE_DB`. Run the alternate Vite proxy from `apps/web-staff` in a separate PowerShell session.

```powershell
$env:STAFF_LOCAL_AUTH_URL = 'http://127.0.0.1:55461'
$env:STAFF_LOCAL_REST_URL = 'http://127.0.0.1:55466'
$env:STAFF_LOCAL_STORAGE_URL = 'http://127.0.0.1:55457'
npm run dev -- --mode photo-fixture --port 4176
```

In the browser smoke terminal set `STAFF_SMOKE_PHOTOS=1` and run `npm run test:browser` with the named database and installed browser. This mode uploads two generated JPEGs as a synthetic member, waits for the worker, checks staff preview and blob revocation, moderates both photos from the workspace, and confirms the member can see the results. Stop the disposable fixture when the checks finish.

Hosted serving, permission assignment, factor enrollment and staff recovery need their respective approved production workflows. This workspace contains the verification role surface.
