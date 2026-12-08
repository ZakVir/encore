# Meet Liquid Glass (WWDC25 Session 219)

URL: https://developer.apple.com/videos/play/wwdc2025/219/

## Rules & Key Guidance

- **Reserve Liquid Glass for the floating navigation layer**: "You may be tempted to use Liquid Glass everywhere but it is best reserved for the navigation layer that floats above the content of your app." Keep content (like table views) in the content layer so it doesn't compete with controls and muddy the hierarchy.
- **Never stack glass on glass**: "Always avoid glass on glass. Stacking Liquid Glass elements on top of each other can quickly make the interface feel cluttered and confusing." For elements on top of Liquid Glass, use fills, transparency, and vibrancy instead.
- **Never mix Regular and Clear variants**: There are two variants—**Regular** and **Clear**—and "they should never be mixed, as they each have their own characteristics and specific use cases."
- **Default to the Regular variant**: Regular is the most versatile variant; it provides all visual and adaptive effects (light/dark switching, shadows, legibility) and works at any size over any content.
- **Use Clear only when all 3 conditions are met**: Clear has no adaptive behaviors and is permanently more transparent. Use it only when: (1) the element is over media-rich content, (2) the content layer won't be negatively affected by introducing a dimming layer (or localized dimming for small footprints), and (3) the content sitting above it is bold and bright.
- **Materialize via lensing, not fading**: "Instead of fading, Liquid Glass objects materialize in and out by gradually modulating the light bending and lensing, ensuring a graceful transition that preserves the optical integrity of the material."
- **Size determines adaptive behavior**: Small elements (nav bars, tab bars) continuously adapt and flip between light and dark based on background content, mirroring glyphs/symbols on top. Larger elements (menus, sidebars) adapt contextually and simulate thicker material with deeper shadows and softer scattering, but do **not** flip light-to-dark to avoid distraction.
- **Use scroll edge effects for legibility over scrolling content**: Scroll edge effects gently dissolve content into the background (or subtly dim when dark content triggers dark glass). Use the **hard style** uniformly across toolbars and pinned accessory views (e.g., column headers) when extra visual separation is needed.
- **Use built-in tinting selectively for primary actions**: Tinting maps a range of tones to underlying brightness like colored glass, preserving transparency and legibility (unlike opaque solid fills). "Avoid tinting all your elements. When every element is tinted, nothing stands out." Put decorative color in the content layer instead.
- **Avoid intersections in steady states**: "In steady states, such as when an app first launches, avoid intersections between content and Liquid Glass. Instead, reposition or scale the content to maintain separation."
- **System accessibility modifiers apply automatically**: Using Liquid Glass automatically supports **Reduced Transparency** (frostier, obscures more behind it), **Increased Contrast** (predominantly black/white with contrasting border), and **Reduced Motion** (decreases effect intensity and disables elastic properties).
- **Window focus adaptation is automatic**: When a window loses focus on Mac or iPad, Liquid Glass shifts appearance and visually recedes to guide attention.

## APIs & Code Examples

This is a design-focused session and contains no framework code snippets. Key named material variants, effects, and system modifiers referenced in the transcript:

- **Variants**: `Regular` (default, fully adaptive), `Clear` (permanently transparent; requires dimming layer).
- **Scroll Edge Effects**: Default soft dissolve/dimming style; `hard style` for toolbars with pinned accessory views.
- **Accessibility Modifiers (automatic)**: Reduced Transparency, Increased Contrast, Reduced Motion.
