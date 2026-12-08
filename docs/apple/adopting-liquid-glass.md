# Adopting Liquid Glass

Source: https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass

## Rules & Key Guidance

- **Leverage system frameworks:** Standard components (bars, sheets, popovers, controls) automatically adopt Liquid Glass and dynamically adapt to element overlap, focus state, and accessibility settings when built with the latest SDKs.
- **Remove custom backgrounds on chrome:** Reduce or remove custom backgrounds in controls and navigation elements (split views, tab bars, toolbars, sheets, popovers) so they do not overlay or interfere with Liquid Glass or scroll edge effects.
- **Use custom Liquid Glass sparingly:** Limit custom Liquid Glass effects to the most important functional elements so they do not distract from underlying content.
- **Combine custom effects for performance:** Wrap multiple custom Liquid Glass views in a `GlassEffectContainer` to optimize rendering performance and enable fluid morphing.
- **Use standard button styles and spacing:** Prefer `.buttonStyle(.glass)` / `.glassProminent` over custom glass buttons; use standard spacing metrics and avoid overcrowding or layering Liquid Glass elements on top of each other.
- **Be judicious with color:** Use system colors or custom colors with light, dark, and increased-contrast variants so controls and navigation stay legible.
- **Test display & accessibility settings:** Verify custom elements, colors, and animations with user Liquid Glass appearance preferences, Reduce Transparency, and Reduce Motion.
- **Establish a distinct navigation layer:** Clearly separate content from floating navigation (tab bars, sidebars); use `NavigationSplitView` and `.inspector(isPresented:content:)` for fluid resizing and column reflow.
- **Extend content under sidebars/inspectors:** Audit safe areas next to sidebars/inspectors and apply `.backgroundExtensionEffect()` to mirror and blur adjacent hero imagery beneath them.
- **Maintain legibility under scrolling content:** System bars use scroll edge effects automatically; register custom bars with `safeAreaBar(edge:alignment:spacing:content:)` or configure `scrollEdgeEffectStyle(_:for:)`.
- **Use concentric rounded shapes:** Align nested control/container curvature to hardware and parent containers using `ConcentricRectangle` and `Shape.rect(corners:isUniform:)`.
- **Group toolbar items logically:** Separate unrelated toolbar groups with `ToolbarSpacer` (`.fixed`), prefer standard icons over text (do not mix text and icons in the same shared background), always provide accessibility labels, and hide items via `ToolbarContent.hidden(_:)` rather than hiding inner views.
- **Follow sheet, action sheet, list, and search conventions:** Keep sheet content clear of rounder corners; anchor action sheets (`confirmationDialog`) to their originating control; use title-style capitalization for section headers and `.grouped` form style; use `Tab(role: .search)` for semantic search tabs.
- **Compatibility opt-out:** To build with the latest SDKs while retaining the previous visual appearance, add `UIDesignRequiresCompatibility` to `Info.plist`.

## SwiftUI APIs & Examples

- **Visual refresh & custom glass:** `NavigationStack`, `NavigationSplitView`, `WindowStyle.titleBar`, `View.toolbar(content:)`, `View.glassEffect(_:in:)`, `GlassEffectContainer`
- **Controls & shapes:** `Button`, `Toggle`, `Slider`, `Stepper`, `Picker`, `TextField`, `PrimitiveButtonStyle.glass`, `PrimitiveButtonStyle.glassProminent`, `PrimitiveButtonStyle.glass(_:)`, `View.scrollEdgeEffectStyle(_:for:)`, `View.safeAreaBar(edge:alignment:spacing:content:)`, `Shape.rect(corners:isUniform:)`, `ConcentricRectangle`
- **Navigation, toolbars, modals, lists, focus:** `TabViewStyle.sidebarAdaptable`, `View.inspector(isPresented:content:)`, `View.backgroundExtensionEffect()`, `View.tabBarMinimizeBehavior(_:)`, `ToolbarSpacer`, `SpacerSizing.fixed`, `ToolbarContent.hidden(_:)`, `View.confirmationDialog(_:isPresented:titleVisibility:presenting:actions:)`, `Section.init(content:header:)`, `FormStyle.grouped`, `Tab(role: .search)`, `View.focusable(_:)`, `EnvironmentValues.isFocused`

```swift
// Minimize tab bar on scroll (iOS)
TabView {
    // ...
}
.tabBarMinimizeBehavior(.onScrollDown)

// Semantic search tab
Tab(role: .search) {
    // ...
}
```
