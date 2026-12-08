# Build an AppKit app with the new design (WWDC25 Session 310)

URL: https://developer.apple.com/videos/play/wwdc2025/310/

## Rules & Key Guidance

- **Let `NSToolbar` group items automatically and remove glass from non-interactive items**: AppKit automatically groups toolbar buttons on Liquid Glass and separates distinct control types (segmented controls, pop-ups, search). Override with `NSToolbarItemGroup` or spacers. For non-interactive items (custom titles, status indicators), remove glass with `toolbarItem.isBordered = false`.
- **Emphasize and badge toolbar items selectively**: Use `toolbarItem.style = .prominent` to tint glass with the accent color, `toolbarItem.backgroundTintColor` for a specific color, and `NSItemBadge` (`.count(...)`, `.text(...)`, `.indicator`) for new or pending content.
- **Remove legacy `NSVisualEffectView` from sidebars**: `NSSplitViewController` automatically gives sidebars floating Liquid Glass and inspectors edge-to-edge glass. Legacy sidebar `NSVisualEffectView`s block the new glass material and should be removed.
- **Extend content underneath floating sidebars**: Set `splitViewItem.automaticallyAdjustsSafeAreaInsets = true` on the **content** split item (not the sidebar) so it extends beneath the sidebar with an updated safe area. For artwork that shouldn't be obscured, wrap it in `NSBackgroundExtensionView` so it mirrors and blurs outside the safe area.
- **Avoid clipping at larger concentric window corners**: Windows with toolbars have larger corner radii. Use `NSView.LayoutRegion` (`layoutGuide(for: .safeArea(cornerAdaptation: .horizontal))` or `.vertical`) to inset controls cleanly away from window corners.
- **Use scroll edge effects via titlebar and split item accessories**: `NSScrollView` automatically applies soft or hard scroll edge effects under toolbars, titlebar accessories, and new `NSSplitViewItemAccessoryViewController`s (attached via `addTopAlignedAccessoryViewController` / `addBottomAlignedAccessoryViewController`).
- **Audit hard-coded control heights and adopt new sizes/shapes**: Mini, small, and medium controls are slightly taller on macOS Tahoe (still rounded-rect), while large and new extra-large controls are capsule-shaped. Use Auto Layout; for legacy high-density inspectors/popovers, set `prefersCompactControlSizeMetrics = true` (inherited down the hierarchy). Override control shapes with `borderShape` for concentricity.
- **Use glass bezel style, tint prominence, and slider `neutralValue`**: Apply the new glass bezel style (compatible with `bezelColor`) for floating buttons. Control visual weight with `tintProminence` (`.automatic`, `.none`, `.secondary`, `.primary`) on buttons and sliders, and anchor slider track fill with `neutralValue`.
- **Add recognizable symbol icons to menus**: Both menu bar menus and context menus now display a leading column of icons for key actions.
- **Place custom glass content inside `NSGlassEffectView.contentView`**: Never place `NSGlassEffectView` behind content as a sibling—setting `contentView` enables automatic legibility treatments and Auto Layout syncing. Customize with `cornerRadius` and `tintColor`.
- **Group nearby `NSGlassEffectView`s in `NSGlassEffectContainerView`**: Because "glass can't directly sample other glass," grouping nearby glass views in `NSGlassEffectContainerView` shares a single sampling pass (better performance and visual consistency), unifies adaptive appearance, and enables liquid melding controlled by `spacing`.

## APIs & Code Examples

### Toolbar Items & Badges
```swift
toolbarItem.isBordered = false
toolbarItem.style = .prominent
toolbarItem.backgroundTintColor = .systemGreen

NSItemBadge.count(4)
NSItemBadge.text("New")
NSItemBadge.indicator
```

### Split View Safe Area & Corner Avoidance
```swift
splitViewItem.automaticallyAdjustsSafeAreaInsets = true
```
```swift
let safeArea = layoutGuide(for: .safeArea(cornerAdaptation: .horizontal))
NSLayoutConstraint.activate([
    safeArea.leadingAnchor.constraint(equalTo: button.leadingAnchor),
    safeArea.trailingAnchor.constraint(greaterThanOrEqualTo: button.trailingAnchor),
    safeArea.bottomAnchor.constraint(equalTo: button.bottomAnchor)
])
```

### Control Prominence & Sizing
```swift
shuffleButton.tintProminence = .secondary
playNextButton.tintProminence = .secondary
playButton.keyEquivalent = "\r" // default button automatically uses primary prominence
```
Other control/structure APIs referenced in the transcript: `NSBackgroundExtensionView`, `NSSplitViewItemAccessoryViewController`, `prefersCompactControlSizeMetrics`, `borderShape`, `neutralValue`.

### Custom `NSGlassEffectView` & `NSGlassEffectContainerView`
```swift
let userInfoGlass = NSGlassEffectView()
userInfoGlass.contentView = userInfoView
userInfoGlass.cornerRadius = 999

let activityPickerGlass = NSGlassEffectView()
activityPickerGlass.contentView = activityPickerView
activityPickerGlass.cornerRadius = 999

let stack = NSStackView(views: [userInfoGlass, activityPickerGlass])
stack.orientation = .horizontal

let glassContainer = NSGlassEffectContainerView()
glassContainer.contentView = stack
```
