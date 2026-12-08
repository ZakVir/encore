# Landmarks: Refining the system provided Liquid Glass effect in toolbars

Source: https://developer.apple.com/documentation/swiftui/landmarks-refining-the-system-provided-glass-effect-in-toolbars

## Rules & Key Guidance

- The system automatically applies Liquid Glass to standard SwiftUI toolbar items.
- Organize toolbar items into logical, related groupings (e.g., sharing, favorite + collections, inspector toggle) rather than putting all controls into one shared group.
- Use `ToolbarSpacer(.fixed)` between `ToolbarItem` and `ToolbarItemGroup` declarations to divide toolbar items into distinct Liquid Glass sections.
- Use `ToolbarItemGroup` to group closely related actions that should share a Liquid Glass background.
- Use `ToolbarSpacer(.flexible)` when flexible spacing is needed before a group of trailing toolbar items.

## SwiftUI APIs & Examples

- `View.toolbar(content:)`
- `ToolbarSpacer`, `SpacerSizing.fixed`, `SpacerSizing.flexible`
- `ToolbarItem`, `ToolbarItemGroup`
- `ShareLink`, `Button`

```swift
.toolbar {
    ToolbarSpacer(.flexible)

    ToolbarItem {
        ShareLink(item: landmark, preview: landmark.sharePreview)
    }

    ToolbarSpacer(.fixed)

    ToolbarItemGroup {
        LandmarkFavoriteButton(landmark: landmark)
        LandmarkCollectionsMenu(landmark: landmark)
    }

    ToolbarSpacer(.fixed)

    ToolbarItem {
        Button("Info", systemImage: "info") {
            modelData.selectedLandmark = landmark
            modelData.isLandmarkInspectorPresented.toggle()
        }
    }
}
```
