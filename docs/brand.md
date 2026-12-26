# Brand

**Lacuna** is Latin for a gap, such as a missing piece of a page. Tagline: *Find the gaps. Fill them.*

| Part | Rule |
|---|---|
| Logo | Three lines of a page. In the middle one a piece is missing, and a marigold piece fills it. The only drawing is `ios/LacunaKit/Sources/LacunaKit/Brand/Logo.swift` |
| Colours | Ink navy, marigold, cream, with light and dark versions. The only table is `Brand/Palette.swift`. A test checks that every pair of text and background has a contrast of at least 4.5 to 1 |
| Marigold | The gap and what fills it: the main button, progress, the chosen option. One main button on a screen |
| Type | Headwords and large numbers in the system's serif, New York. Everything else in the system font. Both follow the text size setting |
| Words | Short sentences. No praise that was not earned, and no estimate without its range |

`node scripts/brand-assets.mjs` draws the app icon (light, dark, tinted) and the launch screen from these two files. `--check` fails when an image is older than its shapes or colours.

Merriam-Webster's logo is never changed, and appears only beside an entry that came from them. Lacuna says that it is independent.
