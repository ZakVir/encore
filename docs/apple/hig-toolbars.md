# Toolbars

URL: https://developer.apple.com/design/human-interface-guidelines/toolbars

## Rules & Key Guidance
- A toolbar arranges frequently used commands, navigation controls, search fields, and the view title horizontally along the top (or bottom) edge in logical sections. Use a tab bar—not a toolbar—for navigating between top-level app areas.
- **Avoid overcrowding & manual overflow**: Choose items deliberately and define which items move to the overflow menu as widths narrow. On macOS and iPadOS, the system automatically adds an overflow menu—don't add one manually, and avoid layouts that overflow by default.
- **More menu & customization**: Put less important actions in a More menu only if needed. On macOS and iPadOS, consider letting people customize the toolbar (especially in productivity apps used for long sessions).
- **Liquid Glass & backgrounds**: Reduce custom toolbar backgrounds and tinted controls so they don't interfere with system effects. Let the content layer inform toolbar appearance, use `ScrollEdgeEffectStyle` when needed to separate toolbar from content, and prefer default monochromatic toolbar items over bright, colorful content.
- **Prefer standard components & concentric corners**: Standard toolbar controls automatically have corner radii concentric with bar corners; match this for any custom controls.
- **Titles**: Provide a concise title (under 15 characters) to orient users and distinguish multiple windows; never title a window with your app name, and omit the title if redundant.
- **Navigation & symbols**: Use standard Back and Close symbol buttons (no "Back"/"Close" text). Prefer recognizable, borderless SF Symbols over text labels (except actions like *Edit* that symbols don't represent well).
- **Prominent primary action**: Use the `.prominent` style for a single key action (e.g., Done or Submit) placed on the trailing edge.
- **Item groupings (max 3 groups)**: Place navigation, sidebar toggle, title, and document menu on the **leading edge** (non-customizable); common/customizable/overflowing controls in the **center area**; persistent items, inspector toggles, optional search, More menu, and primary action on the **trailing edge**.
- **Separate text-labeled actions**: Insert fixed space between text-labeled buttons (or between text and symbol buttons) so they don't visually merge into one control.
- **macOS menu bar parity**: On macOS, the toolbar sits in the top window frame (below or integrated with the title bar, without bezels on items). **Make every toolbar item available as a command in the menu bar**, since users can hide or customize the toolbar.

## SwiftUI APIs
- `Toolbars` (SwiftUI toolbar system)
- `ScrollEdgeEffectStyle`
- `.prominent` (toolbar/button style)
- `ToolbarItemPlacement.topBarLeading`
- `ToolbarItemPlacement.topBarTrailing`
- `ToolbarItemPlacement.bottomBar`
- `ToolbarItemPlacement.primaryAction`
