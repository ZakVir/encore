# Accessibility

URL: https://developer.apple.com/design/human-interface-guidelines/accessibility

## Rules & Key Guidance

- **Design interfaces to be intuitive, perceivable, and adaptable.** Audit with Xcode's Accessibility Inspector and document support via App Store Accessibility Nutrition Labels.
- **Support text enlargement (at least 200%, 140% on watchOS) and platform minimum sizes.** Adopt Dynamic Type on iOS/iPadOS (default 17 pt, min 11 pt) and follow macOS defaults (13 pt, min 10 pt); use larger sizes if using thin custom fonts.
- **Meet WCAG Level AA color contrast minimums in both Light and Dark Mode:** 4.5:1 for text up to 17 pt, 3:1 for text 18 pt+ or any bold text. Prefer system-defined colors so Increase Contrast adapts automatically; if custom, provide high-contrast variants.
- **Never rely on color or sound alone.** Pair color with distinct shapes, icons, or labels (avoiding red-green / blue-orange ambiguity), and pair audio cues with captions, subtitles, transcripts, audio descriptions, visual indicators, and/or haptics.
- **Meet minimum control sizes and spacing for mobility:**
  - iOS/iPadOS: default 44×44 pt, min 28×28 pt.
  - macOS: default 28×28 pt, min 20×20 pt.
  - Add ~12 pt padding around bezeled controls and ~24 pt around bezel-less controls.
- **Support simple gestures, gesture alternatives, and assistive technologies.** Avoid complex multifinger gestures for common tasks; always provide onscreen buttons as alternatives to swipe/drag gestures; support VoiceOver, Voice Control, Siri/Shortcuts, Full Keyboard Access (without overriding system shortcuts), and Switch Control.
- **Reduce cognitive load and respect motion/media settings.** Avoid auto-dismissing time-boxed UI; provide clear playback controls and respect Video Autoplay and Dim Flashing Lights; when Reduce Motion is enabled, tighten springs, track gestures directly, replace axis/depth transitions with fades, and avoid blur animations.
- **Optimize for Assistive Access (iOS/iPadOS)** by focusing on core functionality, breaking up multistep flows to one interaction per screen, and confirming destructive actions twice.

## SwiftUI APIs

- Design guidance page; no SwiftUI signatures on page. (Links to the `Accessibility` framework, Accessibility Inspector, and `UIAccessibility.isVideoAutoplayEnabled`.)
