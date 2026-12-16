# Supabase Auth preparation

Hosted settings were unavailable for verification at this stage. Use the existing project. The database trigger inserts a matching account on Auth user creation. It does not itself prove email verification, restore a revoked session or enforce staff MFA. Verify its precise live definition, owner, grants, enabled state, and behaviour with isolated sign-up, email confirmation and recovery tests.

| Check | Isolated development | Production requirement |
| --- | --- | --- |
| Email and signup | Enable email/password only. Use the local mail sink with synthetic addresses. | Enable registration after confirmation and recovery pass staging-like checks. Require a password policy of at least 12 characters with password-manager support. |
| Confirmation and recovery | Test link expiry, repeat use, wrong app redirect and successful password reset in the local stack. | Require email confirmation, narrowly allowlisted HTTPS app links where the owned domain permits them, and verify reset and session revocation behaviour. |
| Sessions | Test cold restore, parallel refresh, expiration, logout and revoked accounts. | Verify the configured JWT expiry and refresh settings. Recheck database account state on protected requests and enforce the session limits available within the approved tier. |
| Other sign-in paths | Disable anonymous and phone sign-in. | Keep anonymous and phone providers disabled. No SMS or OTP service is needed for member credentials. |
| Staff access | Test isolated TOTP enrolment and AAL1 denial on staff actions when staff endpoints exist. | Require founder TOTP and server-side AAL2 plus scoped, audited RBAC. Test re-enrolment and recovery before granting staff privileges. |

Supabase's shared SMTP is for testing. It sends to project team addresses only and currently has a two-email-per-hour limit. It cannot support unrestricted production registration or recovery. A candidate ₹0 pilot path is an approved free transactional SMTP account on a domain the founder already controls. For example, at review time Brevo advertised up to 300 emails per day on its free tier, including transactional messages. Confirm plan terms, sending-domain DNS, quotas and handling of both confirmation and recovery before selecting or configuring it. If no safe zero-cost setup is available, keep public registration closed. [Supabase SMTP limitations](https://supabase.com/docs/guides/auth/auth-smtp) · [Brevo free plan](https://help.brevo.com/hc/en-us/articles/208580669-FAQs-What-are-the-limits-of-the-Free-plan)

## Future Android integration

The app receives only the project HTTPS URL and publishable key. Authenticate as the member and send the member's short-lived access token on protected calls. Keep database connection strings, role passwords, management tokens, service-role keys and secret keys out of the APK. Use the existing Kotlin app architecture and introduce network or storage dependencies when implementing the verified auth contract.

Hold access tokens in memory where practical. Store refresh material only in app-private, backup-excluded storage, encrypted with an authenticated cipher and a key held in Android Keystore. Treat decryption failure as a signed-out state. Serialise refresh so concurrent requests cannot reuse a rotated token. Persist the replacement atomically, clear local credentials on logout or an unrecoverable session error, and avoid credentials in logs, analytics, links and screenshots. Verify offline restore and redirect/state validation in the chosen Android auth flow. [Supabase sessions](https://supabase.com/docs/guides/auth/sessions) · [Android Keystore](https://developer.android.com/privacy-and-security/keystore)
