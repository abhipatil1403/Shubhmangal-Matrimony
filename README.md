# Shubhmangal Matrimony

Shubhmangal Matrimony is a founder-operated, Android-first platform for self-declared Lingayat adults. Development has a ₹0 budget.

Read the [engineering contract](AGENTS.md) and [project handover](docs/PROJECT.md) before making changes.

| Document | Use |
| --- | --- |
| [Development guide](docs/DEVELOPMENT.md) | Android setup, exact build commands, architecture and Git workflow |
| [Design guide](docs/DESIGN.md) | Approved assets, visual direction, accessibility and localisation |
| [Asset register](docs/ASSET-REGISTER.md) and [image prompts](docs/IMAGE-GENERATION-PROMPTS.md) | Founder artwork priorities, specifications and exact destinations |
| [Security guide](docs/SECURITY.md) | Trust boundaries, sensitive data, approval gates and test requirements |
| [API inventory](docs/API.md) | Reconciled RPC definitions, current restrictions and client integration gates |
| [Android screen inventory](docs/ANDROID-SCREENS.md) | Screen status, debug navigation and remaining production work |
| [Production readiness](docs/PRODUCTION-READINESS.md) | Ecosystem dependencies, staff workspace inventory and continuation |
| [Database reconciliation](docs/DATABASE.md) and [Auth preparation](docs/AUTH.md) | M02 evidence, audit setup, draft migration workflow and session requirements |
| [SQL archive](supabase/history/README.md) | Historical evidence and read-only reconciliation scope |
| [Backlog](docs/BACKLOG.md) and [changelog](CHANGELOG.md) | Work order and milestone history |

Open [apps/android](apps/android/settings.gradle.kts) as the Gradle project in Android Studio. With JDK 17 and SDK 36 available, run `./gradlew :app:assembleDebug :app:lintDebug :app:testDebugUnitTest` from that directory, or use `.\gradlew.bat` on Windows. The app opens to a branded welcome screen and supports system, light and dark appearance.

Use the existing Supabase project for eventual integration with email/password authentication. Keep the archived SQL outside migration tooling and obtain founder approval before any remote database change or production deployment.
