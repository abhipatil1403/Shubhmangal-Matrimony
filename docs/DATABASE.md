# M02 database reconciliation

The evidence includes the [immutable SQL archive](../supabase/history/README.md), the hosted privilege preflight, the founder's screened SQL Editor export, and the founder's [Auth checklist](AUTH.md#founder-dashboard-evidence). The export reported PostgreSQL 17. The live audit connection remained gated.

| Object | Archive | Founder handover |
| --- | --- | --- |
| Application schemas | 12 | — |
| Application tables and explicit RLS enables | 98 and 98 | 98 and 98 |
| Policies | 36 member read policies and 1 restrictive Storage policy | 37 |
| Public `sm_` functions and internal helpers | 24 and 5 | 24 public RPCs |
| Private bucket definitions | `profile-media` and `verification-private` | Same two buckets |
| Indexes and triggers | 14 explicit index statements, plus constraint-backed indexes, and 1 Auth insert trigger | Auth account synchronisation reported |

The archive separates account identity and delegated access, reference catalog, profiles and preferences, consent and audits, interests and blocks, conversations and messages, photo and verification metadata, staff roles, support, notifications, and deferred billing. Supabase manages its Auth and Storage schemas. The client boundary is Supabase Auth, approved public RPCs and server-authorised private media. Confirm actual PostgREST schema exposure separately from catalog grants.

## Hosted privilege preflight · 16 December 2026

The dedicated `shubhmangal_audit` login connected successfully through the local libpq service. The client confirmed SSL with `sslmode=verify-full` and the configured CA. PostgreSQL confirmed an explicitly read-only transaction and a read-only session default. The catalog checks found only the dedicated role, with no elevated role attributes, database creation capability, application object ownership, effective schema creation grant, direct table or column write grant, or sequence mutation grant in the inspected scope. [PostgreSQL TLS verification](https://www.postgresql.org/docs/current/libpq-ssl.html)

**Gate result · blocked.** The role inherits `PUBLIC` execution on six PostgreSQL large-object routines, including creation routines for persistent objects. This exceeds the approved metadata-only role boundary even with the current session default. The audit invoked none of those routines. It stopped after the privilege preflight and before inventory collection. [PostgreSQL privileges](https://www.postgresql.org/docs/current/ddl-priv.html) · [PostgreSQL large-object functions](https://www.postgresql.org/docs/current/lo-funcs.html)

The scoped preflight also found 110 `PUBLIC` ACL entries across database, schema, relation and routine objects. These included database CONNECT and TEMPORARY and SELECT on two extension statistics views. The role lacked USAGE on the statistics views' schema, so the preflight found no usable access through those grants. The only non-catalog routine flagged for manual review was the non-definer `moddatetime` trigger helper. No customer rows, application definitions, bucket inventory, migration ledger or Auth settings were collected. Raw privilege evidence stayed in the private local audit directory. [PostgreSQL moddatetime](https://www.postgresql.org/docs/current/contrib-spi.html)

### Founder decision

The founder approved a redacted, schema-only export through the Supabase SQL Editor with a separate Auth settings summary. This route uses the existing project. The `shubhmangal_audit` connection is gated pending resolution of the privilege concern. Changes to PostgreSQL system grants or shared `PUBLIC` permissions are outside the approved route. Any hosted migration or permission change requires separate founder approval.

## Archive provenance

| File | What the evidence supports |
| --- | --- |
| 01–03 | Foundation, extended profiles, and private media. Script 04 describes them as verified predecessors. Application method, exact deployed bodies and ordering remain unconfirmed. |
| 04 | Candidate remaining schema after failed attempts. It repeats bucket settings, backfills account rows and replaces the Auth trigger. These operations make replay inappropriate. Exact drift and failed-attempt residue are unknown. |
| 05 | Restrictive grants, helpers, explicit RLS enables, member read policies and the Storage guard. Check effective privileges as well as statements. |
| 06A | Candidate account and self-profile RPCs. |
| Consolidated core | Candidate onboarding, discovery, blocks and support RPCs. It subsumes the omitted standalone 06B. |
| 06_07 | Candidate interaction and messaging RPCs, helpers, and structural checks. The filename describes a grouping. It does not establish application order. |

Failed drafts and standalone 06B are not present. A structural-count match cannot establish that a file ran as written. SQL Editor changes may be absent from CLI migration history. No migration checksum, file ordering, or live drift has been inferred from counts.

## Founder export through SQL Editor

1. In the existing production project's **SQL Editor**, open a new query, paste the complete [founder schema export](../supabase/audit/founder-schema-export.sql), and run it once. This single SELECT reads catalog metadata and, if available, only configuration columns for the two expected private buckets and version numbers from the migration ledger. It reads no customer rows, Auth users or sessions, Storage object contents, stored migration statements, or live sequence values.
2. Use **Export → Download as CSV** on the results. Save `shubhmangal-m02-schema.csv` in a private local folder outside this repository and outside any shared or synchronised folder. Keep the CSV as downloaded because spreadsheet apps can truncate large JSON cells. Each row is a section with `item_count`, `withheld_count`, and a JSON `records` array. The manifest reports missing expected schemas and whether bucket or migration metadata was available. [Supabase SQL Editor export](https://github.com/orgs/supabase/discussions/45749)
3. Inspect the CSV locally. The query withholds entire records when a key or definition resembles a credential, contact address or hosted project endpoint. This is a heuristic screen. Check function and view definitions, defaults, policies, triggers and grant identities for credentials or private identifiers the screen missed. Keep any additional redacted copy separate from the original. If you confirm a credential, share only the affected object name if safe and handle rotation separately. Put the [Auth settings summary](AUTH.md#remaining-dashboard-checks) in the same private folder.
4. Send only the absolute paths to the reviewed CSV and summary in the Codex conversation. Keep the SQL Editor query private. Use an approved private file share if the files are on a different machine. Before producing a Git diff, inspect the export locally again and check all remaining definition text. Commit only a redacted report with the drift, security impact and proposed disposition. Keep both raw and reviewed exports outside Git.

The catalog scope covers the 12 archived application schemas, non-extension relations and application routines in `public`, the relevant Storage relations and policies, and Auth/Storage triggers tied to application code. It includes owners, direct/default grants, API-role memberships and effective routine execution. Compare the [Data API's exposed schema list](https://supabase.com/docs/guides/api/using-custom-schemas) separately. A missing or withheld definition stays unverified.

The earlier [libpq privilege check](../supabase/audit/role_privileges.sql) and [libpq inventory](../supabase/audit/inventory.sql) are reference tools. The founder supplied the evidence through SQL Editor. The export query was validated on disposable PostgreSQL 18 under an explicit read-only transaction with synthetic catalog fixtures.

## Reconciled founder export

The supplied CSV section counts and withholding flags passed validation. Credential-pattern screening and a parsed definition review preceded this report. The report contains a summary. The private CSV, live routine bodies and generated local fixture stay outside Git.

| Evidence | Result |
| --- | --- |
| Application schema | The archive and export have the same 12 application schemas, 98 application tables and 528 columns. Compared types, nullability, and defaults matched after normalising PostgreSQL aliases and implicit literal casts. All 98 tables have RLS enabled, with FORCE RLS off. |
| Constraints and indexes | 387 application constraints visible in the first export matched the archive after normalising equivalent expressions. The founder's [narrow follow-up](M02-RELEASE.md#acceptance-evidence) confirmed the two withheld `billing.store_products` constraints and the backing index, bringing the matched application constraint count to 389. All 14 explicitly archived application indexes matched. The remaining withheld item, `storage.objects.path_tokens`, is managed by Supabase and outside the application baseline. |
| Routines, policies and trigger | All 24 `sm_` RPCs, five internal routines and 37 policies matched the archived definitions. The Auth account-sync trigger matched and is enabled. The 29 application routines are SECURITY DEFINER with an explicit empty search path. The export also shows the platform `public.moddatetime()` trigger helper outside the application archive. |
| Access | All 24 application RPCs have authenticated EXECUTE and no anonymous or PUBLIC EXECUTE in the export. No client write grants were found on application relations. Supabase-managed Storage ACLs include client table privileges, and the archived restrictive policy still protects both application buckets. Hosted default ACLs give anonymous and authenticated roles broad rights on future `public` objects for existing creators. The application archive does not define these defaults. |
| Storage and migration history | `profile-media` and `verification-private` are private and match the archive's MIME allowlists and 10 MiB limits. The migration ledger was unavailable, so deployment order and history remain unverified. The dashboard's Data API exposure, actual object delivery and signed-link behaviour require separate verification. |

## Proposed migration strategy

The [M02 release review](M02-RELEASE.md) contains the narrow billing query, clean-install and guarded forward candidates, read-only verification and compensating rollback.

1. Review the clean-install candidate in this order: Supabase-managed schemas, application schemas, tables and visible defaults, non-FK constraints, foreign keys and explicit indexes, functions, RLS and ACLs, then the application Auth trigger and Storage policy. Select application reference seeds and private bucket configuration explicitly. Existing-user backfill is a separate rollout operation. Exclude real rows and Supabase-managed infrastructure from the baseline.
2. The checked-in clean-install baseline includes both confirmed billing constraints. Its app-owned Storage policy and bucket configuration use the managed Storage tables supplied by Supabase. It passed isolated installation and is accepted for clean installs in isolation. Leave hosted ledger reconciliation open until evidence is available.
3. Review the [consolidated rollback-only hardening draft](../supabase/drafts/reconciled-security-hardening.sql) separately from the baseline. It removes direct anonymous and authenticated defaults on future `postgres`-created `public` tables, sequences and routines, and tightens discovery. The draft leaves existing grants, shared PUBLIC privileges, other object creators and managed schemas outside its scope. Future application routines still need explicit per-routine ACLs. Founder approval is required before promoting a clean-install baseline or applying any forward change. [Supabase migration diff engines](https://supabase.com/docs/guides/local-development/diff-engines)

## Isolated database tests

The native environment used a disposable PostgreSQL 18.1 cluster bound to loopback and the [managed-boundary fixture](../supabase/test-fixtures/managed_boundary.sql). The fixture supplies synthetic Auth and Storage tables and a test `auth.uid()`. The follow-up started Docker and used CLI 3.6.0 for the isolated PostgreSQL 17.12 Supabase stack. SQL tests also passed against its actual managed Auth and Storage schemas. See the [release review](M02-RELEASE.md#isolation-and-compatibility) for the CLI and service health limitations.

Run [security.sql](../supabase/tests/security.sql) only on an empty local Supabase test database named `shubhmangal_m02_test`. Point directly to loopback and the dedicated local test port. Sign in using the local fixture owner with a local-only password file. The suite rejects other database names and existing Auth users, uses synthetic addresses, and rolls back fixtures.

```powershell
psql -Xw -v ON_ERROR_STOP=1 -d 'host=127.0.0.1 hostaddr=127.0.0.1 port=54322 dbname=shubhmangal_m02_test user=postgres connect_timeout=5 sslmode=disable' -f supabase/tests/security.sql
```

The baseline suite passed on the reconciled native fixture. It covers anonymous and PUBLIC execution, account synchronisation, ownership, invalid and underage creation, discovery field privacy, blocking, interest/message replay, conversation authorisation, private Storage metadata and staff assignment. The nonparticipant test confirmed the live-matched generic `P0001` denial. The draft standardises that denial as `42501`.

The [hardening suite](../supabase/tests/reconciled-hardening.sql) also passed. In the same isolated connection, feed the rollback-only draft's transaction body (omit only its final `ROLLBACK;`), followed by the suite. It checks direct default grants, stable chat denial, publication, bilateral age preferences, and current, withdrawn and ambiguous consent. It rolls back the draft and fixtures.

The [two-session runner](../supabase/tests/interaction_concurrency.py) passed on the same disposable fixture using local Python with psycopg. Run `python supabase/tests/interaction_concurrency.py PORT` with the fixture port. It verifies that concurrent retries return one interest and that a message send waiting on the blocking transaction is denied after the block commits. It removes its synthetic users and profiles; dispose of the cluster after testing. The final fixture had zero Auth users. End-to-end Auth, SMTP, JWT handling, Storage delivery, and accept/accept and account-restriction races remain release gates.

### Member onboarding and verification candidates

The isolated application candidate order after M02 hardening is member entry (`00100`), member drafts (`00200`), member submission (`00300`), staff review (`00400`), private member photos (`00500`), founder staff access (`00600`), guarded discovery (`00700`), public enquiry intake (`00800`), member interests (`00900`), founder enquiry triage (`01000`), member conversations (`01100`), optional Realtime message signals (`01200`) and community self-declaration (`01300`). The [database workflow](../.github/workflows/database-candidates.yml) runs each regression in that order. The Auth fixture runs actual GoTrue, Mailpit and PostgREST against disposable PostgreSQL. The photo fixture adds actual Storage with the private JPEG-only bucket and a local trusted worker. Native fixtures supply only the Storage and Realtime boundaries needed to exercise database authorisation independently.

`00300` changes the authenticated execution grants for five superseded onboarding write RPCs. The guarded replacements preserve self-ownership and add password-session, current consent and version checks. Hosted preflight must inspect callers and compatibility before promoting these candidates. `00500` introduces an application-owned photo reservation table and explicit policies for the existing bucket. It expects a separately configured private bucket with a 2 MiB JPEG-only limit. The candidate uses the Storage API for file operations and leaves managed tables and bucket settings under the platform's control. See the [API contracts](API.md#member-submission-and-staff-review).
