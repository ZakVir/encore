# Glass

Source: https://developer.apple.com/documentation/swiftui/glass

## Rules & Key Guidance

- `Glass` is a value type (`struct`, conforming to `Equatable`, `Sendable`, `SendableMetatype`) that defines the configuration of the Liquid Glass material (available starting in OS 26.0).
- Pass a `Glass` variant to the `glassEffect(_:in:)` view modifier to configure a view's Liquid Glass appearance.
- Three built-in variants are provided: `.regular` (the standard Liquid Glass material), `.clear` (the clear variant), and `.identity` (leaves content unaffected as if no glass effect was applied).
- Configure interactivity with `.interactive(_:)` and prominence/color with `.tint(_:)`; both return a modified copy of `Glass`.
- Combine views using `Glass` inside a `GlassEffectContainer` to support morphing between views based on their geometry.

## SwiftUI APIs & Examples

- `struct Glass: Equatable, Sendable, SendableMetatype`
- `static var regular: Glass`
- `static var clear: Glass`
- `static var identity: Glass`
- `func interactive(_ isEnabled: Bool) -> Glass` (documented as `func interactive(Bool) -> Glass`)
- `func tint(_ color: Color?) -> Glass` (documented as `func tint(Color?) -> Glass`)
- Related: `View.glassEffect(_:in:)`, `GlassEffectContainer`

```swift
Text("Hello, World!")
    .font(.title)
    .padding()
    .glassEffect()
```
