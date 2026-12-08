# Widgets

URL: https://developer.apple.com/design/human-interface-guidelines/widgets

## Rules & Key Guidance

- **Focus on timely, glanceable content tied to your app's core purpose.** Prefer dynamic information that changes throughout the day; avoid merely replicating an app icon or mirroring widget UI inside your app.
- **Support appropriate sizes and contexts:** System family (small, medium, large, extra large on iPad/Mac/visionOS) and Accessory family (circular, corner, inline, rectangular on Lock Screen / watchOS). Only offer sizes that add value—don't just stretch a small widget to fill a larger size.
- **Design for all three rendering modes and Liquid Glass appearances:**
  - `fullColor`: Light and dark full-color designs (Home Screen, Mac Desktop/Notification Center).
  - `accented`: System removes background (applying a Liquid Glass background in clear appearance or tint in tinted appearance) and splits views into primary and accent groups (`widgetAccentable(_:)`).
  - `vibrant`: Desaturated, vibrant rendering for Lock Screen, Mac Desktop, and StandBy Night Mode (red tint)—use full-opacity opaque grayscale values for legibility and contrast.
- **Use full-color images judiciously.** In clear or tinted appearances, the system desaturates full-color images by default; reserve opting out of desaturation for media artwork (e.g., album art) at smaller dimensions than the widget.
- **Keep interactivity focused and deep-link directly.** Support simple buttons/toggles without building app-like layouts; ensure tapping non-control areas opens the exact relevant screen in your app.
- **Typography, margins, and concentric corners:** Prefer system fonts, text styles, and SF Symbols; keep text ≥ 11 pt and never rasterize text; use standard 16 pt margins (11 pt for tighter groupings; smaller on Mac Desktop/Lock Screen) and `ContainerRelativeShape` for concentric corner radii.
- **Updates, previews, and placeholders:** Refresh periodically via system date/time formatting and ≤ 2s animated transitions (use Live Activities for real-time updates); provide realistic gallery previews, recognizable semi-opaque placeholder layouts, and succinct action-verb descriptions.
- **StandBy & CarPlay:** Support removable backgrounds for small widgets so they scale cleanly in StandBy and CarPlay with large, glanceable text.

## SwiftUI APIs

- `ContainerRelativeShape`
- `View.padding(_:_:)`
- `Font` / `Font.custom(_:size:)`
- `View.widgetAccentable(_:)`
