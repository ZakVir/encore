# Landmarks: Displaying custom activity badges

Source: https://developer.apple.com/documentation/swiftui/landmarks-displaying-custom-activity-badges

## Rules & Key Guidance

- Encapsulate reusable floating Liquid Glass overlays in a custom `ViewModifier` (e.g., using a `ZStack` positioned in the lower trailing corner) and expose it via a `View` extension.
- Style standard toggle buttons with `.buttonStyle(.glass)` to adopt Liquid Glass automatically; on macOS, Landmarks also applies `.tint(.clear)` under `#if os(macOS)`.
- Apply `.glassEffect(.regular, in: .rect(cornerRadius:))` to custom views like badges when a rounded rectangle fits better than the default `Capsule`.
- To enable the Liquid Glass morphing animation (where the button and badges separate from and recombine into a single liquid shape), wrap both the badges and the toggle button in a single `GlassEffectContainer(spacing:)`.
- Assign a unique `.glassEffectID(_:in:)` (sharing a `@Namespace`) to **every** morphing element—both each badge and the toggle button.
- Wrap the state change that shows or hides the badges (`isExpanded.toggle()`) inside `withAnimation { ... }` so SwiftUI performs the morph transition.

## SwiftUI APIs & Examples

- `ViewModifier`, `View`, `ZStack`
- `Button`, `PrimitiveButtonStyle.glass` (`.buttonStyle(.glass)`)
- `View.glassEffect(_:in:)`, `Glass.regular`, `.rect(cornerRadius:)`
- `GlassEffectContainer(spacing:content:)`
- `View.glassEffectID(_:in:)`
- `withAnimation(_:_:)`

```swift
GlassEffectContainer(spacing: Constants.badgeGlassSpacing) {
    VStack(alignment: .center, spacing: Constants.badgeButtonTopSpacing) {
        if isExpanded {
            VStack(spacing: Constants.badgeSpacing) {
                ForEach(modelData.earnedBadges) {
                    BadgeLabel(badge: $0)
                        .glassEffect(.regular, in: .rect(cornerRadius: Constants.badgeCornerRadius))
                        .glassEffectID($0.id, in: namespace)
                }
            }
        }

        Button {
            withAnimation {
                isExpanded.toggle()
            }
        } label: {
            ToggleBadgesLabel(isExpanded: isExpanded)
                .frame(width: Constants.badgeShowHideButtonWidth,
                       height: Constants.badgeShowHideButtonHeight)
        }
        .buttonStyle(.glass)
        #if os(macOS)
        .tint(.clear)
        #endif
        .glassEffectID("togglebutton", in: namespace)
    }
    .frame(width: Constants.badgeFrameWidth)
}
```
