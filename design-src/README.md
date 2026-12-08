# Encore — design file (JSON Canvas)

This folder is the full Encore design file in an **open, free format: [JSON Canvas](https://jsoncanvas.org) (`.canvas`)**. These are plain JSON whiteboards that link to normal files (PNG, HTML, Markdown).

## Open it (humans)
1. Install **Obsidian** (free): https://obsidian.md
2. Choose **Open folder as vault** and pick this folder.
3. Open `Encore.canvas`. It links to the four boards:
   - `1-AI-DJ.canvas`: how the AI DJ mixes (pipeline, prompt, research, inspiration)
   - `2-Mac-App.canvas`: every Mac screen (screenshot + notes + code)
   - `3-iPhone-App.canvas`: every iPhone screen and the mix animation sequences
   - `4-Prompts-and-Notes.canvas`: both prompts, notes and sources

Other apps that read `.canvas` files also work, and every file opens on its own too (the PNGs in any image viewer, `screens/**/*.html` in any browser, `.md` in any text editor).

## Hand it to Claude (or any AI agent)
Give the whole folder (or the zip) to the session and say: "Read AGENTS.md, then build from this design file."

## What's inside
```
Encore.canvas, 1-AI-DJ.canvas, 2-Mac-App.canvas, 3-iPhone-App.canvas, 4-Prompts-and-Notes.canvas
AGENTS.md                      guide for AI agents
prompts/                       Prompt 1 (build the apps + .encore format), Prompt 2 (AI DJ mixing)
notes/                         overview, design language, mix-animation spec, DJ research, sources
screens/mac/  screens/iphone/  <screen>.png (render), <screen>.html (standalone code), source/<screen>.dc.html (original design source)
icon/                          Liquid Glass app icon: AppIcon.icon (Icon Composer file), ictool render script, previews
references/                    AJ's reference screenshots and sketch
design-canvas/canvas.json      the original design canvas layout (pages, frames, positions)
tools/minirt.js                tiny renderer that lets the .html screens open without the design tool
```

Live, editable version of the mockup: https://claude.ai/artifact/VRc5Admd8iB1RBmgFLGCxh
