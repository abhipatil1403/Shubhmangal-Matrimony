# Android asset register

The source tree holds founder originals. Runtime copies live under `apps/android/app/src/main/res/drawable-nodpi` or, for preview art, `apps/android/app/src/debug/res/drawable-nodpi`. The [generation prompts](IMAGE-GENERATION-PROMPTS.md) document the original art direction.

| ID | Source path | Screen IDs | Purpose and safe area | Size and format | Priority and availability | Runtime and classification |
| --- | --- | --- | --- | --- | --- | --- |
| B00 | `assets/brand/wordmark.webp` | W01 | Brand master | 1536 × 1024, opaque, 3:2 | Supplied original | Preserved, production brand source |
| B01 | `assets/brand/variants/wordmark_light.png` | W01, A01–A06 | Transparent wordmark with intact edges | 2172 × 724, alpha, 3:1 | Supplied light original | 1086 × 362 lossless WebP, production |
| B02 | `assets/brand/variants/wordmark_dark.webp` | W01, A01–A06 | Ivory wordmark with the original champagne stroke and dot | 2172 × 724, alpha, 3:1 | Supplied | Byte-for-byte `wordmark_night.webp`, release and debug |
| B03 | `assets/brand/app-icon.webp` | W01 | Launcher and native splash | 1254 × 1254, opaque, square | Supplied original | Existing runtime copy, production |
| W01 | `assets/illustrations/welcome/welcome_background_light.webp` | W01 | Single composition with left of centre reserved for copy, silk at the foot and architecture at the right edge | 849 × 1852, opaque, near 9:20 | Supplied light original | Byte-for-byte runtime WebP, production |
| W02 | `assets/illustrations/welcome/welcome_background_dark.webp` | W01 | Matching dark composition, same quiet zones | 849 × 1851, opaque, near 9:20 | Supplied | Byte-for-byte runtime WebP, release and debug |
| P01, P02 | `assets/preview/profiles/anagha_preview.webp`, `assets/preview/profiles/nikhil_preview.webp` | D01–D08, I02, I04, C02 | Fictional adult portraits for discovery, search, member detail, interest and conversation previews | 1122 × 1402 each, opaque, near 4:5 | Supplied | Byte-for-byte runtime WebP, debug only |
| O01 | `assets/illustrations/onboarding/profile_submission.webp` | O08 | Botanical illustration for the pending-review screen | 1448 × 1086, alpha, 4:3 | Supplied | Byte-for-byte runtime WebP, debug only |
| D01 | `assets/illustrations/discover/discover_meaningful_connections.webp` | D01 | Decorative Discover masthead | 2172 × 724, opaque, 3:1 | Supplied | Byte-for-byte runtime WebP, debug only |
| M01, M02 | `assets/illustrations/membership/membership_premium.webp`, `assets/illustrations/membership/membership_signature.webp` | M01 | Premium and Signature artwork review | 1536 × 1024 each, opaque, 3:2 | Supplied | Byte-for-byte runtime WebP, debug-only **Membership artwork** screen |
| M03 | `assets/illustrations/membership/assisted_matchmaking.webp` | M01 | Assisted matchmaking artwork review | 1536 × 1024, opaque, 3:2 | Supplied | Byte-for-byte runtime WebP, debug-only **Membership artwork** screen |

Interface icons use local 24-unit outline vectors authored for this project. They inherit theme tint. Reuse the existing vectors for navigation, profile metadata, status and settings. The [design guide](DESIGN.md) documents the welcome layout and typography.
