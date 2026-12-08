# Typography

URL: https://developer.apple.com/design/human-interface-guidelines/typography

## Rules & Key Guidance

- **Follow platform default and minimum text sizes for legibility:** iOS/iPadOS default 17 pt (min 11 pt); macOS default 13 pt (min 10 pt); visionOS default 17 pt (min 12 pt); watchOS default 16 pt (min 12 pt); tvOS default 29 pt (min 23 pt).
- **Avoid light font weights.** Prefer Regular, Medium, Semibold, or Bold; avoid Ultralight, Thin, and Light weights, which are hard to read especially at small sizes.
- **Convey hierarchy with weight, size, and color, and minimize typeface count.** Maintain relative hierarchy when text size changes, and avoid mixing too many typefaces.
- **Prioritize important content when text size increases.** Not every word needs to scale equally (e.g., tab titles don't need to grow when users increase text size to read content).
- **Use system fonts (San Francisco and New York) via system APIs—never embed them.** System fonts are variable fonts with dynamic optical sizing and automatic tracking adjustments, and align seamlessly with SF Symbols across all weights and sizes.
- **Use built-in text styles.** System text styles (Large Title, Title 1–3, Headline, Body, Callout, Subhead/Subheadline, Footnote, Caption 1–2) provide consistent hierarchy and automatic Dynamic Type / accessibility scaling.
- **Use symbolic traits for emphasis and leading adjustments.** Use bold traits for emphasis; use loose leading for wide columns/long passages and tight leading only for height-constrained areas with fewer than three lines (avoid tight leading for 3+ lines).
- **Support Dynamic Type on iOS/iPadOS (including AX1–AX5 accessibility sizes).** Scale meaningful icons alongside text (SF Symbols do this automatically), minimize truncation (allow labels to wrap), and adapt layouts (e.g., stack inline items or reduce columns) at large accessibility sizes.
- **Custom fonts must match system accessibility behaviors.** Ensure custom fonts support Dynamic Type and Bold Text accessibility settings.
- **macOS specifics:** SF Pro is the system font (NY is available via Mac Catalyst); macOS does not support Dynamic Type. Use standard system text styles (Body 13 pt, Headline 13 pt Bold, Large Title 26 pt) or dynamic system font variants to match standard controls.

## SwiftUI APIs

- `Font.Design` (`.default`, `.serif`)
- `Font.leading(_:)`
- `Text.bold()`
