# Build a UIKit app with the new design (WWDC25 Session 284)

URL: https://developer.apple.com/videos/play/wwdc2025/284/

## Rules & Key Guidance

- **Recompile with Xcode 26 and audit custom backgrounds**: `UITabBarController`, `UISplitViewController`, navigation bars, toolbars, sheets, and controls automatically adopt Liquid Glass. Remove custom `UIBarAppearance`/`backgroundColor` on bars and custom backgrounds on sheets so the transparent glass appearance and edge effects work properly.
- **Minimize iPhone tab bars on scroll and adapt `UITabAccessory`**: Set `tabBarController.tabBarMinimizeBehavior = .onScrollDown` and attach a `UITabAccessory` to `bottomAccessory`. Observe `UITraitTabAccessoryEnvironment` (or use `updateProperties()`) to adapt when `traitCollection.tabAccessoryEnvironment == .inline`.
- **Use `UIBackgroundExtensionView` purposefully behind sidebars**: Assign hero artwork to `extensionView.contentView` so it extends underneath the floating sidebar. Do not extend naturally scrolling sections, and add overlay text/details as **siblings** of `extensionView`, not subviews. Set `automaticallyPlacesContentView = false` to customize edge constraints.
- **Leverage automatic bar button grouping and spacing**: Image buttons share a glass background by default; text buttons, Done/Close, and `.prominent` buttons get separate backgrounds. Use `.fixedSpace(0)` to split groups, or set `flexibleSpace.hidesSharedBackground = false` to keep evenly distributed toolbar items in one shared glass background.
- **Use `UINavigationItem` subtitles and extend scroll views under nav bars**: Set `navigationItem.subtitle` or `largeSubtitleView` for rich titles, and extend scroll views fully under the navigation bar so large titles scroll with content.
- **Apply scroll edge effects to custom floating containers and dense UIs**: Scroll views automatically apply edge effects under system bars. For custom floating containers, attach `UIScrollEdgeElementContainerInteraction`. For dense UIs, set `scrollView.topEdgeEffect.style = .hard`.
- **Support interruptible navigation and content backswipe**: Navigation slide transitions are now always-interactive and interruptible, and users can swipe back anywhere in non-interactive content areas. Custom gestures needing priority must set failure requirements on `interactiveContentPopGestureRecognizer`.
- **Anchor popovers, sheets, and action sheets to their source**: Set `popoverPresentationController?.sourceItem = barButtonItem` on popovers and `UIAlertController` action sheets (on both iPhone and iPad—inline action sheets omit the Cancel button). For sheets, set `preferredTransition = .zoom { _ in barButtonItem }`.
- **Adopt flexible search placements**: Include `navigationItem.searchBarPlacementBarButtonItem` in toolbars, set `searchBarPlacementAllowsExternalIntegration = true` for trailing iPad nav bar search, `preferredSearchBarPlacement = .integratedCentered` for dedicated search views, and `searchTab.automaticallyActivatesSearch = true` on search tabs.
- **Use new glass button configs and slider features**: Use `UIButton.Configuration.glass()` / `.prominentGlass()`, `UISlider.TrackConfiguration` (ticks + `neutralValue`), and `slider.sliderStyle = .thumbless`.
- **Materialize/dematerialize custom `UIGlassEffect` by animating `.effect`, never `.alpha`**: Place content inside `effectView.contentView` for automatic vibrancy, use `cornerConfiguration` (`.fixed(...)`, `.containerRelative()`), set `isInteractive = true` for interactive controls, and animate `effectView.effect = glassEffect` / `nil` instead of alpha.
- **Group nearby custom glass views with `UIGlassContainerEffect`**: Adding multiple `UIGlassEffect` views inside a `UIVisualEffectView(effect: UIGlassContainerEffect())` enforces uniform adaptation and enables liquid merging/splitting controlled by `containerEffect.spacing`.

## APIs & Code Examples

### Tab Bar Minimization & Bottom Accessory
```swift
tabBarController.tabBarMinimizeBehavior = .onScrollDown

let accessory = UITabAccessory(contentView: NowPlayingView())
tabBarController.bottomAccessory = accessory

// Inside accessory view:
override func updateProperties() {
    super.updateProperties()
    let isInline = traitCollection.tabAccessoryEnvironment == .inline
    updatePlayerAppearance(inline: isInline)
}
```

### Background Extension View
```swift
let extensionView = UIBackgroundExtensionView()
extensionView.contentView = posterImageView
view.addSubview(extensionView)
view.addSubview(detailsView) // sibling, not subview
```

### Bars, Grouping, Subtitles & Edge Effects
```swift
navigationItem.rightBarButtonItems = [doneButton, flagButton, .fixedSpace(0), shareButton]

let flagButton = UIBarButtonItem(image: UIImage(systemName: "flag.fill"))
flagButton.tintColor = .systemOrange
flagButton.style = .prominent

let flexibleSpace = UIBarButtonItem.flexibleSpace()
flexibleSpace.hidesSharedBackground = false

navigationItem.title = "Inbox"
navigationItem.subtitle = "49 Unread"
navigationItem.largeSubtitleView = filterButton

let interaction = UIScrollEdgeElementContainerInteraction()
interaction.scrollView = contentScrollView
interaction.edge = .bottom
buttonsContainerView.addInteraction(interaction)

scrollView.topEdgeEffect.style = .hard
```

### Presentations & Search
```swift
viewController.preferredTransition = .zoom { _ in folderBarButtonItem }
alertController.popoverPresentationController?.sourceItem = barButtonItem

toolbarItems = [navigationItem.searchBarPlacementBarButtonItem, .flexibleSpace(), addButton]
navigationItem.searchBarPlacementAllowsExternalIntegration = true
navigationItem.preferredSearchBarPlacement = .integratedCentered
searchTab.automaticallyActivatesSearch = true
```

### Controls
```swift
button.configuration = .glass()
tintedButton.configuration = .prominentGlass()

slider.trackConfiguration = .init(allowsTickValuesOnly: true, neutralValue: 0.2, numberOfTicks: 5)
slider.sliderStyle = .thumbless
```

### Custom `UIGlassEffect` & `UIGlassContainerEffect`
```swift
let effectView = UIVisualEffectView()
let glassEffect = UIGlassEffect()
glassEffect.tintColor = .systemBlue
glassEffect.isInteractive = true

UIView.animate {
    effectView.effect = glassEffect // set to nil to dematerialize
    effectView.cornerConfiguration = .containerRelative() // or .fixed(8)
}
effectView.contentView.addSubview(label)
```
```swift
let containerEffect = UIGlassContainerEffect()
containerEffect.spacing = 20
let containerView = UIVisualEffectView(effect: containerEffect)
containerView.contentView.addSubview(view1)
containerView.contentView.addSubview(view2)
```
