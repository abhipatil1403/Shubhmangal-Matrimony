# Android design and accessibility

The approved source assets are the [wordmark](../assets/brand/wordmark.webp) and [app icon](../assets/brand/app-icon.webp). Preserve the originals. The raster icon differs slightly from the proposed palette. Review the derived Android launcher assets against the approved original before production.

| Proposed colour | Value | Intended use |
| --- | --- | --- |
| Burgundy | `#A21D3A` | Primary actions and selected states |
| Champagne | `#D4B18C` | Restrained accents |
| Ivory | `#FAF7F2` | Main surface |
| Charcoal | `#242321` | Primary text |
| Muted stone | `#78716C` | Secondary text where contrast passes |

Use an editorial serif for headings and a readable sans serif for controls and body copy. Confirm font coverage in Latin, Devanagari and Kannada scripts before selecting or bundling fonts. Use Material 3 components, native navigation and system back. Keep motion purposeful and respect the system animation preference. Apply the proposed colours only in roles that pass contrast checks.

- Keep UI copy in Android resources for English, Marathi and Kannada. Test text expansion, long names and large system fonts.
- Provide 48dp interactive targets, clear TalkBack names and reading order, visible focus, and state cues beyond colour. Test on a small screen and a representative low-end device.
- Give screens real loading, empty, error, offline and permission states when applicable. Keep member data and match claims grounded in actual results. Give each visible action a working outcome.
