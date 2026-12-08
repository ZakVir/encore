# Landmarks: Applying a background extension effect

Source: https://developer.apple.com/documentation/swiftui/landmarks-applying-a-background-extension-effect

## Rules & Key Guidance

- Apply `.backgroundExtensionEffect()` to hero/featured images to blur and extend them beneath an open sidebar or inspector panel.
- Align the view to both the leading edge (next to the sidebar) and trailing edge of the containing view; omit horizontal padding on the containing `ScrollView`, `LazyVStack`, or `VStack` so the image sits flush against the edges.
- When the sidebar is open, the system takes a sidebar-width section from the leading edge of the image, flips it horizontally toward the leading edge, blurs it, and places it under the sidebar.
- When the inspector is open, the system performs the same horizontal flip and blur on a trailing-edge section and places it under the inspector.
- Apply `.backgroundExtensionEffect()` directly to the `Image` **before** adding `.overlay(...)` content (such as titles and buttons) so overlay UI does not get mirrored under the sidebar (especially on macOS).

## SwiftUI APIs & Examples

- `View.backgroundExtensionEffect()`
- `Image`, `ScrollView`, `LazyVStack`, `VStack`, `View.overlay(alignment:content:)`

```swift
Image(decorative: landmark.backgroundImageName)
    //...
    .backgroundExtensionEffect()
    .overlay(alignment: .bottom) {
        VStack {
            Text("Featured Landmark")
            Text(landmark.name)
            Button("Learn More") {
                modelData.path.append(landmark)
            }
        }
        .padding([.bottom], Constants.learnMoreBottomPadding)
    }
```
