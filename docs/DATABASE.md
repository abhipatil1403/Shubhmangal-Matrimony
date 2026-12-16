# M02 database reconciliation

The sources of evidence are the [immutable SQL archive](../supabase/history/README.md), the founder's handover, and the hosted privilege preflight. The counts below were verified in the archive. Hosted definitions, counts, migration history and settings await the approved founder export and dashboard summary.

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
3. Inspect the CSV locally. The query withholds entire records when a key or definition resembles a credential, contact address or hosted project endpoint. This is a heuristic screen. Check function and view definitions, defaults, policies, triggers and grant identities for credentials or private identifiers the screen missed. Keep any additional redacted copy separate from the original. If you confirm a credential, share only the affected object name if safe and handle rotation separately. Put the [Auth settings summary](AUTH.md#founder-dashboard-checklist) in the same private folder.
4. Send only the absolute paths to the reviewed CSV and summary in the Codex conversation. Keep the SQL Editor query private. Use an approved private file share if the files are on a different machine. Before producing a Git diff, inspect the export locally again and check all remaining definition text. Commit only a redacted report with the drift, security impact and proposed disposition. Keep both raw and reviewed exports outside Git.

The catalog scope covers the 12 archived application schemas, non-extension relations and application routines in `public`, the relevant Storage relations and policies, and Auth/Storage triggers tied to application code. It includes owners, direct/default grants, API-role memberships and effective routine execution. Compare the [Data API's exposed schema list](https://supabase.com/docs/guides/api/using-custom-schemas) separately. A missing or withheld definition stays unverified.

The earlier [libpq privilege check](../supabase/audit/role_privileges.sql) and [libpq inventory](../supabase/audit/inventory.sql) are reference tools. The founder export does not use that connection. It was validated on disposable PostgreSQL 18 under an explicit read-only transaction with synthetic catalog fixtures. The hosted export still awaits the founder's run.

## Proposed migration strategy

1. After live reconciliation, capture application schema definitions privately and in normalized order. Review types, sequences, defaults, extensions and dependency order. Include only reviewed project-owned triggers and policies on managed Auth and Storage objects. Treat reference seed rows, bucket configuration and the existing-user backfill as separate decisions. Exclude account rows, identities, private objects, secrets, and runtime sequence values.
2. Draft one clean-install baseline for an empty, isolated Supabase environment. Compare its schema and privileges against the verified source and document intentional differences. Keep any drafts under `supabase/drafts/` until review. The [discovery eligibility draft](../supabase/drafts/discovery-eligibility.sql) demonstrates a forward fix. It rolls back by design and does not establish a baseline.
3. Test the clean install and every proposed forward change on disposable synthetic data. Review ownership and grants, RLS, SQL definitions, Auth and Storage integration, lock order, duplicate requests and rollback strategy. Adopt timestamped forward-only migrations after founder approval. Never mark migrations applied or repair hosted history based on archive names. [Supabase migration diff engines](https://supabase.com/docs/guides/local-development/diff-engines)

## Isolated database tests

The local Supabase CLI is 2.15.5, PostgreSQL is 18.1, and Docker client is 27.5.1. The Docker daemon was unavailable at inspection. A disposable PostgreSQL catalog check can validate the audit tooling, while functional Supabase tests require the approved application and managed-schema baseline.

Run [security.sql](../supabase/tests/security.sql) only on an empty local Supabase test database named `shubhmangal_m02_test`. Point directly to loopback and the dedicated local test port. Sign in using the local fixture owner with a local-only password file. The suite rejects other database names and existing Auth users, uses synthetic addresses, and rolls back fixtures.

```powershell
psql -Xw -v ON_ERROR_STOP=1 -d 'host=127.0.0.1 hostaddr=127.0.0.1 port=54322 dbname=shubhmangal_m02_test user=postgres connect_timeout=5 sslmode=disable' -f supabase/tests/security.sql
```

The suite covers anonymous and PUBLIC execution, account synchronisation, ownership, invalid and underage creation, discovery field privacy, blocking, interest/message replay, conversation authorisation, private Storage metadata and staff assignment. Its SQL role simulation does not verify JWT handling over HTTP. Also test signed media and Storage delivery over HTTP, MFA/AAL and Auth session flows, and two-session races for accept/accept, duplicate sends, block/send and state revocation. Assert one connection and conversation, one message for a retry identity, and no interaction that starts after a block or restriction commits. Those end-to-end and concurrent tests remain pending along with the reconciled baseline.
