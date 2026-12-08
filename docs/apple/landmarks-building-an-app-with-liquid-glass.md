# Landmarks: Building an app with Liquid Glass

Source: https://developer.apple.com/documentation/swiftui/landmarks-building-an-app-with-liquid-glass

## Rules & Key Guidance

- Use `NavigationSplitView` to organize and navigate content while taking advantage of Liquid Glass across iPhone, iPad, and Mac.
- Apply `.backgroundExtensionEffect()` to edge-to-edge hero `Image` views so they extend and blur under open sidebars and inspectors.
- Place text/button overlays **after** `.backgroundExtensionEffect()` so only the image extends under the sidebar or inspector, not the overlay controls.
- Align horizontal `ScrollView`s to the leading and trailing edges of their containing view so horizontally scrolling items can scroll underneath an open sidebar or inspector.
- Rely on system-provided Liquid Glass in toolbars and organize toolbar items into logical related groups rather than placing all buttons in a single group.
- Apply `.glassEffect(_:in:)` to custom views (such as activity badges) and wrap them with their toggle button in a `GlassEffectContainer` with unique `.glassEffectID(_:in:)` identifiers to get fluid morphing animations.
- Build dynamic, multi-layer app icons (e.g., 4 layers) in Icon Composer so the system produces specular highlights and supports light, dark, clear, and tinted icon variants.

## SwiftUI APIs & Examples

- `NavigationSplitView`
- `Image`
- `View.backgroundExtensionEffect()`
- `View.glassEffect(_:in:)`
- `GlassEffectContainer`
- `View.glassEffectID(_:in:)`

No inline code snippets appear on this overview page; detailed code examples are in the linked Landmarks sub-articles.
