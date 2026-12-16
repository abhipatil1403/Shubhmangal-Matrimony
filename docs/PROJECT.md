# Product and architecture handover

Shubhmangal Matrimony serves self-declared Lingayat adults in India, with English, Marathi and Kannada support. A Pune-based solo founder is restarting an offline business. Assume zero active profiles and require fresh consent before publishing any legacy profile. The product domain is `shubhmangalmatrimony.com`. [GitHub repository](https://github.com/abhipatil1403/Shubhmangal-Matrimony)

## Member and founder workflows

- Member navigation is Discover, Search, Interests, Chats and Profile. Members sign in with email and password. Unconfirmed email is limited to isolated development. Production registration requires a verified email and recovery flow. SMS OTP is outside scope.
- Self-onboarding captures date of birth, voluntary community declaration, location, education, work, family, lifestyle, introduction, photos, partner preferences, privacy choices and consent. Authorised adult family delegation is deferred.
- Profiles move from draft to submitted and review, then to approval and activation, correction or rejection. The lifecycle also includes pause, suspension, match found and deletion. Founder review, reports, verification, support and privacy requests require audited, scoped staff access and MFA.
- Discovery shows approved, active, discoverable profiles using deterministic eligibility, bilateral preferences and explainable ranking. Accepting an interest enables chat by mutual agreement. Blocks override communication and sharing grants. Photo and contact sharing require consent.

## Architecture and costs

- Build the native Kotlin/Jetpack Compose Android client with customised Material 3, Navigation Compose, ViewModels, unidirectional state, coroutines and StateFlow. Follow the stack in [AGENTS.md](../AGENTS.md) and introduce dependencies as corresponding features need them.
- Use the existing Supabase Auth, PostgreSQL, public RPCs and private storage. The Android member app, public website and unified React/TypeScript founder and employee console share authorised backend contracts. Scope future Realtime subscriptions to the feature. Track dependencies and acceptance evidence in the [production readiness matrix](PRODUCTION-READINESS.md).
- Use free tiers and open-source tooling within ₹0. Monitor quotas when adding services or CI. Direct debug APK testing is the initial distribution path. Play registration, domain renewal, paid services and any other expenditure require founder approval. Membership activation and payments are deferred.
- The founder reported 98 RLS-enabled tables, 37 policies, 24 public `sm_` RPCs with authenticated execute and anonymous access denied, and two private buckets. These were structural observations. Live settings, schema and runtime behaviour still need verification. See the [API inventory](API.md) and [security guide](SECURITY.md).
