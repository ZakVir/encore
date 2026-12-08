# Build a SwiftUI app with the new design (WWDC25 Session 323)

URL: https://developer.apple.com/videos/play/wwdc2025/323/

## Rules & Key Guidance

- **Recompile with Xcode 26 first**: Standard app structures (`NavigationSplitView`, `TabView`, sheets), toolbars, search, and controls automatically adopt Liquid Glass and refreshed geometry when built with the Xcode 26 SDKs.
- **Extend hero content behind floating sidebars without clipping**: Apply `.backgroundExtensionEffect()` so artwork mirrors and blurs outside the safe area behind the floating `NavigationSplitView` sidebar while keeping the main content visible.
- **Minimize iPhone tab bars on scroll and adapt bottom accessories**: Use `.tabBarMinimizeBehavior(.onScrollDown)` and `.tabViewBottomAccessory { ... }`, reading `@Environment(\.tabViewBottomAccessoryPlacement)` to switch between compact (`.inline`) and full layouts.
- **Remove custom sheet and toolbar backgrounds**: Partial-height sheets are inset with a Liquid Glass background by default and transition to opaque at full height—remove custom `.presentationBackground(...)` overrides and extra backgrounds/darkening behind toolbars so automatic scroll edge effects work properly.
- **Morph sheets from toolbar buttons**: Mark the presenting toolbar item with `.matchedTransitionSource(id:in:)` and the sheet content with `.navigationTransition(.zoom(sourceID:in:))`. Menus, popovers, alerts, and confirmation dialogs morph automatically.
- **Structure toolbars with `ToolbarSpacer` and selective tinting**: Toolbar items group automatically on Liquid Glass. Use `ToolbarSpacer(.fixed)` to separate unrelated groups, `ToolbarSpacer(.flexible)` to push groups apart, `.sharedBackgroundVisibility(.hidden)` for items that shouldn't share a glass background (e.g., avatars), and `.badge(...)` for indicators. Toolbar icons default to monochrome; tint only to convey meaning (e.g., primary action).
- **Tune scroll edge effects for dense UIs**: Scroll views automatically apply a soft blur/fade edge effect under toolbars; use `.scrollEdgeEffectStyle(.hard, for: .top)` for denser UIs with many floating elements.
- **Adopt the two standard search patterns**: Place `.searchable(text:)` on `NavigationSplitView` (top-trailing on iPad/Mac, bottom on iPhone) with optional `.searchToolbarBehavior(.minimize)`, or use `Tab(role: .search)` inside a `TabView` with `.searchable(text:)`.
- **Update controls for new shapes, sizes, and glass styles**: Bordered buttons default to capsule (mini/small/medium stay rounded-rect on macOS); use `.buttonBorderShape(.capsule)`, `.controlSize(...)` (including extra large), `.buttonStyle(.glass)`, and `.buttonStyle(.glassProminent)`. Sliders support tick marks (`step` or `ticks` closure) and `neutralValue` track fill anchors.
- **Match container corners automatically**: Use `.rect(corner: .containerConcentric)` so custom controls stay concentric with their container or display.
- **Always group nearby custom glass views in `GlassEffectContainer`**: Apply `.glassEffect()` (default capsule) with optional shape, `.tint(...)`, and `.interactive()`. Because "glass can not sample other glass," wrap nearby glass elements in `GlassEffectContainer` to share a sampling region and enable fluid morphing via `.glassEffectID(_:in:)`.

## APIs & Code Examples

### Background Extension & Tab Bar
```swift
Image(landmark.backgroundImageName)
    .resizable()
    .aspectRatio(contentMode: .fill)
    .backgroundExtensionEffect()
```
```swift
TabView {
    // tabs
}
.tabBarMinimizeBehavior(.onScrollDown)
.tabViewBottomAccessory {
    MusicPlaybackView()
}
// Inside accessory view:
@Environment(\.tabViewBottomAccessoryPlacement) var placement
// Check `placement == .inline`
```

### Sheet Zoom Transition from Toolbar
```swift
@Namespace private var namespace

ContentView()
    .toolbar {
        ToolbarItem(placement: .bottomBar) {
            Button { isPresented = true } label: { Image(systemName: "map") }
                .matchedTransitionSource(id: "transition-id", in: namespace)
        }
    }
    .sheet(isPresented: $isPresented) {
        SheetContent()
            .navigationTransition(.zoom(sourceID: "transition-id", in: namespace))
    }
```

### Toolbars & Scroll Edge Effects
```swift
.toolbar {
    ToolbarItem { ShareLink() }
    ToolbarSpacer(.fixed)
    ToolbarItem { FavoriteButton() }
    ToolbarItem { CollectionsButton() }
    ToolbarSpacer(.flexible, placement: .bottomBar)
    DefaultToolbarItem(kind: .search, placement: .bottomBar)
}
```
```swift
ToolbarItem { ProfileButton() }
    .sharedBackgroundVisibility(.hidden)

Button("Notifications", systemImage: "bell") { }
    .badge(modelData.notifications.count)

ScrollView { /* content */ }
    .scrollEdgeEffectStyle(.hard, for: .top)
```

### Search
```swift
NavigationStack { DetailContent() }
    .searchable(text: $searchText)
    .searchToolbarBehavior(.minimize)

TabView {
    Tab(role: .search) { NavigationStack { SearchTabContent() } }
}
.searchable(text: $searchText)
```

### Controls & Concentricity
```swift
Button("Get Started") { }.buttonStyle(.glassProminent)
Button("Learn More") { }.buttonStyle(.glass)
Button(…) .buttonBorderShape(.capsule)

CustomControl()
    .background(.tint, in: .rect(corner: .containerConcentric))
```

### Custom Liquid Glass & Morphing Container
```swift
Label("Desert", systemImage: "sun.max.fill")
    .padding()
    .glassEffect(.regular.tint(.green)) // or .glassEffect(.regular.interactive()), .glassEffect(in: .rect(cornerRadius: 16))
```
```swift
@Namespace var namespace

GlassEffectContainer {
    VStack {
        if isExpanded {
            ForEach(badges) { badge in
                BadgeLabel(badge: badge)
                    .glassEffect()
                    .glassEffectID(badge.id, in: namespace)
            }
        }
        BadgeToggle()
            .buttonStyle(.glass)
            .glassEffectID("badgeToggle", in: namespace)
    }
}
```
