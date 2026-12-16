# Android screen inventory

The M03.1 redesign builds on the existing Compose navigation. Open **Screen previews** from the standard debug welcome. The release APK exposes the branded welcome, language and appearance while hosted Auth gates remain open.

The opt-in [isolated member APK](AUTH.md#isolated-android-integration) also connects A01–A09 to GoTrue and the guarded member-entry API. It connects O01, O02 and O06–O10 to persistent drafts, profile basics, versioned consent, privacy, submission and staff review status. The separate private-media configuration connects O05 to actual Storage and the trusted worker. It also provides guarded discovery, received and sent interests, and accept and decline actions for approved members. The table retains the design preview inventory. Follow current implementation and test status in the [production-readiness matrix](PRODUCTION-READINESS.md).

In the matrix, **Redesigned** means the implementation is available for review. **Planned** means the design is documented in the [design guide](DESIGN.md). **A11y foundation** means labelled actions, native semantics and scalable layouts are in place. The validation column names the relevant smoke scenario. Physical TalkBack, Switch Access and regional editorial review remain acceptance checks.

| ID | Screen | Implementation | Redesign | Assets | Build | Accessibility | Validation | Remaining |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| W01 | Launch and welcome | Implemented | Redesigned | B01/B02/B03, W01/W02 | Release and debug | A11y foundation | Welcome smoke | Visual approval |
| W02 | Appearance | Implemented | Theme and controls | Vectors | Release and debug | Radio group | Appearance smoke | Physical rendering |
| W03 | Language | Implemented | Redesigned | Regional fonts | Release and debug | Radio group | Language preview | Older Android device check |
| W04 | Component gallery and preview index | Implemented | Redesigned | Vectors | Debug | A11y foundation | Component and entry smoke | Full gallery accessibility pass |
| A01 | Sign-in | UI preview | Redesigned | B01/B02 | Debug | Inline errors and autofill semantics | Auth smoke | Session and server integration |
| A02 | Registration | UI preview | Redesigned | B01/B02 | Debug | Inline errors and autofill semantics | Auth smoke | Account creation and policy contract |
| A03 | Email confirmation | UI preview | Redesigned | Vectors | Debug | A11y foundation | Representative Auth review | Confirm email delivery |
| A04 | Confirmation pending | UI preview | Redesigned | Vectors | Debug | A11y foundation | Representative Auth review | Resend and throttling contract |
| A05 | Forgot password | UI preview | Redesigned | Vectors | Debug | Inline errors and navigation semantics | Auth smoke | Recovery endpoint |
| A05b | Recovery email status | UI preview | Redesigned | Vectors | Debug | Headings and return action | Auth smoke | Recovery delivery |
| A06 | Set new password | UI preview | Redesigned | B01/B02 | Debug | Show-password and error semantics | Representative Auth review | Valid server recovery session |
| A07 | Expired recovery link | UI preview | Redesigned | Vectors | Debug | A11y foundation | Representative Auth review | Link verification |
| A08 | Expired session | UI preview | Redesigned | Vectors | Debug | A11y foundation | Representative Auth review | Secure session restore |
| A09 | Restricted account | UI preview | Redesigned | Vectors | Debug | A11y foundation | Representative Auth review | Restriction and appeal contract |
| A10 | Maintenance | UI preview | Redesigned | Vectors | Debug | A11y foundation | Representative Auth review | Server status policy |
| A10b | Update required | UI preview | Redesigned | Vectors | Debug | A11y foundation | Representative Auth review | Store policy |
| A11 | Privacy and consent acknowledgement | UI preview | Redesigned | Vectors | Debug | Selectable controls | Representative Auth review | Approved policy and version |
| O01 | Profile ownership and consent | UI preview | Redesigned | Vectors | Debug | Full-row selection and inline feedback | Onboarding smoke | Versioned server-side consent |
| O02 | Personal, language and location details | UI preview | Redesigned | Vectors | Debug | Native date and searchable controls | Onboarding smoke | Adult eligibility and authoritative choices |
| O03 | Education, career and introduction | UI preview | Redesigned | Vectors | Debug | Labelled field groups | Onboarding smoke | Canonical fields |
| O04 | Family, lifestyle and traditions | UI preview | Redesigned | Vectors | Debug | Labelled field groups | Onboarding smoke | Privacy rules and canonical choices |
| O05 | Photo selection and management | UI preview | Redesigned | Vectors, selected local URI | Debug | Native picker, labelled order and removal | Onboarding smoke | Library and OS coverage, authorised upload |
| O06 | Partner and privacy preferences | UI preview | Redesigned | Vectors | Debug | Labelled fields and selection | Onboarding smoke | Preferences and privacy contract |
| O07 | Profile review and submit | UI preview | Redesigned | Native summary | Debug | Status and action labels | Onboarding smoke | Actual publication workflow |
| O08 | Pending review | UI preview | Redesigned | Vectors and O01 | Debug | Readable status and next action | Representative review checks | Server status |
| O09 | Correction required | UI preview | Redesigned | Vectors | Debug | Readable status and draft action | Representative review checks | Reviewer feedback contract |
| O10 | Approved | UI preview | Redesigned | Vectors | Debug | Readable status and next action | Representative review checks | Approval and publication policy |
| D01 | Discover | UI preview | Redesigned | B01/B02, D01, P01/P02 | Debug | Navigation labels and shortlist controls | Discover smoke | Approved discovery API |
| D02 | Recommendations | UI preview | Redesigned | P01/P02 | Debug | Labelled profile and save controls | Representative profile checks | Authoritative ranking |
| D03 | Recently active | UI preview | Redesigned | P01/P02 | Debug | Labelled profile and save controls | Representative profile checks | Approved activity data |
| D04 | Recently added | UI preview | Redesigned | P01/P02 | Debug | Labelled profile and save controls | Representative profile checks | Approved chronology |
| D05 | Member detail and match explanation | UI preview | Redesigned | P01/P02 | Debug | Labelled facts and controls | Detail smoke | Full fields, server explanation and privacy |
| D06 | Sample photo gallery | UI preview | Redesigned | P01/P02 | Debug | Labelled photo state | Representative profile checks | Authorised media |
| D07 | Shortlist | UI preview | Redesigned | P01/P02 | Debug | State and labels | Shortlist smoke | Server persistence |
| D08 | Search, filters, results and saved query | UI preview | Redesigned | Vectors | Debug | Filter count and clear controls | Search smoke | Supported API filters and sort |
| I01 | Received interests | UI preview | Redesigned | Vectors | Debug | Tab roles and state | Interest smoke | Inbox RPC |
| I02 | Sent interests | UI preview | Redesigned | Vectors | Debug | Tab roles and withdraw label | Interest smoke | Outbox and cancellation RPCs |
| I03 | Accepted interests | UI preview | Redesigned | Vectors | Debug | Tab roles and state | Interest smoke | Connection records |
| I04 | Interest details | UI preview | Redesigned | Vectors | Debug | Contextual labelled actions | Interest smoke | Server decisions and idempotency |
| C01 | Conversations | UI preview | Redesigned | Vectors | Debug | Labelled entries and empty state | Conversation smoke | Real message metadata |
| C02 | Conversation, composer and delivery states | UI preview | Redesigned | Vectors | Debug | Keyboard insets and named send | Conversation smoke | Server-backed delivery and retry contract |
| C03 | Contact access and conversation settings | UI preview | Redesigned | Vectors | Debug | Accessible settings rows | Safety smoke | Actual contact grants |
| S01 | Profile dashboard | UI preview | Redesigned | Vectors | Debug | Named settings rows | Account smoke | Member state and progress |
| S02 | Safety centre | UI preview | Redesigned | Vectors | Debug | A11y foundation | Safety smoke | Approved safety and support content |
| S03 | Report | UI preview | Redesigned | Vectors | Debug | Reason selection | Safety smoke | Moderation RPC and categories |
| S03b | Block confirmation | UI preview | Redesigned | Vectors | Debug | Confirmation semantics | Safety smoke | Block RPC and enforcement |
| S04 | Blocked profiles | UI preview | Redesigned | Vectors | Debug | Clear list and empty state | Safety smoke | Server state and review |
| F01 | Settings, account actions and verification | Planned | Specified | Vectors | Future | Planned | Pending | Account privacy, pause, deletion, rejections and identity review |
| F02 | Notification centre, support tickets, FAQs and help | Planned | Specified | Vectors | Future | Planned | Pending | Notification and support records |
| F03 | Full profile, biodata, family access and privacy requests | Planned | Specified | Authorised media, vectors | Future | Planned | Pending | Consent, permissions and redaction |
| M01 | Membership artwork | Artwork preview | Supplied artwork | M01–M03 | Debug | Labelled artwork sections | Preview entry | Commercial and service approval |
| F04 | Membership and membership management | Deferred | Specified | M01/M02 | Future | Planned | Pending | Founder commercial approval |
| F05 | Assisted matchmaking | Deferred | Specified | M03 | Future | Planned | Pending | Founder service approval |
| F06 | Administration and payment activation | Deferred | Outside Android scope | None | Future | Planned | Pending | Separate milestones and authorisation |

## Boundaries

The app maintains independent member tab stacks. Preview draft fields and shortlists can survive configuration changes while their preview destination remains in the saved task. Photo URIs stay in memory and the OS grants access to the selected media only. Password fields and messages stay in memory. No approved policy text, verified status, figures or commercial terms are inferred from sample fixtures.

The standard design previews use sample state. The opt-in account and onboarding journey validates session and profile state against the isolated backend. Follow the [API contracts](API.md) and [M04 Auth gates](AUTH.md#remaining-dashboard-checks) when connecting the remaining journeys.

## M03.1 verification

- API 34 emulator smoke passed for light and dark welcome, appearance, the gallery, sign-in, registration, password visibility, simulated recovery, Marathi language switching and restricted access.
- Member smoke passed for discovery and profile detail, city filters, shortlist restoration across tabs, received interest acceptance, sample message failure and retry, sending, contact requests, reporting, blocking and the blocked list.
- The seven-step setup progressed to pending review. Android opened the native photo picker. A populated media library and physical camera or gallery handling were outside the test.
- Compact and wide welcome layouts rendered. At 200% font scale the Appearance control remained reachable through scrolling. Kannada text rendered on the welcome. Full TalkBack, older Android, physical-device layout and editorial review of all translated strings remain open.
- Debug and release assembly, Android lint and the three JVM tests passed. Release inspection checked the manifest, DEX, resources and bundled font notices. The release APK excludes the synthetic member data and preview graph.
