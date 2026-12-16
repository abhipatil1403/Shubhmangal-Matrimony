# M02 database reconciliation

The sources of evidence are the [immutable SQL archive](../supabase/history/README.md), the founder's handover, and the hosted privilege preflight. The counts below were verified in the archive. Hosted definitions, counts, migration history and settings await a cleared privilege gate and a read-only inventory.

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

### Founder decision before resuming

1. **Review the shared grants.** Have the founder or Supabase confirm which inherited large-object grants can be narrowed in this managed database and which roles depend on them. Assess the effects of changes to `PUBLIC` before approving a forward change. Re-run the privilege preflight before collecting inventory. Keep the audit login on the dedicated least-privilege role.
2. **Use redacted evidence if hosted grants cannot be narrowed.** Authorise a founder-provided, schema-only export and a redacted settings and privilege summary through an approved metadata channel. Exclude credentials, customer data, Auth records, private objects and migration statement bodies. Record evidence gaps explicitly. This route needs no new hosted project.
3. **Keep promotion separate.** Review archived drift, a reproducible clean-install draft and each forward fix on an isolated baseline. Obtain founder approval before promoting or applying any migration or changing Auth, Storage, registration or delivery settings.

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

## Read-only evidence collection

1. Have the founder provision a dedicated audit login with catalog visibility and only the necessary metadata access. Where permitted, use column-specific reads on the two-bucket metadata fields and `supabase_migrations.schema_migrations.version`. Skip those optional sections if permissions are unavailable. The audit needs no read grant on member records or Auth users, and no administrator or service-role login.
2. Use a local libpq service called `shubhmangal_audit` with the endpoint from Supabase Connect, `sslmode=verify-full`, the project CA, and a password file outside Git. Use the direct login or the session-pooler login `shubhmangal_audit.PROJECTREF`. The password file is plaintext protected by local file permissions. Restrict it to your Windows user. [Supabase connection guide](https://supabase.com/docs/guides/database/connecting-to-postgres) · [PostgreSQL password files](https://www.postgresql.org/docs/current/libpq-pgpass.html)
3. From the repository root, point `PGSERVICEFILE` at your local profile. If using the Windows helper, the location is shown below. Clear inherited `PGPASSWORD` and `PGHOSTADDR` from the audit shell. Review the privilege output privately before recording a redacted summary.

```powershell
$auditFolder = Join-Path $env:APPDATA 'postgresql/shubhmangal-audit'
$env:PGSERVICEFILE = Join-Path $auditFolder 'pg_service.conf'
Remove-Item Env:PGPASSWORD, Env:PGHOSTADDR -ErrorAction SilentlyContinue
$auditConnection = 'service=shubhmangal_audit sslmode=verify-full gssencmode=disable'
psql -XqAtw -d $auditConnection -f supabase/audit/role_privileges.sql -o (Join-Path $auditFolder 'role-review.ndjson')
```

Run the inventory only after the privilege gate clears.

```powershell
psql -XqAtw -d $auditConnection -f supabase/audit/inventory.sql -o (Join-Path $auditFolder 'schema-review.ndjson')
```

The [role check](../supabase/audit/role_privileges.sql) rejects a different login. It reports reachable roles, database and schema creation, ownership, effective table and column grants, sequence mutation permissions, callable privileged or volatile routines, selected catalog mutators and parameter grants, and explicit or default `PUBLIC` grants. Treat unexpected ownership, elevated membership, persistent DDL/DML, sensitive record reads, or callable routines with unreviewed side effects as blockers. `PUBLIC` may grant CONNECT, TEMP or catalog routine execution independently of explicit role grants. Report TEMP separately from permanent writes, and review any large-object mutation privileges before certifying a role as read-only. A read-only session is an extra guard, not evidence of the role's underlying privileges.

The [inventory query](../supabase/audit/inventory.sql) uses a single read-only snapshot of columns and defaults, constraints, indexes, sequence definitions, policies, ACLs, function definitions and owners, triggers, and exact optional bucket and tracking metadata. It does not read application records, auth records, migration statement bodies or Storage objects. Keep its raw output local. Even schema definitions can contain private identifiers or embedded secrets. Report each difference with archived evidence, a redacted live definition, impact, and proposed disposition. Obtain separate redacted Auth and API settings evidence from the founder. [PostgreSQL read-only transactions](https://www.postgresql.org/docs/current/sql-set-transaction.html)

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
