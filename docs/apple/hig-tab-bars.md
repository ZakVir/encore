# Tab bars

URL: https://developer.apple.com/design/human-interface-guidelines/tab-bars

## Rules & Key Guidance
- **Navigation only, not actions**: Use a tab bar strictly to navigate between top-level sections of an app while preserving each section's navigation state. Use a toolbar for actions on current view content.
- **Keep visible**: Keep the tab bar visible as people navigate sections (only modal views should cover it).
- **Appropriate tab count & no overflow**: Fewer tabs are easier to navigate; avoid overflow into a "More" tab on iOS/iPadOS. For complex hierarchies, consider a sidebar or a sidebar-adaptable tab bar (`sidebarAdaptable`).
- **Never disable or hide tabs**: Keep all tab bar buttons enabled even when a section's content is unavailable; explain the empty state inside the section instead.
- **Labels & SF Symbols**: Include concise (ideally single-word) tab labels and prefer filled SF Symbols so icons automatically adapt between compact (icon above label) and regular (icon beside label) layouts.
- **Badges**: Reserve red badges (number or exclamation point) for critical new/updated information so their meaning isn't diluted.
- **Liquid Glass color & legibility**: On iOS, the tab bar floats at the bottom on a Liquid Glass background. Avoid matching tab label colors to bright, colorful content-layer backgrounds—prefer a monochromatic appearance or a clearly differentiated accent color.
- **iOS attached accessory & minimize on scroll**: For tab bars with an attached accessory (e.g., MiniPlayer), you can minimize the tab bar and move the accessory inline when scrolling down (`TabBarMinimizeBehavior`); tapping a tab or scrolling to top restores it. A dedicated trailing search tab is also supported.
- **iPadOS top tab bar & customization**: On iPadOS, the tab bar appears near the top and can be fixed (`tabBarOnly`) or convertible to a sidebar (`sidebarAdaptable`). Consider letting users customize tabs (`TabViewCustomization`), aiming for 5 or fewer default tabs. To show a sidebar only (non-convertible), use `NavigationSplitView`.

## SwiftUI APIs
- `TabView`
- `TabBarMinimizeBehavior`
- `TabViewBottomAccessoryPlacement`
- `TabViewStyle.tabBarOnly`
- `TabViewStyle.sidebarAdaptable`
- `TabViewCustomization`
- `NavigationSplitView`
