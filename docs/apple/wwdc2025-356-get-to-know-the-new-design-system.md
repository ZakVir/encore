# Get to know the new design system (WWDC25 Session 356)

URL: https://developer.apple.com/videos/play/wwdc2025/356/

## Rules & Key Guidance

- **Build concentric layouts with three shape types**: Align radii and margins around a shared center using **fixed** shapes (constant corner radius), **capsules** (radius = half container height), and **concentric** shapes (radius = parent radius minus padding).
- **Avoid pinched or flared corners**: Nested containers (like artwork in a card) should use concentric shapes so the system calculates inner radii automatically. For components that work both nested and standalone, use a concentric shape with a fallback radius.
- **Match edge shapes to the device**: Near screen edges on iPhone, use a capsule with extra margin. On iPad and Mac, use a concentric shape aligned with the window edge.
- **Follow macOS control size and shape conventions**: Mini, Small, and Medium controls on macOS retain rounded rectangles for compact, high-density layouts (like inspectors). Large and the new X-Large controls use capsule shapes for standout actions in spacious areas.
- **Apply Liquid Glass to the control, not its inner views**: "When making custom controls, use the same approach, and make sure to apply the material directly to the control, not its inner views."
- **Anchor presentations to their source**: Action sheets now spring directly from the originating action rather than always from the bottom of the screen. Clearly defined roles anchor the interaction to the tapped element.
- **Signal modality with dimming**: Pair Liquid Glass with a dimming layer when a sheet interrupts the main flow. For parallel tasks, let Liquid Glass provide separation without dimming; as a sheet is dragged upward, Liquid Glass recedes and becomes more opaque.
- **Remove custom bar backgrounds and borders**: Clean up legacy backgrounds or borders added to bar buttons—hierarchy should now be expressed through layout and grouping.
- **Group bar items by function and frequency; never mix symbols and text in one group**: Related buttons share a background; move secondary actions to a "more" menu when crowded. "Just be sure to not group symbols with text, like 'Select' and the share icon, since it could be perceived as a single button." Keep text buttons in their own containers, and keep primary actions (like Done) separate and tinted.
- **Keep tab bar accessories persistent, not screen-specific**: Use tab bar accessory views for persistent app-wide features (e.g., media playback controls), never for screen-specific actions like a checkout button. iOS also includes a dedicated Search tab at the bottom.
- **Use scroll edge effects purposefully, never decoratively**: Scroll edge effects clarify where floating UI meets scrolling content—don't use them without floating UI, and never mix or stack **soft** (default, iOS/iPadOS) and **hard** (mostly macOS, for interactive text, borderless controls, or pinned table headers) styles. Apply one per view (or per Split View pane at consistent heights).
- **Use background extension effects behind inset Liquid Glass sidebars**: Extend hero images or tinted backgrounds edge-to-edge behind floating sidebars while keeping text and controls layered above to avoid distortion. Scroll views extend beneath sidebars by default.
- **Use symbols consistently across devices and menus**: Keep grouped content together across platforms and reuse the same symbols. When there is no clear icon shorthand (e.g., Select or Edit), prefer a text label. In menus, use a symbol once to introduce a group of closely related actions rather than repeating or tweaking icons.

## APIs & Code Examples

This is a design-focused session and contains no framework code snippets. Key design system concepts referenced in the transcript:

- **Shape types**: Fixed, Capsule, Concentric (with optional fallback radius).
- **macOS control sizes**: Mini, Small, Medium (rounded rectangle); Large, X-Large (capsule).
- **Visual effects**: Scroll edge effects (`soft` and `hard` styles); Background extension effects (per-view behind inset sidebars).
- **Typography & Color**: Refreshed system colors across Light, Dark, and Increased Contrast; bolder, left-aligned typography in alerts and onboarding.
