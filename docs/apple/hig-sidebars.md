# Sidebars

URL: https://developer.apple.com/design/human-interface-guidelines/sidebars

## Rules & Key Guidance
- A sidebar appears on the leading edge of a view for navigating between app areas or top-level collections (e.g., folders, playlists). Because it requires substantial space, prefer a tab bar—or a sidebar-adaptable tab bar—when space is limited.
- **Liquid Glass & background extension**: On iOS, iPadOS, and macOS, sidebars float in the Liquid Glass layer above content. Extend visually rich content beneath the sidebar by letting it scroll horizontally or applying `backgroundExtensionEffect()` to mirror and blur adjacent content under the sidebar.
- **Customization & disclosure**: When possible, let people customize sidebar items and their order. Use disclosure controls to group large hierarchies and keep vertical height manageable.
- **Limit hierarchy depth**: Show no more than **two levels** of hierarchy in a sidebar; for deeper hierarchies, use a split view with a content list column between the sidebar and detail view. Use succinct, descriptive group labels.
- **Hide/show support**: Let people hide/show the sidebar using standard platform interactions (iPadOS edge swipe; macOS toolbar toggle button and View > Show/Hide Sidebar menu commands). Avoid hiding the sidebar by default so it stays discoverable.
- **SF Symbols & accent color**: Use SF Symbols (or custom symbols, not bitmaps). By default, sidebar icons use the app/system accent color (respecting the user's macOS system accent color); use fixed colors sparingly only to clarify meaning or draw attention.
- **iOS/iPadOS adaptable vs. fixed sidebar**: Use `TabViewStyle.sidebarAdaptable` for a convertible tab bar/sidebar that adapts to window width and rotation; use `NavigationSplitView` to present a sidebar-only split view.
- **macOS sizing & layout**: Respect small/medium/large sidebar icon sizes from macOS General settings. Consider automatically collapsing the sidebar when the window shrinks, and **avoid putting critical information or actions at the bottom of a sidebar** since users often move windows partly offscreen.

## SwiftUI APIs
- `View.backgroundExtensionEffect()`
- `TabViewStyle.sidebarAdaptable`
- `NavigationSplitView`
- `ListStyle.sidebar`
