# M03 · Premium Design System and Reusable UI Components

**Proposed for founder review.** Build on the existing native Compose app and Material 3 theme. Use the current welcome screen and appearance picker as the first consumers. M03 needs no hosted credentials or deployment.

## Implementation slices

| Slice | Deliverable |
| --- | --- |
| Design foundations | Define semantic light and dark colour roles, typography, spacing and shapes in `core.design`. Use the approved wordmark and icon, burgundy and champagne palette, and system fonts with script coverage for English, Marathi and Kannada. Keep the saved System, Light and Dark preferences. |
| Reusable Compose components | Start with a screen layout, primary and secondary actions, accessible text fields with supporting or error text, and loading, empty, error, offline and permission states. Use native semantics and localised strings. Add shared state only where multiple consumers need it. |
| First integration and review | Apply the shared pieces to the welcome and appearance flows. Use previews with synthetic examples to review component states. Keep the app's user-facing navigation and available actions intact. |

Authentication, onboarding, discovery, messaging and hosted changes are outside M03. The [M04 Auth gates](AUTH.md#remaining-dashboard-checks) remain in place.

## Acceptance checks

- Compare the rendered welcome and component previews in light and dark mode on compact and wider layouts. Check contrast, 48dp touch targets, TalkBack labels and focus order, system back, reduced motion and 200% font scaling.
- Check Marathi and Kannada rendering and text expansion. Verify that Android resources supply all visible copy.
- Run the checked-in Gradle build, Android lint and unit tests. Smoke-test on an available device or free emulator. Share a small set of screenshots and a short component usage guide for review.
- Keep approved assets intact and expenditure at ₹0. Use the existing dependency stack unless a concrete component requirement warrants a change.

## Founder review

Approve the proposed component set, the restrained burgundy and champagne treatment, and the welcome screen as the first integration. Identify any visual treatment or wording that needs founder sign-off before implementation. Implement M03 on its own feature branch once reviewed.
