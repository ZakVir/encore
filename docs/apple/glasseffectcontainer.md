# GlassEffectContainer

Source: https://developer.apple.com/documentation/swiftui/glasseffectcontainer

## Rules & Key Guidance

- `GlassEffectContainer` is a SwiftUI `View` (available starting in OS 26.0) that combines multiple Liquid Glass shapes into a single shape capable of morphing individual shapes into one another.
- Use it together with the `glassEffect(_:in:)` modifier; each child view with a Liquid Glass effect contributes a shape to the container's set of shapes.
- SwiftUI renders the container's glass effects together, improving rendering performance and enabling shapes to interact and morph.
- Customize the `spacing` parameter to control how shapes interact: as shapes near each other, their paths begin to blend.
- A higher `spacing` value causes blending to begin sooner as shapes approach one another.

## SwiftUI APIs & Examples

- `@MainActor @preconcurrency struct GlassEffectContainer<Content> where Content : View` (conforms to `View`, `Sendable`, `SendableMetatype`)
- `init(spacing: CGFloat?, content: () -> Content)`
- Related: `View.glassEffect(_:in:)`

No standalone code snippet is included on this symbol page (see [applying-liquid-glass-to-custom-views.md](applying-liquid-glass-to-custom-views.md) for usage examples).
