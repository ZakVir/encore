# Encore

AI party DJ, native macOS and iOS 26 SwiftUI apps with Liquid Glass, and the `.encore` mix format.

## What it is

Encore pairs an AI DJ workflow with native macOS and iOS 26 SwiftUI apps built around a single `.encore` mix package. An AI DJ analyses a folder of songs, plans the night's blocks, transitions, special dances, and hold points, and compiles the entire party into one self-contained `.encore` file. On party night, Encore for Mac plays the pre-made mix in Stage mode (with Studio for editing beforehand) while Encore for iPhone acts as a companion remote or standalone player with the Mic button and Emergency Skip as the only live controls.

## Repository layout

```text
.
├── EncoreKit/      # Swift package containing the EncoreKit library and the encore CLI
├── Format/         # .encore JSON Schema and human-readable format specification
├── docs/           # Apple Liquid Glass / HIG notes, party network guide, and party night guide
├── design/         # Screen inventory, reference frames, and app icon assets
├── design-src/     # Original design prompts, notes, and source materials
├── scripts/        # Helper scripts (including CLI installation)
├── tests/          # Test fixtures and listening renders
└── demo-out/       # Generated demo output (git-ignored)
```

## Requirements

- Xcode 26+ (Swift 6)
- macOS 26+ (Apple Silicon)
- iOS 26+ (for the companion iPhone app)

## Build and test

```bash
cd EncoreKit && swift build && swift test
```

## Install the CLI

```bash
./scripts/install-cli.sh
```

## Try the demo

Generate a synthetic demo `.encore` package and inspect it with the CLI:

```bash
encore demo --output demo-out/Demo.encore
encore validate demo-out/Demo.encore
encore info demo-out/Demo.encore
encore skiptest demo-out/Demo.encore
```

## Milestones

- [x] **M0 — Foundation:** Xcode project with macOS + iOS targets, the EncoreKit Swift package, the `encore` CLI target, CI-style `xcodebuild test` script, design references loaded, and the SwiftLint/format setup.
- [x] **M1 — The `.encore` format:** Schema, spec, models, validation, migrations, pack/unpack, the CLI, and a generated demo `.encore` (4 synthetic tracks, 1 hold point, 1 performance moment, 1 garba block) with golden tests.
- [x] **M2 — Audio core (shared):** Native renderer and live engine in EncoreKit, used by both apps. Offline render tests (no gaps/clicks, loudness), Mic fade-out/pause/fade-in with no clicks, hold points, the Emergency Skip engine with its 500-skip fuzz test, exact moment playback, and backup fallback.
- [x] **M3 — Mac app: Tonight, auto-import and Now Playing:** Mix, Lyrics, Queue, moments, the Mic button, Skip Here + skip picker, with dynamic colour and full screen.
- [x] **M4 — Mac app: Studio editing:** Write-back, re-render and hot-swap, plus the New Party brief, Shopping List, Settings, Checklist, menus, and MenuBarExtra.
- [x] **M5 — iPhone app shell:** Tab bar, mini player accessory, Now Playing zoom sheet, Queue, Moments, Mac tab, and Lyrics, running against the demo file in Play on iPhone mode.
- [x] **M6 — The signature transition animation:** Diagonal cover choreography and beat-locked bar segments, with SwiftUI Previews and a Reduce Motion version.
- [x] **M7 — Mac ↔ iPhone connection:** Discovery, pairing, live protocol, remote control, shared Mic toggle and remote skips, clock sync, file sync, and the `.encore` UTI on iOS.
- [x] **M8 — Live Activity, widgets and icon:** Live Activity, Dynamic Island, Lock Screen, widget, Control Center Mic control, layered Liquid Glass app icon, and `.encore` document icon.
- [~] **M9 — Polish & hardening (see TODO.md for what remains):** Apple doc audit (`docs/apple/REVIEW.md`), XCUITest screenshot comparisons (`design/final/`), 4-hour soak test, network-drop/corrupt-file/unplugged-output tests, accessibility audit, and TestFlight/device archive.

## Apple Watch

Encore has a Watch companion for the iPhone app: Now Playing with Mic · Play/Pause · Skip, the mix animation, Mic on
and hold-point screens (double tap presses the big button), Sets and Up Next with Skip Here, the Crown for volume,
complications, a Smart Stack widget and a Mic control for Control Center / the Action button. It never plays audio
and talks only to the iPhone, which relays to the Mac. It installs with the iPhone app: on the iPhone open
**Watch › My Watch › Available Apps › Encore › Install**. Details: `docs/WATCH_PLAN.md`.

## Docs

- [Apple Documentation Index](docs/apple/INDEX.md) — Liquid Glass, Landmarks sample, HIG, WWDC25 notes, and SwiftUI API cheat sheet.
- [Mix Format Specification](Format/MIX_FORMAT_SPEC.md) — Complete `.encore` package layout and manifest specification.
- [Handoff Prompt](HANDOFF_PROMPT.md) — Brief for the AI DJ explaining how to produce a valid `.encore` package.
- [Party Network Guide](docs/PARTY_NETWORK.md) — Travel router setup, AP isolation troubleshooting, and connection fallbacks.
- [Party Night Guide](docs/PARTY_NIGHT_GUIDE.md) — Plain-English guide for running the party (Help > Party Night Guide).
- [Screen Inventory](design/SCREENS.md) — Reference list of Mac and iPhone screens.
