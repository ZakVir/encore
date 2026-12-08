# Materials

URL: https://developer.apple.com/design/human-interface-guidelines/materials

## Rules & Key Guidance
- Apple platforms provide two material types: **Liquid Glass** (a dynamic functional layer for controls and navigation floating above content) and **standard materials** (for visual differentiation within the content layer).
- **Don't use Liquid Glass in the content layer**: Reserve Liquid Glass for interactive controls and navigation (like tab bars and sidebars). Use standard materials for content-layer elements like app backgrounds. Exception: transient interactive elements in content (such as sliders and toggles) take on Liquid Glass while activated.
- **Use Liquid Glass effects sparingly**: System components adopt Liquid Glass automatically; apply it to custom controls sparingly and only for the most important functional elements so you don't distract from content.
- **Regular vs. Clear Liquid Glass**: Use `regular` (default for most system components) when background content may hurt legibility or when components contain significant text (alerts, sidebars, popovers); it blurs and adjusts background luminosity, enhanced by scroll edge effects.
- **Only use `clear` Liquid Glass over visually rich backgrounds**: Use `clear` for components floating above media (photos, videos). If underlying content is bright, add a dark dimming layer of 35% opacity; skip dimming if content is dark or uses AVKit media controls.
- **System & accessibility adaptation**: Liquid Glass variants adapt to user preferences and accessibility settings (Reduce Transparency, Increase Contrast).
- **Standard materials & semantic choice**: Choose standard materials (`ultraThin`, `thin`, `regular`, `thick`) based on semantic meaning and recommended usage rather than apparent color, because system settings change their appearance.
- **Use vibrant colors on top of materials**: Always use system-defined vibrant colors (labels, fills, separators) on top of materials to guarantee legibility. Avoid `quaternaryLabel` on `thin` and `ultraThin` materials due to low contrast.
- **Contrast vs. context**: Thicker (more opaque) materials give better contrast for fine text; thinner (more translucent) materials help preserve background context.
- **macOS vibrancy and blending**: Test vibrancy across contexts in custom views/controls, and choose the appropriate `NSVisualEffectView.BlendingMode` (behind window vs. within window).

## SwiftUI APIs
- `View.glassEffect(_:in:)`
- `Glass.regular`
- `Glass.clear`
- `Material` (`Material.ultraThin`, `Material.thin`, `Material.regular`, `Material.thick`)
