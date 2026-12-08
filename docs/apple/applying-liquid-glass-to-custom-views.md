# Applying Liquid Glass to custom views

Source: https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views

## Rules & Key Guidance

- Use `glassEffect(_:in:)` to apply Liquid Glass to custom views; by default it uses `Glass.regular` inside a `Capsule` shape behind the view's content.
- Customize the shape (e.g., `.rect(cornerRadius:)` for larger components), assign a `.tint(_:)` color to suggest prominence, and add `.interactive()` for touch and pointer reactions matching `.buttonStyle(.glass)`.
- Apply `glassEffect(_:in:)` **after** other modifiers that affect the appearance of the view (such as `.font()`, `.padding()`, `.frame()`), because it captures the content to send to the container to render.
- Wrap multiple Liquid Glass views in a `GlassEffectContainer` for best rendering performance and to enable shapes to blend and morph during transitions.
- Control blending via `GlassEffectContainer(spacing:)`: a larger spacing value causes effects to blend sooner; if container spacing is larger than the interior stack's spacing, effects blend together at rest.
- Use `glassEffectUnion(id:namespace:)` when multiple views should contribute to a single unified Liquid Glass shape even at rest (useful for dynamic views or views outside a single stack).
- Coordinate morphing transitions with `glassEffectID(_:in:)` using a `@Namespace` so SwiftUI animates shapes appearing/disappearing across view hierarchy changes.
- Use `GlassEffectTransition.matchedGeometry` (the default) for effects within the container's spacing, and `GlassEffectTransition.materialize` with `withAnimation(_:_:)` for effects farther apart or simpler/custom transitions.
- `glassEffectID(_:in:)` and `glassEffectTransition(_:)` only affect content during view hierarchy transitions or animations.
- Limit the number of `GlassEffectContainer`s and simultaneous onscreen Liquid Glass effects (especially outside containers) to avoid degrading rendering performance.

## SwiftUI APIs & Examples

- `View.glassEffect(_:in:)`
- `Glass`, `Glass.regular`, `Glass.tint(_:)`, `Glass.interactive(_:)`
- `Capsule`, `Circle`, `.rect(cornerRadius:)`
- `GlassEffectContainer(spacing:content:)`
- `View.glassEffectUnion(id:namespace:)`
- `View.glassEffectID(_:in:)`, `View.glassEffectTransition(_:)`
- `GlassEffectTransition`, `GlassEffectTransition.matchedGeometry`, `GlassEffectTransition.materialize`
- `@Namespace`, `withAnimation(_:_:)`, `PrimitiveButtonStyle.glass`

```swift
// Basic, custom shape, and tinted interactive glass
Text("Hello, World!")
    .font(.title)
    .padding()
    .glassEffect(.regular.tint(.orange).interactive())

// Morphing views inside a GlassEffectContainer
@State private var isExpanded: Bool = false
@Namespace private var namespace

GlassEffectContainer(spacing: 40.0) {
    HStack(spacing: 40.0) {
        Image(systemName: "scribble.variable")
            .frame(width: 80.0, height: 80.0)
            .font(.system(size: 36))
            .glassEffect()
            .glassEffectID("pencil", in: namespace)

        if isExpanded {
            Image(systemName: "eraser.fill")
                .frame(width: 80.0, height: 80.0)
                .font(.system(size: 36))
                .glassEffect()
                .glassEffectID("eraser", in: namespace)
        }
    }
}
```
