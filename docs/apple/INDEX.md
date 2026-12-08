# Apple Documentation Index — Encore (macOS + iOS 26)

Index of Apple Liquid Glass, Landmarks sample, Human Interface Guidelines (HIG), and WWDC25 notes for building **Encore**. All 35 pages were fetched directly from `developer.apple.com` (0 404s).

---

## Liquid Glass & SwiftUI Reference

- [liquid-glass.md](liquid-glass.md) — High-level overview of Liquid Glass, automatic adoption via standard components, design principles, and Icon Composer / edge-to-edge layout highlights.
- [adopting-liquid-glass.md](adopting-liquid-glass.md) — Comprehensive adoption checklist covering removing custom chrome backgrounds, button styles, scroll edge effects, concentric shapes, split views, toolbar grouping, search tabs, and `UIDesignRequiresCompatibility`.
- [applying-liquid-glass-to-custom-views.md](applying-liquid-glass-to-custom-views.md) — Guide to `glassEffect(_:in:)`, modifier ordering, `GlassEffectContainer(spacing:)`, `glassEffectUnion(id:namespace:)`, and morphing transitions with `glassEffectID(_:in:)` and `GlassEffectTransition`.
- [glasseffect.md](glasseffect.md) — API reference for `View.glassEffect(_:in:)`, detailing its default `Glass.regular` + `Capsule` behavior, bounds anchoring, and container pairing.
- [glass.md](glass.md) — API reference for `struct Glass`, covering `.regular`, `.clear`, `.identity`, `.interactive(_:)`, and `.tint(_:)`.
- [glasseffectcontainer.md](glasseffectcontainer.md) — API reference for `GlassEffectContainer`, explaining how it batches glass rendering for performance and controls shape blending via `spacing`.

## Apple Sample App — Landmarks

- [landmarks-building-an-app-with-liquid-glass.md](landmarks-building-an-app-with-liquid-glass.md) — Overview of the Landmarks sample app's Liquid Glass architecture (`NavigationSplitView`, background extension, horizontal scrolling under sidebars, toolbar grouping, custom badges, and Icon Composer).
- [landmarks-applying-a-background-extension-effect.md](landmarks-applying-a-background-extension-effect.md) — Step-by-step pattern for edge-aligned images with `.backgroundExtensionEffect()` applied before `.overlay(...)` so only the image mirrors and blurs beneath sidebars/inspectors.
- [landmarks-refining-the-system-provided-glass-effect-in-toolbars.md](landmarks-refining-the-system-provided-glass-effect-in-toolbars.md) — Pattern for organizing system Liquid Glass toolbars into logical sections using `ToolbarItemGroup` and `ToolbarSpacer(.fixed)` / `.flexible`.
- [landmarks-displaying-custom-activity-badges.md](landmarks-displaying-custom-activity-badges.md) — Pattern for floating Liquid Glass badges and a `.buttonStyle(.glass)` toggle button inside `GlassEffectContainer` with `glassEffectID(_:in:)` and `withAnimation` morphing.

## Human Interface Guidelines (HIG)

- [hig-home.md](hig-home.md) — Overview of the Apple HIG structure, core design foundations (accessibility, color, layout, materials, typography), and macOS productivity guidance.
- [hig-materials.md](hig-materials.md) — Liquid Glass (`regular` vs. `clear` with 35% dimming over bright media, never in the content layer) vs. standard materials (`ultraThin`–`thick`), vibrancy, and macOS blending modes.
- [hig-toolbars.md](hig-toolbars.md) — Toolbar anatomy (leading/center/trailing, max 3 groups), Liquid Glass and `ScrollEdgeEffectStyle`, borderless SF Symbols, `.prominent` primary action, and macOS menu bar parity.
- [hig-tab-bars.md](hig-tab-bars.md) — Top-level navigation-only rules, Liquid Glass bottom bar and `TabBarMinimizeBehavior` with attached accessories on iOS, and `sidebarAdaptable` / customizable top tab bars on iPadOS.
- [hig-sidebars.md](hig-sidebars.md) — Floating Liquid Glass sidebars with `backgroundExtensionEffect()`, 2-level hierarchy limit, SF Symbols/accent colors, `sidebarAdaptable` vs. `NavigationSplitView`, and macOS resizing/bottom-edge guidance.
- [hig-split-views.md](hig-split-views.md) — Multi-pane hierarchy navigation (`NavigationSplitView`, `HSplitView`, `VSplitView`), persistent selection, drag-and-drop, and macOS thin dividers, pane hiding, and min/max sizing.
- [hig-sheets.md](hig-sheets.md) — Modal vs. nonmodal sheets, avoiding stacked sheets, Done/Cancel/Back button pairing, iOS detents/grabbers, and macOS cardlike sheets with multi-window independence.
- [hig-menus.md](hig-menus.md) — Verb-based title-case labels, ellipses, uniform per-group icons, logical grouping, single-level submenus (≤5 items), toggled items, and iOS/iPadOS small/medium/large layouts.
- [hig-the-menu-bar.md](hig-the-menu-bar.md) — Standard macOS/iPadOS menu ordering (App, File, Edit, Format, View, App-specific, Window, Help), dynamic modifier items, iPadOS differences, and macOS `MenuBarExtra` rules.
- [hig-buttons.md](hig-buttons.md) — Button style/content/role hierarchy, 44×44 pt hit targets, Liquid Glass monochromatic labels, never assigning Primary to destructive actions, and macOS push/square/help/image button rules.
- [hig-lists-and-tables.md](hig-lists-and-tables.md) — Text-first row layouts, selection feedback, truncation/headings, iOS disclosure vs. info buttons, macOS column sorting/resizing/alternating rows/outline views, and SwiftUI `List`/`ListStyle`/`Table`.
- [hig-typography.md](hig-typography.md) — Platform default/minimum sizes (iOS 17/11 pt, macOS 13/10 pt), avoiding light weights, SF/NY variable fonts, built-in text styles, Dynamic Type (AX1–AX5), and SwiftUI `Font.Design`/`Font.leading(_:)`.
- [hig-color.md](hig-color.md) — Semantic system colors, light/dark/Increased Contrast variants (including for single-appearance Liquid Glass adaptivity), sparing Liquid Glass tinting, Display P3 management, and SwiftUI `Color`/`ColorPicker`.
- [hig-sf-symbols.md](hig-sf-symbols.md) — The 4 rendering modes, SF Symbols 7 gradients and Draw On/Off, variable color for change (not depth), weights/scales/variants, symbol animations, custom symbol rules, and SwiftUI `Image.renderingMode(_:)`/`SymbolEffect`.
- [hig-motion.md](hig-motion.md) — Adaptive system motion (including Liquid Glass touch vs. trackpad), purposeful/optional/cancellable feedback motion, and avoiding animation on frequent controls.
- [hig-playing-audio.md](hig-playing-audio.md) — Silent mode/volume/headphone expectations, `AVAudioSession` categories, external audio control etiquette, and interruption handling (`shouldResume`/`notifyOthersOnDeactivation`).
- [hig-live-activities.md](hig-live-activities.md) — Compact/Minimal/Expanded/Lock Screen/StandBy/macOS menu bar presentations, 28 pt limited-width layouts, 14 pt margins, 2s animation limits, lifecycle management, and SwiftUI `ContainerRelativeShape`/`isDynamicIslandLimitedInWidth`.
- [hig-widgets.md](hig-widgets.md) — System/Accessory families, `fullColor`/`accented`/`vibrant` rendering modes with Liquid Glass clear/tinted appearances, 16 pt margins, ≥11 pt text, StandBy/CarPlay, and SwiftUI `ContainerRelativeShape`/`widgetAccentable(_:)`.
- [hig-app-icons.md](hig-app-icons.md) — Layered Icon Composer files with Liquid Glass effects, unmasked 1024×1024 px vector layers, all 6 appearance variants (default/dark/clear/tinted), and avoiding baked-in effects.
- [hig-accessibility.md](hig-accessibility.md) — 200% text scaling, WCAG AA contrast ratios (4.5:1 / 3:1), minimum control sizes/padding (iOS 44/28 pt, macOS 28/20 pt), gesture alternatives, Reduce Motion, and Assistive Access.

## WWDC25 Sessions

- [wwdc2025-219-meet-liquid-glass.md](wwdc2025-219-meet-liquid-glass.md) — Core Liquid Glass design rules (lensing, floating nav layer, no glass-on-glass, Regular vs. Clear variant conditions, selective tinting, scroll edge effects, automatic accessibility modifiers).
- [wwdc2025-356-get-to-know-the-new-design-system.md](wwdc2025-356-get-to-know-the-new-design-system.md) — System-wide design rules covering concentric shapes (fixed/capsule/concentric), macOS control sizes, bar grouping, persistent tab accessories, soft/hard scroll edge effects, background extension behind sidebars, and cross-device symbol continuity.
- [wwdc2025-323-build-a-swiftui-app-with-the-new-design.md](wwdc2025-323-build-a-swiftui-app-with-the-new-design.md) — SwiftUI adoption guidance and code examples for `.backgroundExtensionEffect()`, tab bar minimization/accessories, sheet zoom transitions, `ToolbarSpacer`, `.scrollEdgeEffectStyle`, search patterns, `.glass`/`.glassProminent` buttons, `.containerConcentric`, `.glassEffect()`, and `GlassEffectContainer`.
- [wwdc2025-284-build-a-uikit-app-with-the-new-design.md](wwdc2025-284-build-a-uikit-app-with-the-new-design.md) — UIKit adoption guidance and code examples for `tabBarMinimizeBehavior`/`UITabAccessory`, `UIBackgroundExtensionView`, bar grouping & subtitles, `UIScrollEdgeElementContainerInteraction`, zoom/action-sheet anchoring, search placements, glass button configs, slider ticks/neutralValue, `UIGlassEffect`, and `UIGlassContainerEffect`.
- [wwdc2025-310-build-an-appkit-app-with-the-new-design.md](wwdc2025-310-build-an-appkit-app-with-the-new-design.md) — AppKit adoption guidance and code examples for `NSToolbar` glass/tinting/`NSItemBadge`, `NSSplitViewController` safe-area extension & `NSBackgroundExtensionView`, `NSView.LayoutRegion` corner adaptation, `prefersCompactControlSizeMetrics`/`tintProminence`, `NSGlassEffectView`, and `NSGlassEffectContainerView`.

---

## API Cheat Sheet

Exact SwiftUI signatures verified from `developer.apple.com/documentation/swiftui/*.md` (iOS 26 / macOS 26 unless noted).

### `glassEffect(_:in:)`
Applies the Liquid Glass effect behind and over a view (defaults to `Glass.regular` in a `Capsule`).
```swift
nonisolated func glassEffect(
    _ glass: Glass = .regular,
    in shape: some Shape = DefaultGlassEffectShape()
) -> some View
```
```swift
Text("Hello, World!")
    .font(.title)
    .padding()
    .glassEffect()
```

### `Glass`
Configuration value for Liquid Glass variants and modifiers (`Equatable`, `Sendable`).
```swift
struct Glass {
    static var regular: Glass
    static var clear: Glass
    static var identity: Glass
    func tint(_ color: Color?) -> Glass
    func interactive(_ isEnabled: Bool = true) -> Glass
}
```
```swift
.glassEffect(.regular.tint(.orange).interactive(), in: .rect(cornerRadius: 16))
```

### `GlassEffectContainer`
Batches multiple Liquid Glass shapes for rendering performance and proximity blending/morphing.
```swift
@MainActor @preconcurrency
struct GlassEffectContainer<Content: View>: View {
    init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content)
}
```
```swift
GlassEffectContainer(spacing: 40.0) {
    HStack(spacing: 40.0) {
        Image(systemName: "scribble.variable").frame(width: 80, height: 80).glassEffect()
        Image(systemName: "eraser.fill").frame(width: 80, height: 80).glassEffect()
    }
}
```

### `glassEffectID(_:in:)`
Associates an identity with Liquid Glass effects inside a `GlassEffectContainer` to morph shapes during transitions.
```swift
nonisolated func glassEffectID(
    _ id: (some Hashable & Sendable)?,
    in namespace: Namespace.ID
) -> some View
```
```swift
@Namespace private var namespace

GlassEffectContainer(spacing: 20) {
    if isExpanded {
        BadgeView().glassEffect().glassEffectID("badge", in: namespace)
    }
}
```

### `buttonStyle` — `.glass` and `.glassProminent`
System Liquid Glass button styles (`GlassButtonStyle` and `GlassProminentButtonStyle`, both conforming to `PrimitiveButtonStyle`).
```swift
nonisolated struct GlassButtonStyle: PrimitiveButtonStyle {
    init()
    init(_ glass: Glass)
}
nonisolated struct GlassProminentButtonStyle: PrimitiveButtonStyle {
    init()
}
```
```swift
Button("Mic") { toggleMic() }
    .buttonStyle(.glass)

Button("Start Dance") { startMoment() }
    .buttonStyle(.glassProminent)
```

### `ToolbarSpacer`
Creates fixed or flexible visual breaks between toolbar item groups (`ToolbarContent`, `CustomizableToolbarContent`).
```swift
nonisolated struct ToolbarSpacer: ToolbarContent, CustomizableToolbarContent {
    init(_ sizing: SpacerSizing = .flexible, placement: ToolbarItemPlacement = .automatic)
}
```
```swift
.toolbar(id: "main-toolbar") {
    ToolbarItem(id: "share") { ShareButton() }
    ToolbarSpacer(.fixed)
    ToolbarItem(id: "more") { MoreButton() }
}
```

### `backgroundExtensionEffect()`
Duplicates, mirrors, and blurs a view into adjacent safe areas (e.g., under sidebars or inspectors in a `NavigationSplitView`).
```swift
@MainActor @preconcurrency
func backgroundExtensionEffect() -> some View
```
```swift
NavigationSplitView {
    SidebarView()
} detail: {
    BannerView()
        .backgroundExtensionEffect()
}
```

### `tabViewBottomAccessory(content:)`
Places a persistent accessory view (e.g., mini player) above the iOS tab bar, or inline when collapsed. Read `@Environment(\.tabViewBottomAccessoryPlacement)` to adapt layout. *(iOS 26+, iPadOS 26+, Mac Catalyst 26+)*
```swift
nonisolated func tabViewBottomAccessory<Content: View>(
    @ContentBuilder content: () -> Content
) -> some View
```
```swift
TabView {
    Tab("Home", systemImage: "house") { HomeView() }
}
.tabViewBottomAccessory {
    NowPlayingBar()
}
```

### `tabBarMinimizeBehavior(_:)`
Configures when the tab bar minimizes on scroll (e.g. `.onScrollDown`).
```swift
nonisolated func tabBarMinimizeBehavior(_ behavior: TabBarMinimizeBehavior) -> some View
```
```swift
TabView {
    Tab("Library", systemImage: "music.note.list") { LibraryView() }
}
.tabBarMinimizeBehavior(.onScrollDown)
```

### `Tab` with `role: .search`
Designates a dedicated search tab (`TabRole.search`, iOS 18+ / macOS 15+), rendered as a separated search button in iOS 26 Liquid Glass tab bars.
```swift
static var search: TabRole { get }
```
```swift
TabView {
    Tab("Mix", systemImage: "waveform") { MixView() }
    Tab(role: .search) { SearchView() }
}
```

### `matchedTransitionSource(id:in:)` + `navigationTransition(_:)` (`.zoom`)
Pairs a source view with a destination view (in `NavigationStack` or a sheet) for a fluid zoom transition. *(iOS 18+ / macOS 15+)*
```swift
nonisolated func matchedTransitionSource(
    id: some Hashable,
    in namespace: Namespace.ID
) -> some View

nonisolated func navigationTransition(_ style: some NavigationTransition) -> some View
```
```swift
@Namespace private var namespace

NavigationLink {
    DetailView()
        .navigationTransition(.zoom(sourceID: item.id, in: namespace))
} label: {
    ItemCard(item: item)
        .matchedTransitionSource(id: item.id, in: namespace)
}
```

### `inspector(isPresented:content:)`
Presents a context-dependent inspector (trailing column in regular width / macOS, sheet in compact width). *(iOS 17+ / macOS 14+)*
```swift
nonisolated func inspector<V: View>(
    isPresented: Binding<Bool>,
    @ContentBuilder content: () -> V
) -> some View
```
```swift
MixEditorView()
    .inspector(isPresented: $showInspector) {
        TransitionInspectorView()
    }
```

### `ConcentricRectangle`
A rectangle whose corners automatically compute concentric radii relative to the enclosing container shape or device screen curvature.
```swift
struct ConcentricRectangle: Shape
```
```swift
RoundedCardView()
    .clipShape(ConcentricRectangle(corners: .concentric(minimum: 12), isUniform: true))
```
