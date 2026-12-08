# glassEffect(_:in:)

Source: https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)

## Rules & Key Guidance

- Applies the Liquid Glass effect to a view (available starting in iOS 26, iPadOS 26, macCatalyst 26, macOS 26, tvOS 26, watchOS 26).
- Renders a shape anchored behind the view with the Liquid Glass material and applies the foreground effects of Liquid Glass over the view.
- Defaults to `Glass.regular` and `DefaultGlassEffectShape()` (a `Capsule` shape).
- Anchors the Liquid Glass to the view's bounds—for example, applying `.padding()` before `.glassEffect()` causes the material to fill the entire padded frame.
- Typically used inside a `GlassEffectContainer` to combine multiple Liquid Glass shapes into a single shape that can morph into one another.

## SwiftUI APIs & Examples

- `nonisolated func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View`
- Related types: `Glass`, `Glass.regular`, `Capsule`, `DefaultGlassEffectShape`, `GlassEffectContainer`

```swift
Text("Hello, World!")
    .font(.title)
    .padding()
    .glassEffect()
```
