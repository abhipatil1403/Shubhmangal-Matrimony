# Shubhmangal Matrimony

Shubhmangal Matrimony is a founder-operated, Android-first platform for self-declared Lingayat adults. Development has a ₹0 budget.

Read the [engineering contract](AGENTS.md) and [project handover](docs/PROJECT.md) before making changes.

| Document | Use |
| --- | --- |
| [Development guide](docs/DEVELOPMENT.md) | Tooling, local checks, Git workflow and Android foundation acceptance criteria |
| [Design guide](docs/DESIGN.md) | Approved assets, visual direction, accessibility and localisation |
| [Security guide](docs/SECURITY.md) | Trust boundaries, sensitive data, approval gates and test requirements |
| [API inventory](docs/API.md) | Supabase client boundary and candidate RPCs awaiting reconciliation |
| [SQL archive](supabase/history/README.md) | Historical evidence and read-only reconciliation scope |
| [Backlog](docs/BACKLOG.md) and [changelog](CHANGELOG.md) | Work order and milestone history |

The bootstrap establishes the documentation and toolchain baseline. The native Kotlin/Jetpack Compose app and its Gradle wrapper are the next implementation slice. Use the existing Supabase project for eventual integration with email/password authentication. Keep the archived SQL outside migration tooling and obtain founder approval before any remote database change or production deployment.
