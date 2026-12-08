# Buttons

URL: https://developer.apple.com/design/human-interface-guidelines/buttons

## Rules & Key Guidance
- A button initiates an instantaneous action and communicates its function through three attributes: **Style** (size, color, shape), **Content** (symbol, text, or both), and **Role** (Normal, Primary, Cancel, Destructive).
- **Hit targets & press states**: Ensure a hit region of at least **44×44 pt** (**60×60 pt** in visionOS) with adequate surrounding space. Always provide a visible press state for custom buttons.
- **Prominent style & visual hierarchy**: Use a prominent button style (accent-colored background) for the most likely action, limiting to **one or two prominent buttons per view**. Use **style—not size—to distinguish the preferred choice** among sibling buttons.
- **Liquid Glass color**: When content-layer backgrounds are bright and colorful, prefer the default monochromatic appearance for button labels rather than matching content colors.
- **Clear content & labels**: Prefer recognizable SF Symbols for standard actions (with hover tooltips on macOS/visionOS), or short verb-first text labels in title-style capitalization when text is clearer.
- **Button roles**: Assign the **Primary** role to the default action (responds to Return and can close sheets/alerts), but **never assign Primary to a destructive action** even if it's the most likely choice.
- **iOS/iPadOS activity indicators**: Configure buttons to show an inline activity indicator and updated label (e.g., "Checking out…") for actions that don't complete instantaneously.
- **macOS button types**:
  - *Push buttons*: Standard button; append a trailing ellipsis (`…`) when it opens another window/view/app; use flexible-height only for tall/two-line content; consider supporting trackpad spring loading.
  - *Square (gradient) buttons*: Symbol-only buttons inside/beneath a view (e.g., table +/-), never in toolbars or window frames, and without introductory labels.
  - *Help buttons*: System circular `?` button, max one per window, placed in the view (lower corner opposite dismissal buttons), never in toolbars/status bars.
  - *Image buttons*: Place in views (not toolbars), with ~10 px padding around the image and no system border; put optional labels below.
- **visionOS & watchOS**: In visionOS, prefer circular/capsule buttons (`ButtonBorderShape`) with `Material.thin` over glass windows and ≥60 pt center-to-center spacing. In watchOS, inline buttons use `.capsule`, and corner toolbar buttons adopt Liquid Glass.

## SwiftUI APIs
- `Button`
- `ButtonBorderShape.circle`
- `ButtonBorderShape.capsule`
- `ButtonBorderShape.roundedRectangle`
- `Material.thin`
