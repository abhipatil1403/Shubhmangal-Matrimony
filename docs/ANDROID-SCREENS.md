# Android screen inventory

The inventory follows the member workflows in [PROJECT.md](PROJECT.md). Open **Screen previews** from the debug welcome page to inspect local foundations. The release build starts at the branded welcome page and excludes the preview graph and its data.

| Status | Meaning |
| --- | --- |
| Implemented and validated | Shipped application behaviour has local validation evidence. |
| UI foundation implemented | Native debug UI and local state are available for review. A production data source, approved behaviour or further verification is needed. |
| Shared template available | There is a reusable Compose layout or component for the planned route. |
| Pending implementation | The route or its core interaction still needs design and development. |
| Deferred to a later milestone | The product backlog schedules it separately. |

| Area | Screens | Status |
| --- | --- | --- |
| Launch | Welcome, appearance, system splash | Implemented and validated |
| Access | Language, sign-in, create account, confirm email, forgot password, recovery email status, reset password, restricted account, maintenance and update | UI foundation implemented |
| Member navigation | Discover, Search, Interests, Chats and Profile roots | UI foundation implemented |
| Onboarding | Self-ownership and consent UI, personal and cultural details, mother tongue, locations, education, career, family, lifestyle, about me, traditions, native photo picker, partner and privacy preferences, profile summary, simulated submission, pending review, correction and approval | UI foundation implemented |
| Onboarding and lifecycle | Versioned consent, date of birth and server eligibility, draft persistence, full member preview, rejection and suspension | Pending implementation |
| Discovery | Discover home, recommended, recently active, new, search, city filter, results, member details, match explanation, shortlist and one saved search | UI foundation implemented |
| Profile media | Photo processing and private uploads, profile photo gallery and authorised sharing | Pending implementation |
| Interests and messaging | Received, sent and accepted, interest detail, contact request, chat list, conversation, simulated sent state, conversation info, block and report | UI foundation implemented |
| Messaging delivery | Server delivery, read and failure states, retry and authorised contact access | Pending implementation |
| Account and safety | Profile hub, blocked profiles and safety centre | UI foundation implemented |
| Account | Full My Profile, profile editing, partner and privacy preferences, notification and security settings, pause, match found and deletion | Shared template available |
| Member support | Verification centre, help centre, support tickets and notification centre | Pending implementation |
| Later workflows | Founder administration, membership activation and payments, assisted matchmaking, family delegation, biodata services and advanced features | Deferred to a later milestone |

## Navigation and access

The debug member graph uses one nested graph per destination. Switching tabs saves and restores destination state through Navigation Compose. System Back returns from the current detail or tab via the graph. The shared tab shell switches to scrollable labels at larger font scales.

Only email/password forms are shown. Forms validate locally and use synthetic flows. Passwords and email input are held in memory while the preview is open. The release variant has no preview routes, synthetic members or authentication shortcut. Real session routing, confirmation and recovery links, eligibility and data access follow the [M04 Auth gates](AUTH.md#remaining-dashboard-checks) and [API contracts](API.md).

## Local interactions

- Profile setup keeps draft fields and the photo-selection indicator in memory. The Android photo picker returns a selection indicator. The preview does not read or upload the image. Moderation screens show sample review outcomes.
- Discover and Search share a sample member profile layout. Only two synthetic profiles appear. Search filters by city, and the preview can restore one saved query and its filter.
- Accepting a sample interest makes a conversation available. Sending, contact requests and reports are local. Blocking removes the sample from interests and chat, clears pending contact access and closes the composer if the thread is still in the stack. The profile remains visible in the safety centre's blocked list.
