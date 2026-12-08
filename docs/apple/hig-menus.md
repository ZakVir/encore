# Menus

URL: https://developer.apple.com/design/human-interface-guidelines/menus

## Rules & Key Guidance
- **Clear, succinct labels**: Use verb or verb-phrase labels for actions (e.g., View, Close, Select), title-style capitalization, and omit articles (*a*, *an*, *the*) to save space.
- **Ellipses & availability**: Append an ellipsis (`…`) when an action requires additional input before completing. Dim unavailable items rather than hiding them, and keep a menu (or submenu) openable even when all its items are unavailable so users can discover commands.
- **Menu item icons**: Use standard system icons consistently for common actions (Share, Print, Search). Use icons sparingly and purposefully; apply a **uniform visual treatment** within each group (either every item in a group has an icon, or none do).
- **Organization & grouping**: List important or frequently used items first. Group logically related commands together—even if some are used less often—and separate groups with separators. Keep menus concise unless they hold dynamic/user-defined content (e.g., History, Bookmarks).
- **Submenus**: Use submenus sparingly (e.g., when a term repeats across 3+ items like *Sort by*). Limit submenus to **one level deep** and about **five items** max. Prefer submenus over indented items.
- **Toggled items**: Use changeable labels (e.g., *Show Map* / *Hide Map*, adding verbs if state vs. action is unclear) or checkmarks to indicate active attributes, and consider a command (e.g., *Plain*) to clear multiple toggled attributes at once.
- **iOS/iPadOS layouts**: Choose **Large** (default list), **Medium** (top row of 3 icon+label items above list), or **Small** (top row of 4 icon-only items for closely related groups like Bold/Italic/Underline/Strikethrough).
- **visionOS**: Place menus near the content they control, and prefer `BreakthroughEffect.subtle` (default for `.automatic`) when overlapping 3D content.

## SwiftUI APIs
- `Menu`
- `View.presentationBreakthroughEffect(_:)`
- `BreakthroughEffect.automatic`
- `BreakthroughEffect.subtle`
- `BreakthroughEffect.prominent`
- `BreakthroughEffect.none`
