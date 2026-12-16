# Android design and accessibility

M03.1 uses the supplied Karnataka heritage composition for the welcome screen and a quieter ivory or charcoal treatment through the app. The [screen inventory](ANDROID-SCREENS.md) tracks redesign status and production boundaries. The [asset register](ASSET-REGISTER.md) and [generation prompts](IMAGE-GENERATION-PROMPTS.md) consolidate the founder’s artwork decisions.

| Role | Colour | Use |
| --- | --- | --- |
| Signature | `#A21D3A` | Primary actions and light active states |
| Champagne | `#D4B18C` | Small editorial accents |
| Ivory and white | `#FAF7F2`, `#FFFFFF` | Light surfaces and text on burgundy |
| Light text | `#242321`, `#78716C` | Primary text and muted accents. Secondary text uses a darker semantic tint for contrast |
| Dark surfaces | `#171717`, `#242424` | Background and quiet elevation. Rose tints mark focus and selection |

## Typography and artwork

Cormorant Garamond gives English display and editorial headings their character. Manrope is used for English forms, controls, body text and navigation. Noto Sans Devanagari and Noto Sans Kannada are selected from the app locale for Marathi and Kannada. The five bundled variable font files came from Google Fonts revision `99c71a05dd6b9e1224bd42d3ecef52ad91f72f65`. Their Open Font License notices are packaged in `assets/font-licenses`. [Pinned font source](https://github.com/google/fonts/tree/99c71a05dd6b9e1224bd42d3ecef52ad91f72f65/ofl)

The welcome uses the founder’s intact light background behind system bars, a transparent logo and a left-aligned editorial headline. Its content scrolls on short screens. Wide windows fit the portrait composition and use a bounded content width. The dark fallback uses charcoal and an interim deterministic ivory wordmark with its champagne details retained. Final dark art and wordmark approval are founder decisions. The original launcher and wordmark sources are preserved.

## Compose components

- Use `ScreenColumn` for inset-aware forms and detail pages. Use the heading hierarchy deliberately. Use `ScreenBack` on child destinations and contextual actions at member roots.
- Use `PrimaryAction` for the main decision, `SecondaryAction` for an equivalent secondary path, and text links for smaller transitions. `FormField` supports focus, leading icons, inline error text and password affordances.
- Use the local `BrandGlyph` outlines for 48dp controls, reusable rows and tab destinations. Keep names on icon-only buttons and decorative glyphs silent.
- Use `StatusPanel`, `ConfirmDialog` and `ActionSheet` for explicit loading, error, empty and offline states, confirmation and filters. Keep actions connected to the available state.
- Keep general screen motion native. The short welcome entrance follows Compose animation duration scaling and leaves controls available. Profile interaction uses the Android haptic setting.

Test English, Marathi and Kannada for text expansion and native script rendering. Review contrast, 48dp targets, focus, screen-reader reading order, keyboard insets, reduced motion, and font scales up to 200%. Test compact and wide windows and a representative physical device.

## Future designs

- Notifications and member support use dated, grouped lists with explicit empty and error states. Tickets open a conversation timeline and clear escalation actions. FAQs and safety use readable section headings with meaningful disclosure rows.
- Account management and privacy use grouped settings, explicit scope and status for visibility, pauses, deletion and privacy requests. Verify ownership and authorisation before enabling actions.
- Biodata presents a consent-aware document preview, followed by a deliberate export action. Family access identifies the actor and permission scope. Both wait for their policy and data contracts.
- Membership compares approved titles, benefits, billing periods and limits in a native hierarchy. Free or introductory access is the baseline. Premium and higher tiers use the same card anatomy. Assisted matchmaking gets a separate editorial introduction and clear consent step. Commercial terms, payments and activation remain deferred.
