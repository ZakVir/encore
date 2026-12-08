# PROMPT 1 — Build Encore for Mac + iPhone, and the `.encore` file format
### Run once, on the Mac mini or MacBook (Xcode 26+ installed). Model: Opus 5.5, medium effort.

> HOW TO USE
> 1. Install the latest Xcode from the App Store and open it once.
> 2. Screenshot every frame of the design mockup (https://claude.ai/artifact/VRc5Admd8iB1RBmgFLGCxh), both the **Mac app** and **iPhone app** pages, into `~/encore-app/design/reference/`, named after the frame (`Library.png`, `Mix.png`, `iHome.png`, `iT3.png`…).
> 3. `cd ~/encore-app`, run `claude`, and paste everything below the line.
> 4. When it finishes, it gives you `HANDOFF_PROMPT.md`. Bring that file back to Claude (chat) so the mixing prompt can be finalised to match the format exactly.

---

You are a senior Apple platforms engineer, audio engineer and product designer. Build **Encore**, a native macOS app **and a companion iPhone app**, in **SwiftUI with Apple's native Liquid Glass**, centred on a new, fully custom file format, **`.encore`**.

**The core idea:** a separate AI DJ (Claude Code running a mixing prompt) analyses a folder of songs, orders them, designs every transition and special dance moment, and compiles the entire party into ONE `.encore` file. When that file lands in the Encore folder (or is double-clicked), the app automatically imports it and shows everything: songs, order, blocks, transitions, dances, lyrics, waveforms. It plays the mix like a professional DJ and lets me edit it.

**Fully pre-made, no live crowd reactions.** The whole night is planned and pre-rendered in advance, so there are NO vibe buttons, NO "Banger Now", NO live pivots or skip-to-another-block features, and no live remixing. There are only two live controls on party night (besides Play/Pause and volume):
- the **Mic button** (B4): one click on the Mac OR the iPhone fades the music out so I can make an announcement, and one more click (on either device) fades it back in from the same spot;
- **Emergency Skip** (B5): jump to ANY song from ANY point in the current song, with a transition that still sounds professional. After a skip, the mix carries on in the planned order from that song.

You build the **format, the backend and the frontend**. You do NOT do the mixing itself. Work autonomously in phases, commit to git after each phase, and only ask me if something is truly blocking.

## Part 0 — Read Apple's own docs FIRST (required)
Before writing any UI code, **fetch and read these Apple pages yourself** (use your web fetch tool). Apple's documentation pages also have a clean Markdown version: add `.md` to the URL (e.g. `https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass.md`). Save short notes from each page to `docs/apple/<page>.md` in the repo, quoting the rules you'll apply, and cite them in code comments where you implement them. If a link 404s, search `developer.apple.com` for the page title. Prefer Apple's sample code patterns over inventing your own.

**Liquid Glass: the overview and how to adopt it**
- Liquid Glass (technology overview): https://developer.apple.com/documentation/technologyoverviews/liquid-glass
- Adopting Liquid Glass: https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass
- Applying Liquid Glass to custom views: https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views
- `glassEffect(_:in:)`: https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)
- `Glass` (regular / clear / tint / interactive): https://developer.apple.com/documentation/swiftui/glass
- `GlassEffectContainer`: https://developer.apple.com/documentation/swiftui/glasseffectcontainer
- `glassEffectID(_:in:)` (morphing), button styles `.glass` / `.glassProminent`: find them from the pages above

**Apple's sample app (study its code and copy its patterns)**
- Landmarks: Building an app with Liquid Glass (download the project): https://developer.apple.com/documentation/swiftui/landmarks-building-an-app-with-liquid-glass
- Landmarks: Applying a background extension effect: https://developer.apple.com/documentation/swiftui/landmarks-applying-a-background-extension-effect
- Landmarks: Refining the system provided Liquid Glass effect in toolbars: https://developer.apple.com/documentation/swiftui/landmarks-refining-the-system-provided-glass-effect-in-toolbars
- Landmarks: Displaying custom activity badges (custom glass + morphing): https://developer.apple.com/documentation/swiftui/landmarks-displaying-custom-activity-badges

**Human Interface Guidelines (design rules)**
- HIG home: https://developer.apple.com/design/human-interface-guidelines
- Materials (Liquid Glass vs standard materials): https://developer.apple.com/design/human-interface-guidelines/materials
- Toolbars: https://developer.apple.com/design/human-interface-guidelines/toolbars
- Tab bars: https://developer.apple.com/design/human-interface-guidelines/tab-bars
- Sidebars: https://developer.apple.com/design/human-interface-guidelines/sidebars
- Split views: https://developer.apple.com/design/human-interface-guidelines/split-views
- Sheets: https://developer.apple.com/design/human-interface-guidelines/sheets
- Menus: https://developer.apple.com/design/human-interface-guidelines/menus
- The menu bar: https://developer.apple.com/design/human-interface-guidelines/the-menu-bar
- Buttons: https://developer.apple.com/design/human-interface-guidelines/buttons
- Lists and tables: https://developer.apple.com/design/human-interface-guidelines/lists-and-tables
- Typography: https://developer.apple.com/design/human-interface-guidelines/typography
- Color: https://developer.apple.com/design/human-interface-guidelines/color
- SF Symbols: https://developer.apple.com/design/human-interface-guidelines/sf-symbols
- Motion: https://developer.apple.com/design/human-interface-guidelines/motion
- Playing audio: https://developer.apple.com/design/human-interface-guidelines/playing-audio
- Live Activities: https://developer.apple.com/design/human-interface-guidelines/live-activities
- Widgets: https://developer.apple.com/design/human-interface-guidelines/widgets
- App icons (Icon Composer, layered icons): https://developer.apple.com/design/human-interface-guidelines/app-icons
- Accessibility: https://developer.apple.com/design/human-interface-guidelines/accessibility

**WWDC25 sessions (read the transcripts and the Code tab on each page)**
- Meet Liquid Glass: https://developer.apple.com/videos/play/wwdc2025/219/
- Get to know the new design system: https://developer.apple.com/videos/play/wwdc2025/356/
- Build a SwiftUI app with the new design: https://developer.apple.com/videos/play/wwdc2025/323/
- Build a UIKit app with the new design (tab bar accessory, minimize behaviour): https://developer.apple.com/videos/play/wwdc2025/284/
- Build an AppKit app with the new design: https://developer.apple.com/videos/play/wwdc2025/310/

**App icon (read before B6)**
- Creating your app icon using Icon Composer: https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer
- Configuring your app icon: https://developer.apple.com/documentation/xcode/configuring-your-app-icon
- Icon Composer (download + overview): https://developer.apple.com/icon-composer/
- Adopting Liquid Glass › App icons: https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass
- Apple Design Resources (icon production templates and grids): https://developer.apple.com/design/resources/
- WWDC25 Say hello to the new look of app icons: https://developer.apple.com/videos/play/wwdc2025/220/
- WWDC25 Create icons with Icon Composer: https://developer.apple.com/videos/play/wwdc2025/361/
- Open-source `.icon` tools (MIT): icon-composer-mcp (create/edit `.icon`, render real Liquid Glass with Apple's `ictool`): https://github.com/ethbak/icon-composer-mcp · IconKit: https://github.com/rozd/icon-kit

**Building iOS and macOS apps in general (read the overview pages and follow the patterns before M0)**
- Develop in Swift tutorials (project setup, SwiftUI basics, navigation, SwiftData): https://developer.apple.com/tutorials/develop-in-swift
- SwiftUI pathway: https://developer.apple.com/pathways/swiftui/ and Get started: https://developer.apple.com/swiftui/get-started
- SwiftUI resources (sample code, tutorials, videos): https://developer.apple.com/swiftui/resources
- Apple Developer Pathway (the full path from idea to shipping): https://developer.apple.com/programs/pathway
- SwiftUI docs root: https://developer.apple.com/documentation/swiftui
- Xcode docs (projects, targets, signing, capabilities, running on a real device): https://developer.apple.com/documentation/xcode
- Running your app in Simulator or on a device: https://developer.apple.com/documentation/xcode/running-your-app-in-simulator-or-on-a-device
- Uniform Type Identifiers (for the `.encore` type): https://developer.apple.com/documentation/uniformtypeidentifiers

**Connecting devices: local network, nearby devices, peer-to-peer (read ALL of these before building C4)**
- Network framework (NWListener, NWBrowser, NWConnection, NetworkConnection, Bonjour, TLS): https://developer.apple.com/documentation/Network
- Sample — Building a custom peer-to-peer protocol (Bonjour + TLS + framed messages; copy its structure for the Encore protocol): https://developer.apple.com/documentation/Network/building-a-custom-peer-to-peer-protocol
- TN3179 Understanding local network privacy (the permission prompt, `NSLocalNetworkUsageDescription`, `NSBonjourServices`, the multicast entitlement, how to trigger and detect the prompt): https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy
- WWDC20 Support local network privacy in your app: https://developer.apple.com/videos/play/wwdc2020/10110/
- DeviceDiscoveryUI (Apple's system device picker + pairing UI, then connect with Network or Wi-Fi Aware): https://developer.apple.com/documentation/devicediscoveryui
- Wi-Fi Aware (iOS 26, iPhone 12 and later; direct, encrypted peer-to-peer with no shared Wi-Fi or internet): https://developer.apple.com/documentation/wifiaware
  - Adopting Wi-Fi Aware (entitlement, Info.plist services): https://developer.apple.com/documentation/wifiaware/adopting-wi-fi-aware
  - Connecting paired devices: https://developer.apple.com/documentation/wifiaware/connecting-paired-devices
  - Sample — Building peer-to-peer apps: https://developer.apple.com/documentation/wifiaware/building-peer-to-peer-apps
- AccessorySetupKit (only for pairing hardware accessories; read it so you know when NOT to use it): https://developer.apple.com/documentation/accessorysetupkit
- TN3111 iOS Wi-Fi API overview (which Wi-Fi API fits which job): https://developer.apple.com/documentation/technotes/tn3111-ios-wifi-api-overview
- Multipeer Connectivity (older, simpler peer-to-peer; compare it, then prefer Network framework): https://developer.apple.com/documentation/multipeerconnectivity
- Nearby Interaction (UWB distance/direction; optional "hold your iPhone near the Mac to pair" idea, only if the docs say it fits): https://developer.apple.com/documentation/nearbyinteraction
- NSUserActivity / Handoff (continue Now Playing from Mac to iPhone): https://developer.apple.com/documentation/foundation/nsuseractivity
- Keychain services (store the pairing key): https://developer.apple.com/documentation/security/keychain-services
- BackgroundTasks (keep sync running sensibly when backgrounded): https://developer.apple.com/documentation/backgroundtasks
- Audio that keeps playing and shows on the Lock Screen: AVAudioSession https://developer.apple.com/documentation/avfaudio/avaudiosession, MPNowPlayingInfoCenter https://developer.apple.com/documentation/mediaplayer/mpnowplayinginfocenter, MPRemoteCommandCenter https://developer.apple.com/documentation/mediaplayer/mpremotecommandcenter
- Check every framework's **Availability** line on its doc page. Some (for example Wi-Fi Aware) are iPhone/iPad only, so they can't be the Mac↔iPhone link. Write what you find in `docs/apple/connectivity.md` before writing C4 code.

**SwiftUI / framework APIs you will use (look up each one in the docs at https://developer.apple.com/documentation/swiftui and https://developer.apple.com/documentation before implementing)**
`TabView` + `Tab(role: .search)`, `tabViewBottomAccessory` / `tabViewBottomAccessoryPlacement`, `tabBarMinimizeBehavior`, `NavigationSplitView`, `inspector`, `toolbar` + `ToolbarSpacer`, `backgroundExtensionEffect`, `matchedTransitionSource` + `navigationTransition(.zoom)`, `matchedGeometryEffect`, `MeshGradient`, `KeyframeAnimator`, `PhaseAnimator`, `TimelineView`, `Menu`, `Settings`, `MenuBarExtra`, `commands`, `ConcentricRectangle`, `scrollTargetBehavior`, ActivityKit (Live Activities), WidgetKit + ControlWidget, AVFoundation `AVAudioEngine` (manual rendering mode), `AVRoutePickerView`, Network framework (`NWListener`/`NWBrowser`, Bonjour), SwiftData, UniformTypeIdentifiers (exported UTI + document packages), QuickLook preview/thumbnail extensions.

**How to use what you read**
- When the docs and this prompt disagree on *how* to do something, follow Apple's docs and note the change in `docs/apple/DEVIATIONS.md`.
- In milestone M9 (design polish), re-read Materials, Toolbars, Tab bars and Adopting Liquid Glass, then review every screen against them. Log each finding and fix in `docs/apple/REVIEW.md`.

## Part A — The `.encore` file format (design this first; everything depends on it)

### A1. Container
- A macOS **document package** (a folder that Finder shows as one file) with extension `.encore`. Declare an exported UTI `app.encore.mix` conforming to `com.apple.package` and `public.composite-content`, with a custom document icon.
- Also define `.encorez`: the same package zipped into one file for sharing/AirDrop. The app opens both. Importing a `.encorez` unpacks it into the library.
- Everything inside uses relative paths, so a `.encore` works when moved, copied, synced or AirDropped.

### A2. Layout
```
Party Name.encore/
  manifest.json            # the single source of truth (schema below)
  brief.json               # the party brief it was made from (event, genres, songs, rules, dances)
  tracks/<id>.flac         # loudness-matched audio for every track used or available
  stems/<id>/{vocals,drums,bass,other}.flac   # optional; enables vocal swaps and live editing
  analysis/<id>.json       # beats, downbeats, bars, phrases, sections, key, energy curve, vocal regions
  lyrics/<id>.json         # timed lines/words + profanity spans
  waveforms/<id>.json      # ~100 peaks/s + 3-band values (for fast drawing)
  art/<id>.jpg             # album art, or a generated placeholder
  segments/<seg>.flac      # OPTIONAL pre-rendered audio pieces (gapless); a cache, rebuildable from the manifest
  previews/<transition>.m4a  # optional 40 s preview of each transition
  backup/full_mix.m4a      # emergency continuous mix of the main path
  reports/qc.json, reports/notes.md   # quality-check results and the DJ's notes
  thumbnail.png            # for Finder / Quick Look
```

### A3. `manifest.json` (write a JSON Schema at `Format/encore.schema.json` and a human spec at `Format/MIX_FORMAT_SPEC.md`)
Top level: `format: "encore"`, `version: 1` (semantic, with migration support), `created_by` (tool + model), `created_at`, `event` (name, date, timezone, venue, run_of_show), `tracks{}`, `timeline` (ordered list of **blocks**), `transitions[]`, `moments[]`, `hold_points[]`, `rules`, `recommendations[]` (the shopping list), `render` (loudness targets, sample rate, which segments are valid).
- **track:** id, title, artist, album, duration, bpm (with confidence), key + camelot, energy 1–10, genre, language, clean_status (CLEAN|SUSPECT|EXPLICIT), user_added, must_play, file/stems/analysis/lyrics/waveform/art paths, cue points (named: mix_in, mix_out, drop, vocal_start, hook…), and the **skip data** the AI DJ prepares for B5: `beatgrid` (every beat and downbeat time), `phrases` (start bar of every 8/16-bar phrase, with section labels intro/verse/chorus/drop/outro), `vocal_activity` (per bar, from the vocal stem), `entry_cues` (3–5 ranked places a skip may land in this song, e.g. intro phrase start, first hook, drop, each with bar, time, label and whether it starts vocal-free) and an `instrumental` stem path (needed to drop vocals out instantly).
- **block:** id, name, kind (`main` | `moment`), planned start time, energy target, ordered entries (track id + play-from / play-to in bars or seconds), and the transition ids between them.
- **transition:** id, from, to, technique (`blend`, `quick_blend`, `cut`, `echo_out`, `filter_sweep`, `vocal_drop`, `acapella_tease`, `backspin`, `brake`, `bridge_edit`…), out_bar, in_bar, length_bars, tempo plan (ramp curve), automation curves (normalised 0–1 time: vol_out, vol_in, low_out, low_in, mid, high, hp_in, lp_out, fx_send, echo feedback), stem choices, the reason it was chosen, QC result, locked flag, segment id (if pre-rendered), dirty flag.
- **moment** (special dances and ceremonies): id, name, kind (`performance` for a choreographed dance with an exact edit, `group_dance` e.g. garba/raas/bhangra circle/line dance, `couple_dance`, `entrance`, `ceremony`, `announcement`, `slow_song`), placement in the timeline (it plays automatically when the mix reaches it; `hold_before: true` makes it a hold point, see below), the audio (track ids with exact in/out seconds, or one pre-cut performance file), rules (`no_transitions_inside`, hard start on cue, pre-roll silence or countdown, fade-out length, what plays after), a tempo plan for group dances (e.g. start moderate and accelerate across the set), a cue sheet for whoever runs the night, and the performers/notes.
- **hold point** (optional, written by the AI DJ from the brief, e.g. before a choreographed performance or a speech): position (after which track / at which bar), label ("Before Couple Dance"), fade-out length. When the mix reaches it, the music fades out and pauses exactly like the Mic button, and the Mic toggle shows **"Start <moment>"** — one click fades into the moment. No other live decisions exist.
- **rules:** clean policy (user picks allowed, additions must be clean), lyric blur on screen, no same artist back-to-back, max stretch %.

### A4. Format toolkit (the "backend" library)
- **`EncoreKit`** Swift package: Codable models; load/save with atomic writes and rolling backups; schema validation; versioning and migrations; integrity checks (every referenced file exists, durations add up, segment chains are continuous, transitions sit on phrase boundaries); `.encorez` pack/unpack; diffing two manifests (used for "what changed" and undo).
- **`encore` command-line tool** (built from the same package and installed to `/usr/local/bin` or `~/.local/bin`) so the AI DJ can use it while mixing:
  - `encore validate <file>` (clear, numbered errors, plus `--json`)
  - `encore info <file>`
  - `encore render <file> [--only-dirty] [--transition id]` (rebuilds segments and the backup mix with the native renderer)
  - `encore preview <file> --transition id`
  - `encore skiptest <file> [--count 500]` (renders random emergency skips with the B5 engine and reports any problems, so the AI DJ can check its skip data)
  - `encore pack|unpack`
  - `encore schema` (prints the JSON Schema)
  - `encore new --brief brief.json` (empty skeleton)
- **Native renderer** (used by both the app and the CLI): `AVAudioEngine` manual (offline) rendering that builds any transition or block from tracks + stems + manifest curves (time-stretch with the highest-quality Apple time-pitch, sample-accurate placement on downbeats, EQ/filter/delay automation, a −1 dBTP limiter, consistent loudness). Pre-rendered segments from the AI DJ are preferred when valid; the renderer rebuilds anything dirty.
- **Quick Look** preview extension (shows art, event, blocks and run time) and a **thumbnail** extension for `.encore` files. A **Spotlight** importer is optional.

### A5. Library and auto-import
- Library folder: `~/Music/Encore/` with `Mixes/` (finished `.encore` files) and `Inbox/` (drop zone). Watch both with FSEvents. When a new or updated `.encore` appears (including one written by Claude Code while the app is open), validate it, index it into a small SwiftData store (parties, tracks, history) and show it in the Library within a few seconds, with a toast like "Cousin's Party — 186 songs, 4:02 — ready".
- Double-clicking a `.encore` in Finder opens it. Dropping one on the app icon or window imports it.
- If validation fails, show the errors in plain English with a "Copy Errors" button, so I can paste them back to the AI DJ to fix.

## Part B — The Mac app (SwiftUI + native Liquid Glass)

### B1. Design rules
- macOS 26 (Tahoe) or newer, Apple Silicon, Swift 6, SwiftUI-first.
- `design/reference/*.png` are the layout reference for every screen. Open them all before writing UI. Match their structure and content, but render with **real system materials**, not imitations.
- Follow Apple's "Adopting Liquid Glass":
  - Use standard components (NavigationSplitView, toolbar, inspector, sheets, popovers, menus, Settings, MenuBarExtra) and don't put custom backgrounds on bars or sidebars.
  - Glass only on the controls/navigation layer (toolbars, transport capsule, Mic button, queue sidebar, transition card, popovers). Art, lyrics, waveforms and the timeline are content.
  - For custom controls, use `.glassEffect(_:in:)` sparingly inside a `GlassEffectContainer`, `.buttonStyle(.glass)`, and `.buttonStyle(.glassProminent)` for primary actions (Play/Pause, the Mic button, Re-render).
  - Group toolbar items by function with `ToolbarSpacer`, use SF Symbols with accessibility labels, and don't mix text and icons in one group.
  - Use `.backgroundExtensionEffect()` under the sidebar and inspector, and concentric rounded corners.
  - Never put glass on glass, and use title-case headers.
  - Test with Reduce Transparency, Reduce Motion and Increase Contrast.
- Dynamic color from the current album art (cross-fade on song change). SF Pro, tabular numerals, no emojis.

### B2. Screens (each matches its reference frame)
1. **Library:** glass sidebar (Parties = every `.encore` found, Library: All Songs / Shopping List / Needs Review, Exports, plus a folder-status pill). Party detail: stats, Open Stage / Edit in Studio / Party Checklist, "The Night" blocks and **moments** timeline, and a drop zone.
2. **New Party brief:** a grouped Form (event, run of show, genres with share sliders, your songs (always kept even if explicit), must-play moments, **special dances** (name, type, song(s), exact start/end, who's performing, when), rules). It saves `brief.json` into `~/Music/Encore/Briefs/<party>/` along with a **"Copy Mixing Prompt"** button (see B5). The app doesn't mix. It hands the brief to the AI DJ.
3. **Shopping List:** reads `recommendations[]` (song, version to get, BPM, why it fits, star, In Folder / Missing, auto-updated by watching the music folder).
4. **Import / Validate sheet:** shown when a `.encore` arrives: progress through validation, indexing and waveform caching, a "Needs Your Eye" list (explicit user picks, suspect lyrics, missing files), and Open.
5. **Stage**, with toolbar views [Mix · Lyrics · Queue] and full screen:
   - **Mix:** Now Playing art | glass transition card (countdown ring, technique, crossfade curve, key/tempo match) | Up Next art; transport capsule with the prominent **Mic button** (B4) and a Skip button (B5); glass queue sidebar with a "Mixing in" tag.
   - **Lyrics:** big art + transport on the left; huge synced lyrics on the right, with profanity blurred.
   - **Queue:** art + transport plus the glass queue sidebar.
   - **Moments:** upcoming moments appear as quiet glass chips with their planned time (e.g. "Couple Dance · in 12:40"). They play automatically when the mix reaches them: the current song fades or echoes out as planned, then the performance edit plays **exactly as cut, with nothing mixed into it**. If the moment has a hold point, the music fades and waits, and the Mic button reads "Start Couple Dance". When it ends, the mix continues as planned.
6. **Studio:** Now/Next header with a transition chip; live dual waveform with bar numbers (Canvas/Metal from the peaks); the full-night timeline with lanes, block bands, moment bands, transitions and curves; a transition popover (style, length, tempo, vocals, preview) and an inspector with a draggable curve editor, Lock and Reset to Original Plan; drag reorder; Undo/Redo; "Re-render N Changes" (native renderer, hot-swaps without stopping playback). Every edit is written back into the `.encore` (with a backup).
7. **Settings:** General, Audio (speakers, headphone cue output, safety limiter), Mic (fade-out time, default 1.5 s; fade-in time, default 2 s; rewind on resume 0–2 s, default 0), Clean Rules, Library folders.
8. **Party Checklist** sheet: power, Wi-Fi off, Focus on, backup mix exported, sound check, volume.
9. **Menu bar** (`.commands`):
   - **File:** New Party Brief… ⌘N · Open Mix… ⌘O · Open Recent · Import Mix… ⇧⌘I · Show Library Folder · Copy Mixing Prompt · Export › (Backup Mix, `.encorez`, rekordbox XML, REAPER project, M3U8, Tracklist) · Validate Mix · Re-render Changes ⇧⌘R
   - **Mix:** Check Every Transition ⌘K · Change Transition Style › · Lock ⌘L · Swap With Next ⌥⌘↓ · Reset to Original Plan
   - **Playback:** Play/Pause Space · Mic On/Off M · Skip To… ⌘→ (opens the skip picker) · Cancel Skip Esc · Play Backup Mix ⌥⌘B
   - **View:** Stage/Studio · Mix/Lyrics/Queue · Full Screen · Inspector
   - **Help:** Party Night Guide · Format Spec
10. **MenuBarExtra** mini player: now/next, countdown to the next mix, Play/Pause, the Mic button and Skip To…
11. Polished empty, loading and error states everywhere.

### B3. Audio engine
- `AVAudioEngine` with player nodes. Gaplessly schedule valid pre-rendered segments; render dirty ones on the fly with the native renderer. Stream from disk, preloading about 3 segments ahead.
- **Pre-made playback only:** play the planned timeline in order. No live re-ordering or crowd-reaction switching on party night (editing happens in Studio beforehand).
- **Mic fade:** see B4.
- **Emergency Skip:** see B5 (live, real-time transition built by the engine).
- **Moments:** exact playback of the performance edit, with no crossfades inside and the specified lead-in/out.
- **Master chain:** trim → treble shelf → peak limiter (−1 dB) → volume. Main output device selection plus an optional headphone cue device.
- **Safety:** if a segment fails, skip it instantly. If the engine fails, play `backup/full_mix.m4a`. Never silence. Keep the Mac awake (IOPMAssertion) while playing.

### B4. The Mic button (announcements) — the one live control
- **What it does:** one click fades the current music out smoothly (equal-power curve, default 1.5 s, no clicks or pops), then pauses playback at that exact sample. I talk on the venue mic (Encore does not record or process the microphone). One more click resumes from the same spot and fades back in (default 2 s). If it was paused in the middle of a pre-rendered transition, that transition simply continues as rendered.
- **It's one toggle shared by both apps:** clicking on the Mac or on the iPhone does the same thing, and both show the same state instantly. The Mac is the source of truth. The phone sends the *desired* state (`mic(on: true/false)`), not "toggle", so two quick taps on two devices can't fight each other.
- **Where it lives:**
  - **Mac:** a prominent glass button in the transport capsule (SF Symbol `mic.fill`; label "Mic"), the shortcut **M**, the Playback menu, and the MenuBarExtra. It is reachable in every Stage view and in full screen.
  - **iPhone:** a large glass Mic button in the Now Playing transport row and on the mini player, plus the Lock Screen / Live Activity, Dynamic Island and a Control Center control, so I can do it without unlocking or opening the app.
- **"Mic on" state (both apps):** the button turns tinted (`.glassProminent`, system red) and reads "Resume Music"; a calm banner shows "Mic on · music paused · 0:24" with a running timer; the transition animation and countdowns freeze. On iPhone, a light haptic confirms each change.
- **Hold points** (from the manifest) use the same state: the music fades out by itself at the planned spot and the button reads "Start <moment>".
- **Timing:** everything after the pause just shifts later; planned times shown in the UI update to "in mm:ss" from now.
- **Safety:** fades are sample-accurate volume ramps after the limiter; if the connection to the phone drops, the Mac button still works; never leave the music stuck at a low level — resume always ends at full planned volume.

### B5. Emergency Skip — jump to any song, from any point, and still sound like a pro
Nothing is pre-rendered for skips (there are too many from/to combinations), so the engine builds the transition **live in real time** from the skip data in the manifest. Design and test this carefully; it has to sound good every time.
- **How I use it:** in the Queue (Mac sidebar or iPhone Queue) tap any song → **"Skip Here"**; or press the Skip button / ⌘→ to open a searchable picker of every song in the mix (search by title/artist). A small sheet confirms the target and the timing, with the engine's chosen technique shown: **On the next bar** (default), **Right now** (next beat), or **At the end of this phrase** (smoothest; shows "in 0:09"). One more tap starts it. A countdown card like the normal transition card appears, and the skip can be cancelled (Esc / Cancel) until it starts.
- **Where it starts (outgoing song):** always quantised to the beatgrid, never mid-beat: next beat, next downbeat, or next phrase start, as chosen.
- **Where it lands (incoming song):** the best `entry_cue` in the target. Prefer a vocal-free phrase start (intro or instrumental build); use the hook/drop when the energy should stay high. Never land mid-phrase; incoming always starts on its downbeat aligned to the outgoing grid.
- **Choosing the technique automatically (one rule table in EncoreKit, unit-tested):**
  - **BPM within ±6% and keys compatible (Camelot same/±1/relative):** tempo-match the incoming track (high-quality time-pitch, then ramp it back to its natural tempo over 8–16 bars after the outgoing is gone), and do a **2–4 bar quick blend with a bass swap on the downbeat** (high-pass incoming until the swap). If the outgoing has vocals in that bar, switch the outgoing to its instrumental stem first so two vocals never overlap.
  - **BPM within ±6% but keys clash:** a short **filter sweep** (high-pass outgoing over 1–2 bars) and drop the incoming on the downbeat at full volume.
  - **Big tempo gap or genre jump (everything else):** a **BPM-synced echo out** (delay 1/4 or 1/2 note at the outgoing BPM, feedback ~45%, low-pass sweep, volume down over 1–2 bars) with the incoming entering cleanly on its downbeat after the tail; or, for "Right now", a 1-beat fade/cut on the beat. Optional backspin/brake as a style setting.
  - **Skipping INTO a performance moment:** clean fade of the outgoing (≈2 s), then the performance plays from its start exactly as cut. **Skipping OUT of a moment** (emergency stop): fade over 2 s then enter the target.
- **DSP chain:** live `AVAudioEngine` nodes per deck (player → time-pitch → EQ/filter → delay send → fader) with sample-accurate automation scheduled ahead, then the normal master chain and limiter. Equal-power curves; loudness-matched using each track's analysed LUFS; no clicks; never more than 150 ms of near-silence.
- **After the skip:** the mix continues from the target song in the planned order. Use the target's planned outgoing transition as soon as the playhead reaches it (pre-rendered segments stay valid after the target's mix_in point). Everything skipped is marked "Skipped" (grey) in the queue, and planned times re-flow.
- **Both apps:** the same skip picker and sheet exist on Mac and iPhone; the iPhone sends `skip(to: trackID, timing: nextBeat|nextBar|phraseEnd)` and the Mac answers with the plan (technique, start time) so both show the same countdown.
- **Tests:** a fuzz test that offline-renders 500 random skips (random from-point, random target, all three timings) and checks for clicks (sample discontinuities), peaks over −1 dBTP, silence gaps, beat alignment within 10 ms, and loudness jumps under 2 LU. Plus listening renders of 20 representative skips saved to `tests/skips/` for me.

### B6. App icon — one layered Liquid Glass icon for Mac and iPhone
The icon is already built as a real Icon Composer file: `icon/AppIcon.icon` (from the design package; see `icon/README.md` and `icon/preview/sheet.png`). Concept: two album covers overlapping on a diagonal (the Now Playing mix animation) with a record floating on the front cover, over a pink → violet gradient. It has **3 Liquid Glass groups**, front to back: **Record** (glass, specular, coloured shadow), **Front Cover** (glass, specular, 25% translucency) and **Back Cover** (frosted glass with blur material 0.5 and 50% translucency, so the overlap refracts), with a dark-mode background and colours.
- **Use it:** copy `icon/AppIcon.icon` into the project, add it to both the Mac and iPhone targets, remove any asset-catalog AppIcon, and set each target's App Icon name to `AppIcon`. Xcode generates older-OS versions automatically.
- **Verify the real glass:** run `icon/render-with-ictool.sh` (it calls Apple's `ictool` inside Icon Composer: `ictool AppIcon.icon --export-image --output-file out.png --platform iOS|macOS --rendition Default|Dark|ClearLight|ClearDark|TintedLight|TintedDark --width 1024 --height 1024 --scale 1`) and look at all 12 renders. If Icon Composer isn't installed, ask me to install it (`brew install --cask icon-composer`, or Xcode › Open Developer Tool › Icon Composer).
- **Editing:** `icon.json` is plain JSON (keys: `fill`/`fill-specializations` with `linear-gradient` + `orientation`; `groups[]` with `name`, `layers[]` {`image-name`, `name`, `glass`, `opacity`, `fill`/`fill-specializations`, `position` {`scale`, `translation-in-points`}}, group `specular`, `shadow` {`kind`: `neutral`|`layer-color`|`none`, `opacity`}, `translucency` {`enabled`, `value`}, `blur-material`, `lighting`; `supported-platforms` {`squares`: `shared`}). Colours are `srgb:r,g,b,a` (0–1). Re-render with ictool after any change. The open-source `icon-composer-mcp` (MIT, link in Part 0) can also create, edit and render `.icon` files from the command line.
- **Rules from Apple's guidance (for any icon change):** 1024×1024 square layers on the full canvas, **no rounded-corner mask**, **no baked-in shadows, highlights, blurs or glows** (the system adds Liquid Glass); vector SVG layers numbered back to front; clearly defined edges; a few simple filled overlapping shapes (at most 4 groups); no text, thin lines, photos, UI copies or Apple hardware; content centred; keep part of the foreground white or near-white; keep the same features across Default, Dark, Clear and Tinted.
- **Also:** use the icon on the `.encore` document icon (a small version on a document shape) and check small sizes (Settings, Spotlight, notifications, the Dock, the Finder sidebar).

## Part C — Encore for iPhone (native SwiftUI, iOS 26+, Liquid Glass)

### C1. What it is
A companion iPhone app in the same Xcode project (a multiplatform app or a separate iOS target sharing **EncoreKit**). It works in two modes:
- **Remote for Mac** (default on party night): the Mac plays through the speakers, and the iPhone shows what's playing and what's next, shows the transition animation in sync, and has the **Mic button** (B4) and **Emergency Skip** (B5). No vibe or crowd controls.
- **Play on iPhone:** it opens a `.encore` file on the phone (synced, AirDropped, or from Files/iCloud Drive) and plays it with the same engine (pre-rendered segments), for small parties or when no Mac is around.

### C2. Design: make it feel like Apple made it (match `design/reference/i*.png`)
**Pure Apple, nothing extra.** Copy the structure, spacing, typography and behaviour of Apple's own iOS 26 apps (Music, Podcasts, Settings) as closely as possible. Use system components and system styles wherever they exist, and only build custom views where Apple has none.
- **Typography and colour:** SF Pro through system text styles (`.largeTitle`, `.title2`, `.headline`, `.body`, `.subheadline`, `.footnote`) with Dynamic Type. Use semantic colours only (`.primary`, `.secondary`, `.tertiary`, `systemGroupedBackground`, `secondarySystemGroupedBackground`, separators). Use one app tint: system pink. No custom gradients on cards, no gold, no decorative borders, no ALL-CAPS except where Apple uses them (e.g. a "TONIGHT" eyebrow on a hero card).
- **Structure:**
  - `TabView` with Home, Library, Moments, Mac, plus Search (`role: .search`); `.tabBarMinimizeBehavior(.onScrollDown)`.
  - The mini player is `.tabViewBottomAccessory` and adapts to `tabViewBottomAccessoryPlacement` (hide the extra controls when inline). Hide it with `tabViewBottomAccessory(isEnabled:)` when idle.
  - Large titles; inset-grouped lists for Moments and Mac; horizontal shelves with `.scrollTargetBehavior(.viewAligned)` on Home.
- **Now Playing** is a full-screen sheet opened by a zoom transition from the mini player (`matchedTransitionSource` + `.navigationTransition(.zoom)`; set the presented state in the source view, and fall back to a standard sheet if the iOS 26 zoom bug shows).
  - Layout copies Music: a big rounded cover; title + artist with a glass ••• button; a thin scrubber; huge transport glyphs; a volume slider with speaker icons; and a bottom row of Lyrics · AirPlay (`AVRoutePickerView`) · Queue. The transport row is **Mic · Play/Pause · Skip** (glass Mic circle on the left, Play/Pause centred, the forward glyph on the right opens the skip picker). When the mic is on, the row becomes one red "Resume Music" capsule.
  - The background is an animated mesh gradient (`MeshGradient`) built from the cover's colours, darkened for legibility.
  - One quiet line under the scrubber: "Next: <song> · <style> in 0:42".
- **Mic on** (frame `iMic`): the cover dims slightly, the Mic button becomes tinted red "Resume Music", and a glass banner shows "Mic on · music paused" with a timer. The mini player shows the same state with its own Mic button (frame `iMicMini`).
- **Lyrics** copies Music's lyrics view: huge bold lines, the current one bright, the others dimmed, and auto-scroll. Profanity is blurred.
- **Queue** copies Music's queue, with one addition: a small tertiary-coloured line between songs naming the planned transition ("Echo Out · 8 bars"). Tapping a song (or swipe → Skip Here) opens the **skip sheet** (frame `iSkip`): target song, timing options with the auto-chosen technique, "Afterwards the mix carries on from … in the planned order", Cancel / Skip.
- **Glass** only where Apple puts it: the tab bar, mini player, ••• and toolbar buttons, menus, the segmented picker and the transition card. Use `.buttonStyle(.glass)`, `.glassProminent` for the Mic button when on (tinted red), and `GlassEffectContainer` + `glassEffectID` for morphs.
- Add a **Live Activity / Dynamic Island / Lock Screen** with now/next, a countdown to the next mix, and the Mic button (ActivityKit + App Intents), a Control Center Mic control, and a "Next moment" widget.
- Use haptics for the Mic button, and respect Reduce Motion, Reduce Transparency and Increase Contrast.

### C3. The signature mix animation (frames `iNowPlaying` → `iNP2` → `iNP3` → `iNP4`, and `iT1`–`iT4` for the mini player; see the motion notes beside them in the mockup)
**On Now Playing**, starting 1 bar before the planned mix and driven by the audio's beat clock:
1. **Step back:** the current cover springs smaller and up to the top-left (≈0.6 s) while the next cover glides in from the right edge, lower down. They settle **diagonally** from each other.
2. **Transition card:** a glass card fades in, in the open top-right corner, showing the style name with a waveform symbol, the time left, and **one segment per bar** of the transition. Finished bars fill in, and the current bar softly pulses on the beat. A footnote says what's happening ("Saffron Skies fades out").
3. **Title hand-off:** the title area cross-fades to the incoming song with "mixing from <old song>". The scrubber switches to the new track.
4. **Settle:** on the last bar, the old cover fades away, the new cover grows into the centre at full size (`matchedGeometryEffect`), the card dissolves, and the mesh-gradient background cross-fades to the new cover's colours over 1.5 s.

**On the mini player** (when Now Playing is closed):
1. The subtitle becomes "Up Next in 0:42".
2. About 15 s out, the accessory unfolds upward (glass morph) to show the next song and the style.
3. During the mix, both covers sit diagonally beside the same bar segments and time left.
4. It folds back to a normal mini player with the new song.

**Implementation:**
- `MixTransitionView` with `KeyframeAnimator` for the cover choreography.
- `TimelineView(.animation)` reading the engine's bar position for the segments, so they never drift from the music.
- SwiftUI Previews that scrub through every phase.
- Under Reduce Motion, a simple cross-fade.

### C4. Mac ↔ iPhone connection workflow
- **Read first:** the "Connecting devices" docs in Part 0, and base the code on Apple's *Building a custom peer-to-peer protocol* sample.
- **Discovery:** the Mac app advertises a Bonjour service (`_encore._tcp`) with Network.framework, and the iPhone browses for it. Add `NSLocalNetworkUsageDescription` ("Encore finds your Mac on this Wi-Fi so you can control the party from your phone.") and `NSBonjourServices` = `_encore._tcp` to Info.plist, following TN3179. Show the permission prompt only when the person taps "Connect to Mac", not at launch. If the system DeviceDiscoveryUI picker supports this Mac↔iPhone case (check its Availability), use it for the picker and pairing; otherwise build a native List picker. Pair once with a 6-digit code shown on the Mac, stored in the Keychain on both sides.
- **Party network: AJ's own travel router (GL.iNet Beryl AX).** The Mac and iPhone both join the travel router's Wi-Fi, so the venue's own Wi-Fi rules don't matter. Both devices connect over **Wi-Fi only** (no Ethernet). The router may be in **router mode** (its own network, no internet needed) or **repeater mode** (sharing the venue's internet); Encore must work in either, needs no internet, and must not assume a particular router model, address or mode. Write this into the in-app setup guide and `docs/PARTY_NETWORK.md`:
  - Both devices join the router's **main** Wi-Fi, never a Guest network (guest networks usually isolate devices from each other).
  - If the network check (below) finds the devices can't see each other, explain it in plain words: "Your router is keeping devices apart (client/AP isolation). Turn off isolation in its settings, or switch it to router mode." Repeater mode on some travel routers turns isolation on by itself.
  - Remember the paired Mac's address so reconnecting is instant; suggest (not require) a reserved IP address for the Mac in the router's settings.
  - Turn off the Mac's sleep while Encore is in Stage, and pause big background syncs.
- **Connection fallbacks (in order):** Bonjour discovery → the last known address of the paired Mac (saved) → **manual "Connect by IP"** field in the iPhone's Mac tab (pre-filled with the last known address). If the router itself fails, the Mac plays the mix on its own and the Mac's Mic and Skip controls still work.
- **Network check screen (both apps):** a "Party network" check that shows which network each device is on, whether both are on the same subnet, round-trip latency, and a clear warning if they're on different networks or a Guest network. Run it automatically when pairing and from Settings › Computers.
- **Live channel:** a TLS-protected WebSocket/`NWConnection` with a small, versioned JSON protocol (in EncoreKit):
  - **Mac → iPhone:** `state` (now/next, position, BPM, bar), `transition` events (upcoming/started/bar/finished), `moment` events, `mic` state (on/off, since, reason: button or hold point), and `manifestChanged`.
  - **iPhone → Mac:** `play`, `pause`, `mic(on: Bool)`, `skip(to: trackID, timing)`, `cancelSkip`, `setVolume`. Nothing else: no vibe or reorder commands. **Mac → iPhone** also sends `skipPlan` (target, technique, start time) and `skipStarted/Finished`.
  - Send a clock-sync ping so the phone's animation stays within ~30 ms of the audio. Reconnect automatically.
- **File sync:** "Sync with Mac" copies a `.encore` to the phone over the same connection (resumable chunks), or via AirDrop / Files / iCloud Drive. The iPhone app registers the `.encore` UTI so tapping a file opens it in Encore.
- **Safety:** if the connection drops, the Mac keeps playing on its own. The phone shows "Reconnecting…", and its controls queue up and send when the connection comes back.

### C5. Milestones M0–M9 (build in this order; commit and tag after each; show me a short demo summary each time)
- **M0 — Foundation:** Xcode project with macOS + iOS targets, the EncoreKit Swift package, the `encore` CLI target, CI-style `xcodebuild test` script, design references loaded, and the SwiftLint/format setup.
- **M1 — The `.encore` format:** schema, spec, models, validation, migrations, pack/unpack, the CLI, and a generated demo `.encore` (4 synthetic tracks, 1 hold point, 1 performance moment, 1 garba block) with golden tests.
- **M2 — Audio core (shared):** native renderer and live engine in EncoreKit, used by both apps. Offline render tests (no gaps/clicks, loudness), Mic fade-out/pause/fade-in with no clicks, hold points, the Emergency Skip engine with its 500-skip fuzz test, exact moment playback, backup fallback.
- **M3 — Mac app: Library, auto-import and Stage** (Mix, Lyrics, Queue, moments, the Mic button, Skip Here + skip picker), with dynamic colour and full screen.
- **M4 — Mac app: Studio editing,** write-back, re-render and hot-swap. Plus the New Party brief, Shopping List, Settings, Checklist, menus and MenuBarExtra.
- **M5 — iPhone app shell:** tab bar, mini player accessory, Now Playing zoom sheet, Queue, Moments, Mac tab and Lyrics, running against the demo file in Play on iPhone mode.
- **M6 — The signature transition animation** (C3), locked to the audio clock, with Previews and a Reduce Motion version.
- **M7 — Mac ↔ iPhone connection** (C4): discovery, pairing, the live protocol, remote control, the shared Mic toggle and remote skips, clock sync, file sync, and the `.encore` UTI on iOS.
- **M8 — Live Activity, Dynamic Island, Lock Screen, widget and Control Center control** (all with the Mic button), plus the **app icon** (B6) and the `.encore` document icon.
- **M9 — Polish & hardening:** re-read the Apple docs in Part 0 and audit every screen against them (log the results in `docs/apple/REVIEW.md`), then take XCUITest screenshots of every Mac and iPhone screen compared with the references (at least 3 critique-and-fix rounds; save them to `design/final/`), a 4-hour soak test, network-drop tests, a corrupt-file test, an unplugged-output test, accessibility audit, and a TestFlight-ready archive (or a direct device install via Xcode).

### C6. Handoff (very important)
When everything works, write these files at the project root and show them in the app (Help › Format Spec, and the "Copy Mixing Prompt" button):
- **`Format/MIX_FORMAT_SPEC.md`:** the complete, final format spec with an example manifest.
- **`HANDOFF_PROMPT.md`:** a concise brief for the AI DJ that explains exactly how to produce a valid `.encore` for this app. It covers the folder layout; the manifest fields that are required versus optional; how moments and dances must be encoded; which `encore` CLI commands to use (validate, render, info); the **skip data** every track must carry for B5 (beatgrid, phrases, vocal_activity, entry_cues, instrumental stem) and the hold-point format; where to save the finished file (`~/Music/Encore/Mixes/`) so the app auto-imports it; loudness targets; and the 10 most common validation errors and how to avoid them. Include the JSON Schema path and the demo file as a worked example.

Finish with a short summary of what was built, the test results, how to install the CLI, and where `HANDOFF_PROMPT.md` is.
