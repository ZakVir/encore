# Color

URL: https://developer.apple.com/design/human-interface-guidelines/color

## Rules & Key Guidance

- **Use color consistently and never use the same color for different meanings.** For example, don't use your interactive brand/accent color to style noninteractive text.
- **Support light, dark, and Increased Contrast contexts—even in single-appearance apps.** Provide light, dark, and increased-contrast variants for all custom colors; even single-appearance apps must supply both light and dark colors to support Liquid Glass adaptivity.
- **Avoid relying solely on color to convey information or interactivity.** Pair color with text labels, glyph shapes, or other cues so color-blind users can perceive all essential information; also consider cultural color meanings.
- **Never hard-code system color values or redefine semantic colors.** Use system `Color` / dynamic color APIs so colors adapt across OS releases, appearance modes, vibrancy, and accessibility settings, and use semantic roles (e.g., separator, secondary label) strictly as intended.
- **Liquid Glass color adaptivity:** Liquid Glass has no inherent color by default and takes on colors from behind it. In smaller elements (toolbars, tab bars), it adapts between light and dark with monochromatic symbols/text; in larger elements (sidebars), it appears more opaque for legibility.
- **Apply color sparingly to Liquid Glass.** Reserve tinted/colored Liquid Glass for elements that truly need emphasis (primary actions like Done, or status indicators). Apply color to the control's background rather than its symbol/text, and refrain from coloring the background of multiple controls.
- **Avoid clashing control colors over colorful backgrounds.** Over visually rich or colorful content, prefer monochromatic toolbars/tab bars or a well-differentiated accent color; ensure the resting/default state of scrollable content behind controls maintains clear legibility.
- **Use wide color (Display P3) with embedded color profiles.** Embed sRGB or Display P3 (16-bit PNG) color profiles, and supply color-space-specific asset catalog variants when P3 colors or gradients might clip on sRGB displays.
- **iOS/iPadOS background hierarchy:** Use system or grouped background colors (`primary` for overall view, `secondary` for grouping within the view, `tertiary` for grouping within secondary elements).
- **macOS accent colors:** Specify an app accent color for buttons, selection highlights, and sidebar icons (applied when System Settings Accent color is Multicolor; overridden by user choice except for fixed-color sidebar icons).
- **Prefer system color pickers** when letting people choose colors.

## SwiftUI APIs

- `Color` (`.red`, `.orange`, `.yellow`, `.green`, `.mint`, `.teal`, `.cyan`, `.blue`, `.indigo`, `.purple`, `.pink`, `.brown`, `.gray`)
- `ColorPicker`
