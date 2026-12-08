# Split views

URL: https://developer.apple.com/design/human-interface-guidelines/split-views

## Rules & Key Guidance
- A split view presents multiple adjacent panes (primary, secondary, and optional tertiary) to expose multiple levels of hierarchy at once or supplement a primary workspace (e.g., sidebar + canvas + inspector).
- **Persistently highlight selection**: Keep the current selection highlighted in each pane that leads to the detail view so the relationship between panes remains clear.
- **Drag and drop**: Consider supporting drag and drop between panes to let users move content across hierarchy levels.
- **iOS**: Prefer split views in regular environments, not compact ones (like iPhone portrait), where multiple panes cause wrapping or truncation.
- **iPadOS**: Support two or three vertical panes and account for narrow, compact, and intermediate fluidly resizable window widths with logical navigation between panes.
- **macOS orientation & resizing**: Arrange panes vertically, horizontally, or both (`VSplitView`, `HSplitView`) with draggable dividers. Set reasonable minimum and maximum pane sizes so dividers never appear to disappear.
- **macOS hiding & revealing panes**: Allow hiding panes (e.g., navigator or notes) for focused editing, and provide multiple ways to reveal them (toolbar button, menu command, keyboard shortcut).
- **macOS thin dividers**: Prefer the 1-point thin divider style (`NSSplitView.DividerStyle`) to maximize content space; only use thicker dividers when strong linear elements on both sides make a thin divider hard to see.
- **visionOS**: Prefer a split view over opening a new window for supplementary information; use a sheet for brief, focused tasks.

## SwiftUI APIs
- `NavigationSplitView`
- `VSplitView`
- `HSplitView`
