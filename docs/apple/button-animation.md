# Button and control animation (Apple guidance)

Sources: HIG Buttons, Motion, Playing haptics; SwiftUI `Glass`, `symbolEffect(_:options:value:)`, `SymbolEffect`, `ReplaceSymbolEffect`, `sensoryFeedback(_:trigger:)`.

## Rules (HIG)
- **Buttons:** "Always include a press state for a custom button. Without a press state, a button can feel unresponsive." Hit targets at least 44×44 pt on iOS. Show progress inside a button for actions that don't finish instantly.
- **Motion:** "Add motion purposefully, supporting the experience without overshadowing it." "Make motion optional." "In apps, generally avoid adding motion to UI interactions that occur frequently." Standard controls already animate. "Let people cancel motion." "Consider using animated symbols where it makes sense." Liquid Glass reacts more strongly to direct touch.
- **Haptics:** use system patterns for their documented meanings; complement other feedback; avoid overusing them; prefer short haptics for discrete events; make them optional. Impact styles: light, medium, heavy, rigid, soft. Selection: a value is changing. Notification: success, warning, error.

## APIs used in Encore
- `.buttonStyle(.glass)` and `.glassProminent`: system press response (use for standalone controls).
- `Glass.interactive()`: `.glassEffect(.regular.interactive())` for a tappable custom glass surface.
- Plain glyph buttons inside a glass capsule (no glass on glass): a custom `ButtonStyle` reading `configuration.isPressed` (scale and dim, spring), via `PressableButtonStyle` in `Apps/Shared/EncoreButtonStyles.swift`.
- Symbol state changes: `.contentTransition(.symbolEffect(.replace))` for play ⇄ pause and mic ⇄ resume; `.symbolEffect(.bounce, value:)` once when the Mic turns on or off.
- Haptics (iPhone): `.sensoryFeedback(.impact(weight: .light), trigger:)` for the Mic and Play/Pause, `.selection` for mode switches, `.success` when an Emergency Skip starts.
- Reduce Motion: `@Environment(\.accessibilityReduceMotion)`: no scale, opacity only, and no symbol bounce.
