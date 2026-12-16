# M02 database release review

The founder approved isolated validation. The baseline belongs on a new isolated Supabase stack. The existing hosted project requires only the forward change, and only after separate approval.

| File | Purpose |
| --- | --- |
| [Billing metadata query](../supabase/audit/store-products-constraints.sql) | SQL Editor SELECT for the two withheld billing constraints and the unique index |
| [Clean-install candidate](../supabase/candidates/20261216000100_clean_install.sql) | Rebuilds the reconciled application schemas, routines, grants, reference seeds and app-owned Auth and Storage integration on an empty Supabase stack |
| [Read-only preflight and verification](../supabase/candidates/verify-hardening.sql) | Checks the RPC surface, default grants, routine hashes, and whether each current policy version is unambiguous |
| [Forward candidate](../supabase/candidates/20261216000200_security_hardening.sql) | Atomic, guarded rollout of the discovery, chat and direct default-ACL changes |
| [Compensating rollback](../supabase/candidates/rollback-security-hardening.sql) | Restores the two prior function bodies and exactly the captured direct default grants |

## Evidence still required

Run the billing query in the hosted SQL Editor and return its three structural rows. The archive expects a validated nondeferrable FK from `plan_version_id` to `billing.plan_versions(id)` with no action on update and delete, plus a nondeferrable unique constraint on `provider, product_code` backed by a ready, valid two-column btree index. The clean-install candidate models those definitions pending confirmation. If hosted evidence differs, amend and retest the candidate before approval.

The withheld `storage.objects.path_tokens` is in a Supabase-managed table. The application definitions and restrictive policy do not depend on it. Let the pinned local Storage stack install and upgrade its own table and supporting columns. The candidate adds the two bucket configurations and the application policy. The hosted migration ledger remains unavailable. Preserve it as-is.

## Isolation and compatibility

Create an unlinked local CLI project in a separate directory and use PostgreSQL 17. The database and API use test-only loopback ports. Install the clean-install candidate once into the empty local database. Keep local mail in Mailpit. Use synthetic users and objects. The native PostgreSQL workflow separately runs the SQL suites, race tests, forward apply and rollback without production credentials.

The installed CLI 2.15.5 rejected PostgreSQL 17. CLI 3.6.0 and Docker 27.5.1 provisioned the isolated Supabase PostgreSQL 17.12, Auth, PostgREST and Storage services. The CLI's umbrella start/reset remained incomplete with ancillary service health failures. After the managed schemas were ready, the candidate installed through the dedicated container's SQL socket. Baseline SQL, guarded apply, hardening assertions, rollback and reapply passed on the actual Supabase database. The loopback HTTP smoke passed for synthetic signup, password sign-in, account sync, authenticated member RPC use and anonymous RPC denial. It also checked rejection of the public Storage route for a probe path. The SQL suite separately verified that RLS hides synthetic private object metadata. The smoke did not send real email or verify signed media delivery. The PostgreSQL 17 GitHub job passed concurrent interest retry, single-winner acceptance and block-versus-send. [Database candidate CI](https://github.com/abhipatil1403/Shubhmangal-Matrimony/actions/runs/49782040051)

The forward change preserves all public RPC signatures and discovery's `id`, `display_name`, `age` and `city_id` fields. Discovery may return fewer rows when eligibility or consent is incomplete. Chat authorisation now reports `42501`. There are no shipped Android discovery or chat RPC call sites. Concurrent interest retries are idempotent. Concurrent acceptance creates one conversation and reports the existing unavailable outcome to the losing caller. An acceptance replay that returns the existing conversation needs a future contract change.

## Approval and execution sequence

1. Confirm the billing evidence and isolated results. Review the forward and rollback checksums, migration owner, rollout window and backup/recovery readiness using the current free configuration. Request written approval of the exact forward file at the reviewed commit. If restore readiness is unavailable, keep the rollout gated. The baseline stays confined to isolated environments.
2. Immediately before an approved rollout, run the read-only verification. Expect 24 RPCs, zero violations and 24 direct client default grants for `postgres` in `public`. The expected prior discovery body hash is `5ebcca86e7e507be03ca332911472a41` and the prior chat guard hash is `7fc1dbec50a03495d8f74ce83b041b53`. Expect one current terms version and one current privacy version before discovery is enabled. Resolve missing or tied policies through a separately reviewed content decision. Any unexplained drift stops the rollout.
3. Run the approved forward file as a single transaction under the authorised `postgres` migration role. Its before/after guards enforce body, owner, search path, RPC grants and default ACL conditions. Capture the outcome privately. Stop on error. Run read-only verification again. Expect 24 RPCs, zero violations, zero direct default client grants, and the replacement hashes declared in the forward file. Shared `PUBLIC` behaviour and defaults belonging to Supabase-managed owners are outside this change. Require explicit ACLs for every new RPC.
4. If the forward transaction fails before commit, it rolls back. If it commits and verification identifies a regression, halt dependent rollout and obtain approval for the compensating rollback. Check that no intervening change owns the affected functions or ACLs, then use the guarded rollback file. Recheck the original hashes and 24 direct grants. The rollback restores the prior discovery policy and therefore also restores the previous eligibility gaps. Keep discovery unavailable until a corrected fix is reviewed if those gaps cannot be accepted.

Hosted SMTP delivery, confirmation and recovery, redirects, passwordless denial, session behaviour, staff AAL2 and Data API exposure are mandatory before M04. M03 remains a design-system milestone and needs no backend activation.
