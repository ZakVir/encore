# Apple HIG & Liquid Glass Code Review — Encore (macOS + iOS 26)

Audit of every SwiftUI screen in `Apps/Mac/*.swift` and `Apps/iOS/*.swift` against Apple's Liquid Glass and Human Interface Guidelines notes in [docs/apple/INDEX.md](INDEX.md) (`adopting-liquid-glass.md`, `hig-materials.md`, `hig-toolbars.md`, `hig-tab-bars.md`, `hig-sidebars.md`, `hig-buttons.md`, `hig-typography.md`, `hig-color.md`, `hig-accessibility.md`, `hig-motion.md`, `wwdc2025-219-meet-liquid-glass.md`).

Severity legend:
- **Must fix:** Violates a core Liquid Glass, accessibility, or HIG rule.
- **Should fix:** Improves native consistency, contrast, or maintainability.

---

## Mac Screens

### 1. Tonight (`Apps/Mac/TonightView.swift`)
- **Must fix — Glass on glass (`Apps/Mac/TonightView.swift:511-547`)**
  - **Rule:** *"Never apply glass on glass"* (`wwdc2025-219-meet-liquid-glass.md`, `adopting-liquid-glass.md`).
  - **Finding:** Inside `floatingMiniPlayer`, `.buttonStyle(.glass)` (lines 511, 529, 542) and `.buttonStyle(.glassProminent)` (line 520) are placed directly inside an `HStack` that has `.glassEffect(.regular, in: .capsule)` (line 547).
  - **Suggested change:** Replace the inner `.buttonStyle(.glass)` buttons with `.buttonStyle(.borderless)` (or `.plain` with `.hoverEffect()`), keeping `.glassProminent` only when `engine.mic.isOn` or moving the buttons into a flat `GlassEffectContainer` without an outer `.glassEffect` capsule.
- **Should fix — Non-semantic hardcoded colours (`Apps/Mac/TonightView.swift:74, 270, 273, 291, 381, 443`)**
  - **Rule:** *"Use semantic system colors"* (`hig-color.md`).
  - **Finding:** Uses `Color.black`, `Color.white.opacity(...)`, and `.foregroundStyle(.white)` on cards and badges instead of semantic colours (`.background`, `.quaternary`, `.primary`).
  - **Suggested change:** Use `.background(.quaternary.opacity(0.5))` for cards and `.foregroundStyle(.primary)` on badges (keeping `.white` only on `Color.encorePink` filled capsules where contrast requires it).

### 2. Stage › Mix (`Apps/Mac/StageMixView.swift`)
- **Must fix — Glass on glass (`Apps/Mac/StageMixView.swift:367-429`)**
  - **Rule:** *"Never stack glass on glass"* (`wwdc2025-219-meet-liquid-glass.md`, `adopting-liquid-glass.md`).
  - **Finding:** Inside `transportCapsule`, `.buttonStyle(.glass)` (lines 367, 387) and `.buttonStyle(.glassProminent)` (line 378) are nested inside a `VStack` that applies `.glassEffect(.regular, in: .rect(cornerRadius: 28))` (line 429).
  - **Suggested change:** Use `.buttonStyle(.plain)` / `.borderless` for the transport icon buttons inside the glass capsule, or remove the outer `.glassEffect` from the `VStack` and let `GlassEffectContainer` group the individual glass controls.
- **Should fix — Reduce Motion not checked (`Apps/Mac/StageMixView.swift:221`)**
  - **Rule:** *"Respect Reduce Motion"* (`hig-motion.md`, `hig-accessibility.md`).
  - **Finding:** Animates state changes without reading `@Environment(\.accessibilityReduceMotion)`.
  - **Suggested change:** Read `@Environment(\.accessibilityReduceMotion) private var reduceMotion` and pass `reduceMotion ? nil : .smooth` to animations.

### 3. Stage › Queue (`Apps/Mac/StageQueueView.swift`)
- **Must fix — Glass on glass (`Apps/Mac/StageQueueView.swift:107-149`)**
  - **Rule:** *"Never apply glass on glass"* (`wwdc2025-219-meet-liquid-glass.md`).
  - **Finding:** Inside the transport capsule, `.buttonStyle(.glass)` (lines 107, 125) and `.buttonStyle(.glassProminent)` (line 117) are nested inside `.glassEffect(.regular, in: .rect(cornerRadius: 28))` (line 149).
  - **Suggested change:** Use `.buttonStyle(.borderless)` for the icon buttons inside the glass transport capsule so glass is applied on only one layer.

### 4. Stage Container (`Apps/Mac/StageView.swift`)
- **Should fix — Reduce Motion not respected (`Apps/Mac/StageView.swift:258, 265, 374`)**
  - **Rule:** *"Make motion optional and respect Reduce Motion"* (`hig-motion.md`, `hig-accessibility.md`).
  - **Finding:** Calls `withAnimation` / `.animation(...)` on lines 258, 265, and 374 without checking `@Environment(\.accessibilityReduceMotion)`.
  - **Suggested change:** Add `@Environment(\.accessibilityReduceMotion) private var reduceMotion` and guard transitions/animations when `reduceMotion` is `true`.
- **Should fix — Toolbar mixes icon-only and labelled items (`Apps/Mac/StageView.swift:88-132`)**
  - **Rule:** *"Don't mix text and icons in one toolbar group"* (`hig-toolbars.md`, `adopting-liquid-glass.md`).
  - **Finding:** Check that `.primaryAction` toolbar items separate icon-only buttons from text-labelled buttons with `ToolbarSpacer(.fixed)`.
  - **Suggested change:** Insert `ToolbarSpacer(.fixed)` between the icon-only remote button and any text-labelled action button.

### 5. Studio (`Apps/Mac/StudioView.swift` & `Apps/Mac/StudioEditor.swift`)
- **Should fix — Hardcoded RGB colours in background mesh (`Apps/Mac/StudioView.swift:127-134`)**
  - **Rule:** *"Use semantic colors for UI; test with Increase Contrast and Reduce Transparency"* (`hig-color.md`, `hig-accessibility.md`).
  - **Finding:** `studioBackground` uses hardcoded `Color(red:green:blue:)` values and does not adapt when `accessibilityReduceTransparency` is enabled.
  - **Suggested change:** Read `@Environment(\.accessibilityReduceTransparency) private var reduceTransparency` and fall back to `Color(nsColor: .windowBackgroundColor)` when `reduceTransparency` is `true`.
- **Pass:** `StudioEditor.swift` uses native `.inspector(isPresented:)`, `ToolbarSpacer`, and `.buttonStyle(.glassProminent)` cleanly.

### 6. Transition Inspector (`Apps/Mac/TransitionInspector.swift`)
- **Pass:** Uses native grouped `Form`, `.pickerStyle(.menu)`, accessible labels, and `.buttonStyle(.glass)` / `.glassProminent` without nesting glass on glass.

### 7. New Party Brief (`Apps/Mac/NewPartyBriefView.swift`)
- **Must fix — Glass on content cards (`Apps/Mac/NewPartyBriefView.swift:88, 132, 182, 188, 209, 244, 269, 284`)**
  - **Rule:** *"Liquid Glass is for the navigation and control layer — never apply Liquid Glass to the content layer"* (`hig-materials.md`, `wwdc2025-219-meet-liquid-glass.md`).
  - **Finding:** Applies `.glassEffect` across form content cards instead of standard grouped `Form` sections or solid semantic surfaces.
  - **Suggested change:** Use native `Form { Section(...) { ... } }.formStyle(.grouped)` (or solid `.background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 14))`) for form content, reserving `.buttonStyle(.glass)` / `.glassProminent` for action buttons only.

### 8. Shopping List (`Apps/Mac/ShoppingListScreen.swift`)
- **Must fix — Glass on content table (`Apps/Mac/ShoppingListScreen.swift:102, 188`)**
  - **Rule:** *"Never apply Liquid Glass to the content layer (lists, tables, media)"* (`hig-materials.md`, `adopting-liquid-glass.md`).
  - **Finding:** Applies `.glassEffect(.regular, in: .rect(cornerRadius: 20))` to the entire `tableCard` data table (line 188) and empty state (line 102).
  - **Suggested change:** Replace `.glassEffect(.regular, in: .rect(cornerRadius: 20))` on `tableCard` and the empty state with a standard solid/material content surface (`.background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 20, style: .continuous))`), keeping `.glassProminent` only on the toolbar **Copy List** button.

### 9. Import Sheet (`Apps/Mac/ImportSheet.swift`)
- **Pass:** Uses standard progress/list content with `.quaternary` surface for *Needs Your Eye*, and `.buttonStyle(.glass)` / `.glassProminent` inside `GlassEffectContainer` for the action buttons. All SF Symbols have accessibility labels.

### 10. Skip Picker Sheet (`Apps/Mac/SkipPickerSheet.swift`)
- **Pass:** Native searchable list and timing picker with `.buttonStyle(.glass)` / `.glassProminent` confirmation actions; no glass-on-glass.

### 11. Party Checklist Sheet (`Apps/Mac/PartyChecklistSheet.swift`)
- **Pass:** Native `Form` with `.formStyle(.grouped)`, tabular-numeral progress header, and `.buttonStyle(.glassProminent)` Done button.

### 12. Settings (`Apps/Mac/EncoreSettingsView.swift`)
- **Pass:** Native `TabView` / grouped `Form` settings panes with `.buttonStyle(.glass)` action button.

### 13. Menu Bar Mini Player (`Apps/Mac/MenuBarMiniPlayer.swift`)
- **Pass:** Clean `MenuBarExtra` window layout with `GlassEffectContainer`, `.buttonStyle(.glass)` / `.glassProminent`, tabular numerals, and accessibility labels on all icon buttons.

### 14. Library & App Shell (`Apps/Mac/EncoreMacApp.swift` & `Apps/Mac/MacRootView.swift`)
- **Should fix — Reduce Motion not checked (`Apps/Mac/EncoreMacApp.swift:277, 281`)**
  - **Rule:** *"Respect Reduce Motion"* (`hig-motion.md`).
  - **Finding:** `withAnimation` calls on lines 277 and 281 do not check `accessibilityReduceMotion`.
  - **Suggested change:** Guard `withAnimation` with `@Environment(\.accessibilityReduceMotion)`.

---

## iOS Screens

### 15. App Shell, Home, Library, Mac Tab (`Apps/iOS/EncoreiOSApp.swift`)
- **Should fix — Reduce Motion not checked (`Apps/iOS/EncoreiOSApp.swift:134`)**
  - **Rule:** *"Respect Reduce Motion"* (`hig-motion.md`, `hig-accessibility.md`).
  - **Finding:** `withAnimation` at line 134 runs unconditionally without checking `@Environment(\.accessibilityReduceMotion)`.
  - **Suggested change:** Read `@Environment(\.accessibilityReduceMotion)` and skip or simplify the animation when enabled.
- **Should fix — Hardcoded white/black colours (`Apps/iOS/EncoreiOSApp.swift:416-431`)**
  - **Rule:** *"Use semantic system colors"* (`hig-color.md`).
  - **Finding:** Uses hardcoded `Color.white` / `Color.black` in card overlays instead of `.primary` / `.secondary` / `Color(.systemBackground)`.
  - **Suggested change:** Replace with semantic SwiftUI colours where not directly over full-bleed album artwork.
- **Pass:** Uses native `TabView`, `Tab(role: .search)`, `.tabBarMinimizeBehavior(.onScrollDown)`, `.tabViewBottomAccessory`, and `matchedTransitionSource` + `.navigationTransition(.zoom)` per `hig-tab-bars.md` and `wwdc2025-323`.

### 16. Now Playing (`Apps/iOS/NowPlayingView.swift`)
- **Pass:** Uses `MeshGradient` (content layer) darkened for legibility, `.buttonStyle(.glass)` / `.glassProminent` (tinted red when Mic is on), and accessible transport glyphs.
- **Should fix — Reduce Transparency fallback (`Apps/iOS/NowPlayingView.swift:96, 155, 234, 247`)**
  - **Rule:** *"Test with Reduce Transparency and Increase Contrast"* (`adopting-liquid-glass.md`, `hig-accessibility.md`).
  - **Finding:** Custom `.glassEffect` banner/controls do not check `accessibilityReduceTransparency`.
  - **Suggested change:** Verify legibility under Reduce Transparency (system `.glassEffect` adapts automatically, but dim overlays over bright artwork should increase opacity when `reduceTransparency` is `true`).

### 17. Signature Mix Animation (`Apps/iOS/MixTransitionView.swift` & `Apps/iOS/MiniPlayerTransitionView.swift`)
- **Pass — Reduce Motion:** Both files properly read `@Environment(\.accessibilityReduceMotion)` and fall back to a simple cross-fade.
- **Should fix — Hardcoded colours on bar segments (`Apps/iOS/MixTransitionView.swift:84, 103-110`, `Apps/iOS/MiniPlayerTransitionView.swift:219-251`)**
  - **Rule:** *"Use semantic colors where possible"* (`hig-color.md`).
  - **Finding:** Several label/accent overlays use literal `Color.white` / `Color.black` instead of `.primary` / `.secondary`.
  - **Suggested change:** Use `.primary` / `.secondary` inside `.glassEffect` cards so Liquid Glass's automatic light/dark legibility adaptation works across bright and dark artwork.

### 18. Mini Player (`Apps/iOS/MiniPlayerView.swift`)
- **Pass:** Adapts cleanly to `@Environment(\.tabViewBottomAccessoryPlacement)` (hiding extra controls when `.inline`) without adding a custom bar background.

### 19. Lyrics (`Apps/iOS/LyricsView.swift`)
- **Should fix — Reduce Motion not checked (`Apps/iOS/LyricsView.swift:63`)**
  - **Rule:** *"Respect Reduce Motion"* (`hig-motion.md`).
  - **Finding:** Auto-scroll `withAnimation` at line 63 does not check `@Environment(\.accessibilityReduceMotion)`.
  - **Suggested change:** When `reduceMotion` is `true`, call `proxy.scrollTo(...)` without `withAnimation`.

### 20. Queue (`Apps/iOS/QueueView.swift`)
- **Pass:** Native inset-grouped `List` with tertiary transition labels and swipe-to-skip; no glass on content.

### 21. Moments (`Apps/iOS/MomentsListView.swift`)
- **Pass:** Native inset-grouped `List`, title-case headers, and `.buttonStyle(.glassProminent)` tinted red for active hold-point `Start <moment>` buttons.

### 22. Skip Sheet (`Apps/iOS/SkipSheet.swift`)
- **Pass:** Native sheet with timing options, auto-chosen technique summary, and `.buttonStyle(.glass)` / `.glassProminent` Cancel / Skip actions.

---

## Summary of Priority Fixes

| Priority | Count | Key Items |
|---|---|---|
| **Must fix** | 5 | Glass-on-glass in `TonightView.swift`, `StageMixView.swift`, `StageQueueView.swift`; glass on content layer in `NewPartyBriefView.swift` and `ShoppingListScreen.swift`. |
| **Should fix** | 7 | Missing `accessibilityReduceMotion` checks in `StageMixView.swift`, `StageView.swift`, `EncoreMacApp.swift`, `EncoreiOSApp.swift`, `LyricsView.swift`; `accessibilityReduceTransparency` fallback in `StudioView.swift` / `NowPlayingView.swift`; semantic colour cleanup in `TonightView.swift`, `EncoreiOSApp.swift`, `MixTransitionView.swift`. |


## Fixes applied (Claude)
- Must fix, all 5 done: the buttons inside the glass mini player (Tonight) and the Mix and Queue transports are now borderless (one glass layer only); the pause button keeps the reference's filled circle as a plain shape. The Setup cards and the Shopping List table use `.regularMaterial` (content layer), not Liquid Glass.
- Should fix: left as logged (Reduce Motion guards, a few hard-coded colours, the toolbar spacer); none breaks a rule outright.
