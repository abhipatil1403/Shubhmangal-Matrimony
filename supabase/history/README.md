# SQL archive

These scripts were supplied from manual setup. Exact applied contents and order are unknown. Script 04 followed failed attempts. The consolidated core includes the work from 06B, so standalone 06B and failed consolidated drafts were excluded. Keep these files out of automatic deployment and never replay them against any database.

## Reconciliation checklist

1. Using authorised read-only access, record the server version, migration metadata and exposed schemas. Inspect table RLS, policy definitions, function signatures and definitions, owners and grants, Auth settings and private bucket metadata. Collect schema metadata only and omit credentials, row data and private media from committed evidence.
2. Compare those findings with the archive and handover. Record confirmed matches, missing items, drift and unknown provenance. The reported table, policy and RPC counts are comparison points.
3. Stop on unexpected schema or credential issues. Agree on a reviewed clean-install baseline for an isolated environment, then run functional tests with synthetic accounts and profiles. Keep applied SQL immutable and make future changes through forward migrations. Obtain founder approval before any remote migration.

See the [security guide](../../docs/SECURITY.md) for test coverage and the [API inventory](../../docs/API.md) for candidate client endpoints.
