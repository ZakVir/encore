# AGENTS.md — how to use this design file

You are looking at the complete design file for **Encore**, an AI party DJ: the AI mixing workflow, a native macOS app and a native iPhone app (SwiftUI + Liquid Glass), plus a custom `.encore` mix format.

## Read in this order
1. `notes/01-project-overview.md`: what Encore is, the workflow and the key decisions.
2. `prompts/1-encore-app-builder-prompt.md`: the authoritative build spec (Part A `.encore` format, Part B Mac app, Part C iPhone app, milestones M0–M9, handoff).
3. `prompts/2-encore-dj-mixing-prompt.md`: the AI DJ mixing workflow (it produces `.encore` files).
4. `notes/02-design-language.md` and `notes/03-mix-animation-spec.md`: the design rules and the signature animation.
5. `notes/04-dj-knowledge.md` and `notes/05-sources.md`: research and sources.

## App icon
`icon/AppIcon.icon` is the finished Liquid Glass app icon (a real Icon Composer file: `icon.json` + SVG layers, 3 glass groups). `icon/render-with-ictool.sh` renders Apple's exact look on a Mac; `icon/README.md` explains everything. Prompt 1 › B6 has the rules.

## The boards (JSON Canvas 1.0, https://jsoncanvas.org/spec/1.0/)
- Each `.canvas` file is JSON with `nodes` (types `text`, `file`, `link`, `group`) and `edges`.
- `text` nodes hold Markdown notes. `file` nodes point to files in this folder (relative paths). `group` nodes frame one screen and its notes. `edges` show sequences (e.g. the animation frames).
- `Encore.canvas` is the index. It links to `1-AI-DJ.canvas`, `2-Mac-App.canvas`, `3-iPhone-App.canvas` and `4-Prompts-and-Notes.canvas`.

## Every screen has three forms
- `screens/<platform>/<Screen>.png`: a pixel render (Mac 1440×960 or 1440×900; iPhone 402×874 @2x).
- `screens/<platform>/<Screen>.html`: standalone HTML/CSS that opens in any browser (it uses `tools/minirt.js`, inlined, to expand the templates). Read it for exact spacing, colours, type sizes and layering.
- `screens/<platform>/source/<Screen>.dc.html`: the original design-canvas source.
- Next to each screen on the boards there's a note explaining its purpose and components.

## Important when building
- The mockups imitate Liquid Glass with CSS (blur + an SVG displacement filter). **The real apps must use Apple's native materials and components** (`glassEffect`, `GlassEffectContainer`, `glassEffectID`, `.buttonStyle(.glass/.glassProminent)`, `TabView` + `tabViewBottomAccessory`, `NavigationSplitView`, `.inspector`, etc.), following Apple's "Adopting Liquid Glass".
- The iPhone app should feel like Apple made it: copy the structure of Apple's Music app (iOS 26) and use system text styles and semantic colours.
- The album art in the mockups is placeholder art. Song names and lyrics are invented.
- If anything conflicts, `prompts/1-encore-app-builder-prompt.md` wins.
