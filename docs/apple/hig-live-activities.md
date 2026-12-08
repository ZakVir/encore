# Live Activities

URL: https://developer.apple.com/design/human-interface-guidelines/live-activities

## Rules & Key Guidance

- **Use Live Activities for bounded, glanceable tasks (up to ~8 hours).** Focus on essential at-a-glance progress/status; never display ads, promotions, or sensitive/private data (redact or summarize sensitive info).
- **Support all required presentations:** Compact (leading + trailing in Dynamic Island), Minimal (attached/detached when multiple activities are active), Expanded (touch-and-hold), and Lock Screen (banner; also scales 2x in StandBy). Active iPhone Live Activities also appear automatically in the macOS menu bar (clicking opens iPhone Mirroring), Apple Watch Smart Stack, and CarPlay Dashboard.
- **Support limited-width presentations.** Adapt compact/minimal views to fit a 28 pt circle (e.g., landscape Dynamic Island) using short abbreviations or graphics; if both sides don't make sense, use leading only.
- **Use legible typography, consistent margins, and concentric shapes.** Use medium weight or heavier text; use 14 pt standard margins on Lock Screen; use `ContainerRelativeShape` for concentric rounded corners; keep compact views snug against the TrueDepth camera without obscuring status bar info.
- **Color and contrast:** Dynamic Island uses an opaque black background—use bold brand colors and tint the key line to match; on Lock Screen, ensure contrast in Light, Dark, and reduced-luminance Always-On displays (and red-tinted Night Mode in StandBy), and verify the generated dismiss button color.
- **Animate updates purposefully (max 2s duration).** Preserve existing layout elements during transitions to avoid collisions; note that animations don't run on Always-On displays.
- **Keep interactivity minimal and deep-link accurately.** Tapping must open directly to the relevant app screen; limit interactive buttons/toggles to essential single actions (e.g., play/pause) and note CarPlay deactivates interactive controls.
- **Manage lifecycle responsibly.** Start at expected times, let users turn Live Activities off in-app, update only when content changes, alert only for crucial updates (don't duplicate with push notifications), and end immediately when the task completes (with a proportional custom dismissal time, typically 15–30 minutes).

## SwiftUI APIs

- `EnvironmentValues.isDynamicIslandLimitedInWidth`
- `ContainerRelativeShape`
- `View.activitySystemActionForegroundColor(_:)`
- `View.padding(_:_:)`
