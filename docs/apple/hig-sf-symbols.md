# SF Symbols

URL: https://developer.apple.com/design/human-interface-guidelines/sf-symbols

## Rules & Key Guidance

- **Use SF Symbols for interface icons** in toolbars, tab bars, context menus, and inline with text—they align automatically with San Francisco across all 9 weights (ultralight to black) and 3 scales (small, medium default, large).
- **Respect SF Symbols licensing.** Never use SF Symbols (or confusingly similar images) in app icons, logos, or trademarked uses, and never customize copyrighted Apple product/feature symbols.
- **Choose the right rendering mode for context:** Monochrome (one color), Hierarchical (one color with per-layer opacity for depth), Palette (two or more colors per layer), or Multicolor (intrinsic semantic colors). Always verify legibility across sizes, backgrounds, Dark Mode, and accessibility modes.
- **Use gradients (SF Symbols 7+) purposefully.** Gradient rendering generates a smooth linear gradient from a single source color across all rendering modes; it works at any size but looks best at larger sizes.
- **Use variable color to communicate change, not depth.** Map 0–100% thresholds to symbol layers for changing characteristics (like volume or signal strength); use Hierarchical rendering mode for depth instead.
- **Let system views choose design variants when appropriate.** Outline variants suit toolbars and lists alongside text; fill variants give emphasis in iOS tab bars and swipe actions; enclosed variants improve legibility at small sizes. Many system views automatically pick outline vs. fill.
- **Apply symbol animations judiciously and purposefully.** Available effects include Appear, Disappear, Bounce, Scale, Pulse, Variable Color, Replace (down-up, up-up, off-up), Magic Replace (default smart transition for related symbols), Wiggle, Breathe, Rotate, and Draw On / Draw Off (SF Symbols 7+).
- **Custom symbols:** Export a similar template from the SF Symbols app, keep designs simple and optically consistent, use the component library for common variants/badges, use negative side margins for optical alignment, annotate layers for rendering modes and animations (drawing whole shapes with erase layers), and always provide VoiceOver alternative text labels.

## SwiftUI APIs

- `Image.renderingMode(_:)`
- `View.imageScale(_:)`
- `Symbols` framework / `SymbolEffect`
