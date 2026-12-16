# Android asset register

The source tree holds founder originals. Runtime copies live under `apps/android/app/src/main/res/drawable-nodpi` unless the classification is debug. The founder can supply the approved remaining images using the consolidated [generation prompts](IMAGE-GENERATION-PROMPTS.md).

| ID | Source path | Screen IDs | Purpose and safe area | Size and format | Priority and availability | Runtime and classification |
| --- | --- | --- | --- | --- | --- | --- |
| B00 | `assets/brand/wordmark.webp` | W01 | Brand master | 1536 × 1024, opaque, 3:2 | Supplied original | Preserved, production brand source |
| B01 | `assets/brand/variants/wordmark_light.png` | W01, A01–A06 | Transparent wordmark with intact edges | 2172 × 724, alpha, 3:1 | Supplied light original | 1086 × 362 lossless WebP, production |
| B02 | `assets/brand/variants/wordmark_dark.png` | W01, A01–A06 | Ivory wordmark with the original champagne stroke and dot | 2172 × 724, alpha, 3:1 | Founder approval pending | Interim deterministic recolour in `wordmark_night.webp`, production candidate |
| B03 | `assets/brand/app-icon.webp` | W01 | Launcher and native splash | 1254 × 1254, opaque, square | Supplied original | Existing runtime copy, production |
| W01 | `assets/illustrations/welcome/welcome_background_light.webp` | W01 | Single composition with left of centre reserved for copy, silk at the foot and architecture at the right edge | 849 × 1852, opaque, near 9:20 | Supplied light original | Byte-for-byte runtime WebP, production |
| W02 | `assets/illustrations/welcome/welcome_background_dark.webp` | W01 | Matching dark composition, same quiet zones | 1440 × 3200, opaque, 9:20 | Highest missing art priority | Neutral charcoal fallback, production |
| P01, P02 | `assets/preview/profiles/anagha_preview.webp`, `assets/preview/profiles/nikhil_preview.webp` | D01–D07, I01–I04, C01–C02 | Clearly fictional adult portraits with comfortable headroom | 800 × 1000 each, opaque, 4:5 | Recommended for founder review | Intentional unavailable state until supplied. Runtime copies in `src/debug/res/drawable-nodpi` only |
| O01 | `assets/illustrations/onboarding/profile_submission.webp` | O08–O10 | Small centred botanical moment around submission | 960 × 720, alpha, 4:3 | Optional later | Native status treatment, production candidate |
| D01 | `assets/illustrations/discover/discover_meaningful_connections.webp` | D01 | Editorial masthead if a useful story merits the area. Leftmost 65% quiet | 1536 × 512, opaque, 3:1 | Defer until there is applicable content | Production candidate |
| M01, M02 | `assets/illustrations/membership/membership_premium.webp`, `assets/illustrations/membership/membership_signature.webp` | F04 | Native plan comparison overlays on optional artwork. Left and centre quiet | 1200 × 800 each, opaque, 3:2 | Defer until plans are approved | Production candidate |
| M03 | `assets/illustrations/membership/assisted_matchmaking.webp` | F05 | Editorial artwork. Left half quiet | 1200 × 800, opaque, 3:2 | Defer until service design is approved | Production candidate |

Interface icons use local 24-unit outline vectors authored for this project. They inherit theme tint. Reuse the existing vectors for navigation, profile metadata, status and settings. The [design guide](DESIGN.md) documents the welcome fallback and typography.
