# Android design and accessibility

See the [M03 implementation plan](M03-PLAN.md) for scope, founder decisions and acceptance checks.

The approved source assets are the [wordmark](../assets/brand/wordmark.webp) and [app icon](../assets/brand/app-icon.webp). Android packages byte-for-byte copies in `drawable-nodpi`. The welcome screen centres the wordmark and crops only the surrounding raster margin in its display frame. The image has a spoken name and the adjacent localised statement is a semantic heading.

| Colour | Value | Intended use |
| --- | --- | --- |
| Burgundy | `#A21D3A` | Primary actions and selected states |
| Champagne | `#D4B18C` | Restrained accents |
| Ivory | `#FAF7F2` | Main surface |
| Charcoal | `#242321` | Primary text |
| Muted stone | `#78716C` | Secondary text where contrast passes |
| White | `#FFFFFF` | High-contrast text on burgundy |

The icon is an opaque square with artwork and background combined. Android uses an interim adaptive icon with the original raster inset by 10% on all sides and a backing colour sampled from the source. This keeps the symbol within the mask while retaining its geometry and colours. Separate foreground/background artwork and a themed monochrome icon would require approved source layers. The system splash uses the adaptive icon and follows the device theme. The saved in-app appearance takes effect when Compose renders.

The foundation uses Android's system serif for the welcome heading and Material 3's system sans for controls. Light and dark roles use the brand palette with darker neutral text on ivory and ivory text on charcoal. Muted stone is used for light outlines. Future screens should confirm font coverage and text contrast in all supported scripts. Use Material 3 components, native navigation and system back. Keep motion purposeful and respect the system animation preference.

- Keep UI copy in Android resources for English, Marathi and Kannada. Android 13 and later offer these three choices in per-app language settings. Earlier Android versions follow the device locale. Test text expansion, long names and large system fonts.
- Provide 48dp interactive targets, clear TalkBack names and reading order, visible focus, and state cues beyond colour. Test on a small screen and a representative low-end device.
- Give screens real loading, empty, error, offline and permission states when applicable. Keep member data and match claims grounded in actual results. Give each visible action a working outcome.

## Compose components

- Use `ScreenColumn` for scrollable, inset-aware forms and detail pages. It caps line length on wide windows. Use `ScreenHeading` for the semantic page title and `ScreenBack` where the screen has a parent.
- Use `PrimaryAction` for the main action, `SecondaryAction` for supporting actions and `FormField` for labels, input semantics and inline errors. Pass progress explicitly to the action while a submit handler is running.
- Use `ProfileSummary` for concise names and profile facts, and `StatusPanel` for explicit loading, empty, error and offline copy. `ConfirmDialog` and `ActionSheet` supply system Back handling and native transitions. Profile selection uses Android haptic feedback, which follows the device setting.
- The debug welcome page opens the gallery. App components use system fonts, a muted surface hierarchy and restrained corner radii. The gallery and its sample strings are in `src/debug`.
