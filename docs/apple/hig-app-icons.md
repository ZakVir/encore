# App icons

URL: https://developer.apple.com/design/human-interface-guidelines/app-icons

## Rules & Key Guidance

- **Use layered icons in Icon Composer for iOS, iPadOS, macOS, and watchOS.** Layered icons (background + foreground layers) take on Liquid Glass attributes—specular highlights, refraction, and translucency—that adapt dynamically across sizes and platforms. Providing a layered Icon Composer file gives precise control over Liquid Glass effects and appearance variants (whereas flat bitmaps rely on automatic system segmentation).
- **Prefer vector graphics (SVG/PDF) and clearly defined edges.** Convert text to outlines; use lossless PNG for mesh gradients/raster art; avoid soft/feathered edges on foreground shapes so system highlights and shadows render cleanly; vary layer opacity for depth.
- **Supply unmasked, full-bleed square layers (1024×1024 px for iOS, iPadOS, macOS).** Never pre-mask rounded corners—the system applies concentric corner masking dynamically, and pre-masked edges degrade specular highlights. Keep primary content centered using Apple Design Resources grids.
- **Embrace simplicity and consistency across platforms.** Build around a single recognizable concept with minimal, filled, overlapping shapes on a simple solid or gradient background; avoid photos, UI screenshots, thin lines, sharp corners, nonessential text, or replicas of Apple hardware.
- **Let the system apply visual effects.** Avoid baking in static specular highlights, drop shadows, bevels, blurs, or glows that conflict with dynamic system/Liquid Glass effects; use layer groupings in Icon Composer to apply Liquid Glass effects across multiple layers together.
- **Support all six appearance variants on iOS, iPadOS, and macOS:** Default, dark, clear light, clear dark, tinted light, and tinted dark. Keep core visual features consistent across variants; base dark icons on your light icon with more subdued tones, and ensure alternate app icons also supply all variants.
- **Supported color spaces:** sRGB, Gray Gamma 2.2, and Display P3 (wide-gamut on iOS, iPadOS, macOS, tvOS, watchOS).

## SwiftUI APIs

- Design guidance page; no SwiftUI signatures on page.
