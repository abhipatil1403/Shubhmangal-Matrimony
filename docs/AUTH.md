# Supabase Auth preparation

The founder's export verified the enabled Auth insert trigger and the archive-matched account-sync function. A SQL session test exercises the trigger using a synthetic Auth row. Email verification, session revocation and staff MFA need separate checks through the actual Auth and API boundaries.

## Permanent requirements

- Member authentication is email and password exclusively, with a minimum of 12 characters. Keep email confirmation and email password recovery enabled. Confirmation and recovery links are limited to those purposes.
- Disable Google and all other third-party providers, phone authentication, SMS OTP, anonymous authentication, passwordless magic-link sign-in and email OTP sign-in.
- Require TOTP MFA for founder and staff. Privileged server endpoints must enforce AAL2 as well as staff role, scope and audit logging.
- Use no paid authentication services.

| Check | Isolated development | Production requirement |
| --- | --- | --- |
| Email and signup | Enable email/password only. Use the local mail sink with synthetic addresses. | Enable registration after confirmation and recovery pass staging-like checks. Require a password policy of at least 12 characters with password-manager support. |
| Confirmation and recovery | Test link expiry, repeat use, wrong app redirect and successful password reset in the local stack. | Require email confirmation, narrowly allowlisted HTTPS app links where the owned domain permits them, and verify reset and session revocation behaviour. |
| Sessions | Test cold restore, parallel refresh, expiration, logout and revoked accounts. | Verify the configured JWT expiry and refresh settings. Recheck database account state on protected requests and enforce the session limits available within the approved tier. |
| Other sign-in paths | Disable anonymous and phone sign-in. | Keep anonymous and phone providers disabled. No SMS or OTP service is needed for member credentials. |
| Staff access | Test isolated TOTP enrolment and AAL1 denial on staff actions when staff endpoints exist. | Require founder TOTP and server-side AAL2 plus scoped, audited RBAC. Test re-enrolment and recovery before granting staff privileges. |

Supabase's shared SMTP is for testing. It sends to project team addresses only and currently has a two-email-per-hour limit. It cannot support unrestricted production registration or recovery. A candidate ₹0 pilot path is an approved free transactional SMTP account on a domain the founder already controls. For example, at review time Brevo advertised up to 300 emails per day on its free tier, including transactional messages. Confirm plan terms, sending-domain DNS, quotas and handling of both confirmation and recovery before selecting or configuring it. If no safe zero-cost setup is available, keep public registration closed. [Supabase SMTP limitations](https://supabase.com/docs/guides/auth/auth-smtp) · [Brevo free plan](https://help.brevo.com/hc/en-us/articles/208580669-FAQs-What-are-the-limits-of-the-Free-plan)

## Founder dashboard evidence

The founder supplied this as the required configuration. The table records the stated settings and requirements. Treat those separately from proof of service behaviour or server-side enforcement.

| Area | Founder evidence |
| --- | --- |
| Member sign-in and recovery | Email/password, confirmation and password recovery by email enabled. Minimum password length is 12 characters. |
| Other methods | Google, other third-party providers, phone/SMS OTP, magic links, email OTP, anonymous sign-in and manual linking listed as disabled. |
| Staff | TOTP MFA required for the founder and staff. Enforcement of AAL2 on future staff endpoints requires a server-side test. |

Confirm how the project enforces the magic-link and email-OTP requirement while email/password remains enabled. Supabase documents both flows under its email/passwordless configuration. Omitting their buttons in Android does not establish that the underlying Auth routes reject them. Test this only on an approved local or isolated Auth instance. [Supabase passwordless email sign-in](https://supabase.com/docs/guides/auth/auth-email-passwordless)

## Remaining dashboard checks

The SQL export verifies the Auth trigger and database grants. The founder's Auth summary states required settings. Hosted SMTP delivery, confirmation and recovery behaviour, redirect allowlists, session policy, staff AAL2 enforcement, exposed Data API schemas, and passwordless route denial require separate evidence before M04. Record remaining dashboard values in a private summary and mark unavailable settings explicitly.

- **Signup and password policy** · Public registration toggle, leaked-password protection if available, email link expiry, and whether email recovery has been verified.
- **URL Configuration** · Site URL and allowed redirects. Report redacted destination patterns and whether a wildcard or local development redirect is present.
- **Email delivery and limits** · Default or custom SMTP, whether sender verification is complete, confirmation and recovery delivery status if known, Auth email rate limit, and CAPTCHA status.
- **Sessions and MFA** · JWT expiry, refresh rotation and reuse interval if displayed, inactivity and maximum session lifetime if available, and whether staff TOTP is enabled or enrolled.
- **Data API** · Separately record the exposed schema names so the SQL grants can be assessed against the real API surface.

Share only the reviewed summary. Keep dashboard screenshots, project keys, signing keys, SMTP credentials, full private URLs, and user or factor records local. [Supabase Auth configuration](https://supabase.com/docs/guides/auth/general-configuration) · [Supabase production security checklist](https://supabase.com/docs/guides/security/production-checklist)

## Future Android integration

The first isolated slice adds password session requests over HTTPS, a serialized session coordinator and a backup-excluded Android Keystore refresh-token store. JVM tests cover concurrent restore, rotation, transient failure, revocation and local cleanup when remote logout fails. The client bridge remains unwired to member screens while the Auth, callback and account guards are completed. An isolated Mailpit smoke harness provisions a disposable GoTrue instance to verify confirmation and password recovery separately from the Android UI.

The [isolated Auth test](../supabase/tests/auth_mail_smoke.py) passed minimum password length, confirmation before password sign-in, refresh rotation, logout revocation, single-use PKCE recovery and password replacement. In the combined loopback stack, PostgREST verified account sync, password-only member entry, recovery denial, persistence of a self-created draft and cross-account access denial. Android Keystore runtime, expiry and wrong-app redirect checks, passwordless route denial and hosted delivery still need separate validation.

The app receives only the project HTTPS URL and publishable key. Authenticate as the member and send the member's short-lived access token on protected calls. Keep database connection strings, role passwords, management tokens, service-role keys and secret keys out of the APK. Use the existing Kotlin app architecture and introduce network or storage dependencies when implementing the verified auth contract.

Hold access tokens in memory where practical. Store refresh material only in app-private, backup-excluded storage, encrypted with an authenticated cipher and a key held in Android Keystore. Treat decryption failure as a signed-out state. Serialise refresh so concurrent requests cannot reuse a rotated token. Persist the replacement atomically, clear local credentials on logout or an unrecoverable session error, and avoid credentials in logs, analytics, links and screenshots. Verify offline restore and redirect/state validation in the chosen Android auth flow. [Supabase sessions](https://supabase.com/docs/guides/auth/sessions) · [Android Keystore](https://developer.android.com/privacy-and-security/keystore)
