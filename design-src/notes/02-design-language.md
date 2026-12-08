# Design language — Liquid Glass, the Apple way

> **The source of truth is Apple's own docs.** The full reading list (Liquid Glass overview, Adopting Liquid Glass, Applying Liquid Glass to custom views, the Landmarks sample code, the HIG pages and the WWDC25 sessions) is in `prompts/1-encore-app-builder-prompt.md` → **Part 0**. Claude Code must read those pages (append `.md` for clean text) before writing UI.

## Rules taken from Apple's "Adopting Liquid Glass"
- Liquid Glass is a distinct functional layer for **controls and navigation**. Content (album art, lyrics, waveforms, timelines) stays solid.
- Prefer standard system components: they adopt glass automatically. Don't put custom backgrounds on bars, sidebars or split views.
- Avoid overusing glass, never stack glass on glass, and limit custom glass to the most important controls (`GlassEffectContainer`, `glassEffect`, `glassEffectID`).
- Group toolbar items by function (`ToolbarSpacer`), use icons rather than text in groups, and give every icon an accessibility label.
- Use rounded shapes that are concentric with their containers. Windows and sheets are rounder.
- Use `.backgroundExtensionEffect()` to extend art under sidebars and inspectors.
- Section headers use title case, not ALL CAPS.
- Test with Reduce Transparency, Reduce Motion and Increase Contrast.

## iPhone — copy how Apple builds Music (iOS 26)
- A floating glass tab bar that minimises on scroll, with Search as its own trailing tab.
- A mini player as the tab bar's **bottom accessory**. When the tab bar minimises it moves inline and hides some controls.
- Tapping the mini player opens Now Playing with a **zoom transition**. Known iOS 26 bugs exist, so keep a plain-sheet fallback.
- Now Playing: big rounded cover, title/artist + glass ••• button, a thin scrubber, huge transport glyphs (Mic · Play/Pause · Skip), a volume slider, and Lyrics · AirPlay · Queue along the bottom. Mic on = one red "Resume Music" capsule plus a glass "Mic on" banner. The background is an animated mesh gradient from the cover.
- System text styles, semantic colours, one tint (system pink), and plain black backgrounds on tab screens with inset-grouped lists.

## Mac
- NavigationSplitView with a glass sidebar, inspector, toolbar groups, sheets and popovers, a Settings scene, menu bar commands, and a MenuBarExtra mini player.
- Stage (party night), Studio (editing), Library, New Party brief, Import/Validate, Shopping List, Settings, Checklist, Menu bar.

## Mockup note
The design canvas imitates glass with CSS: blur + saturation + an SVG displacement filter (feTurbulence → feDisplacementMap) + edge highlights. The real apps must use Apple's native material, not this imitation.
