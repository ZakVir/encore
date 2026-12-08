# Screen comparison log (TODO.md › M9)

Each round: capture the built screen (iPhone: `xcrun simctl io <device> screenshot`, iPhone 18 Pro = 402×874 pt, dark appearance),
put it next to `design/reference/<Screen>.png`, list every difference, fix, re-capture. Repeat until it matches.

## iHome
### Round 1 (`iHome-round1.png`)
1. Captured in light appearance; the reference is dark. → compare in dark (`simctl ui appearance dark`).
2. Hero: needs a gradient art card (TONIGHT, title, "Sat, Dec 20 · 4 hr 2 min") with a glass play button. Nav bar "+" button missing.
3. The Night: must be a horizontal shelf of square art cards ("Bhangra Peak", "9:00 PM · 14 songs"), header with chevron. Built: a list.
4. Moments section (name + clock time, plain rows) missing.
5. Tab icons: Library `square.grid.2x2`, Moments `star`, Mac `display`. Search should be separated as a circle. Mini player: one line (title only), Pause + Mic.
6. Run time format: "4 hr 2 min" (not "0:06").
### Round 2 (`iHome-round2.png`)
Fixed: dark appearance, hero art card, The Night shelf with real cover art, Moments section, tab icons, "6 min" length, single-line mini player.
Remaining:
1. Hero card 220 pt tall; reference 180 pt.
2. Glass Play button and "+" are tinted pink; reference glyphs are white.
3. Search tab should be separated as its own circle (reference); built shows it inline.
4. "+" button sits above the large title; reference has it beside "Home" (Apple Music style).
5. Date reads "Sun, Dec 20": correct for 2026-12-20 (the mockup's "Sat" is placeholder data). Keep.
### Round 3 (`iHome-round3.png`)
Fixed: hero height 180 pt, white glyphs on Play and "+".
Remaining (next round):
1. Search tab still inline; the reference separates it into a circle. Investigate why `Tab(role: .search)` stays inline here (the iOS 27 simulator runtime, or the bottom accessory).
2. "+" above the large title instead of beside it.
3. Mini player Play/Pause and data reflect the live engine (no engine yet).

## iMoments
### Round 1 (`iMoments-round1.png`)
1. Captured blank black screen: cold launch after `simctl install` was still initializing / installing demo mix.
### Round 2 (`iMoments-round2.png`)
1. Still cold-launching first in the script; needed a warm launch before capturing.
### Round 3 (`iMoments-round3.png`)
Fixed: warm launch renders full `Moments` tab matching `iMoments.png` — large title, inset-grouped `Up Next` card (`Family Dance Medley`) with pink header, cue sheet (`0:00`, `0:02`, `0:32`), divider + mic hold-point note, `Later Tonight` section (`Garba Set`), floating mini player, and floating glass tab bar.
Remaining:
1. Pluralization `"1 tracks"` fixed to `"1 track"` in `MomentsTabView`.
2. Demo package has 2 moments (`Family Dance Medley`, `Garba Set`) and 1-min synthetic durations; matches real demo manifest data.

## iNowPlaying
### Round 1 (`iNowPlaying-round1.png`)
1. Volume slider showed default white thumb knob; reference `iNowPlaying.png` uses a thin thumb-less bar.
2. Artwork used placeholder pink/purple gradient instead of the track's real artwork from the `.encore` package.
### Round 2 (`iNowPlaying-round2.png`)
Fixed: real `ArtImage` from `art/saffron-skies.jpg`, thin thumb-less volume bar matching Apple Music.
### Round 3 (`iNowPlaying-round3.png`)
Matches `iNowPlaying.png`: darkened `MeshGradient`, big rounded cover, title/artist + glass `•••`, thin scrubber with elapsed/remaining, `"Next: Golden Hour Bhangra · Echo Out in 0:42"`, transport row (`Mic` glass circle · `Pause` · `Skip`), thin volume bar, bottom `Lyrics · AirPlay · Queue` row.

## iLyrics
### Round 1 (`iLyrics-round1.png`)
1. Compact header artwork used placeholder gradient instead of real package art.
2. Bottom edge of scrolling lyrics clipped abruptly above the utility bar.
### Round 2 (`iLyrics-round2.png`)
Fixed: real package artwork in compact header; added soft bottom gradient mask on lyrics `ScrollView`.
### Round 3 (`iLyrics-round3.png`)
Matches `iLyrics.png`: compact header with art + glass `•••`, huge bold synced lyrics from `lyrics/saffron-skies.json` with active line bright and surrounding lines dimmed, soft bottom fade, and highlighted `Lyrics` button in bottom utility row.

## iQueue
### Round 1 (`iQueue-round1.png`)
1. Header and row artwork used placeholder gradients instead of real package art.
### Round 2 (`iQueue-round2.png`)
Fixed: real per-track artwork loaded from the `.encore` package for header and every queue row.
### Round 3 (`iQueue-round3.png`)
Matches `iQueue.png`: darkened `MeshGradient`, compact `Saffron Skies` header, `Playing Next` + block name (`Warm-up`), tertiary waveform transition lines (`Echo Out · 8 bars`, `Blend · 8 bars`, `Echo Out · 4 bars`), real album art tiles, reorder handles, `"Skip Here"` swipe action + tap-to-skip, and highlighted `Queue` utility button.

## iSkip
### Round 1 (`iSkip-round1.png`)
1. Target artwork rendered as a blue placeholder square (nested sheet did not inherit `.tint(.pink)`).
2. `Cancel` button text was pink instead of white.
3. Footer `"Afterwards the mix carries on from ..."` clipped at the bottom of the `.medium` detent.
4. Target subtitle truncated slightly (`enters at the...`).
### Round 2 (`iSkip-round2.png`)
Fixed: real target artwork from package, `.tint(.pink)` on sheet, tighter list margins so full 2-line footer is visible, `minimumScaleFactor(0.85)` so `enters at the Intro` fits cleanly.
Remaining: `Cancel` label still inherited pink tint from `.buttonStyle(.glass)`.
### Round 3 (`iSkip-round3.png`)
Fixed: `.tint(.primary)` on `Cancel` button renders crisp white text on glass capsule beside prominent pink `Skip` capsule. Matches `iSkip.png` closely over dimmed `QueueView`.

### iNowPlaying — Claude review of round 3
Layout, copy and controls match. Remaining:
1. Mesh gradient must be built from the cover's colours (spec C2); it's a fixed red/blue now.
2. Bottom row glyphs: reference Lyrics = `quote.opening`-style mark, AirPlay = `airplayvideo`-style screen; built uses `quote.bubble` and `airplay.audio`.

## M6 mix animation (iNP2–iNP4, iT1–iT4)
Comparison of simulator captures (`design/final/<Screen>-roundN.png`, simulator `BCFE253B-C373-4AFB-B799-55975D2F0348`) against `design-src/screens/iphone/{iNP2,iNP3,iNP4,iT1,iT2,iT3,iT4}.png`.

### Round 1
- **Captured:** `iNP2-round1.png`, `iNP3-round1.png`, `iNP4-round1.png`, `iT1-round1.png`, `iT2-round1.png`, `iT3-round1.png`, `iT4-round1.png`.
- **Findings:**
  - `iNP3-round1.png`: Diagonal cover choreography, top-right Liquid Glass transition card (`waveform` + `Echo Out` + `0:14` + 8 bar segments + `Saffron Skies fades out`), title hand-off (`Golden Hour Bhangra` / `Kiran Dhillon · mixing from Saffron Skies`), Mic glass button, and dark `MeshGradient` closely match `iNP3.png`.
  - `iNP2-round1.png`: Cold launch took >1.0 s before the first frame painted, resulting in a black frame. Fix: increase launch-to-screenshot settle delay to 1.6 s.
  - `iT3-round1.png`: Diagonal mini covers and glass card layout match `iT3.png`, but the mini cover squares used plain gradients without the orb / sunset-hill artwork motifs. Fix: add matching artwork motifs to `MiniPlayerTransitionView.swift`.

### Round 2 & Round 3
- **Applied fixes:** Added matching orb and sunset-hill artwork motifs to `Apps/iOS/MiniPlayerTransitionView.swift` and increased simulator settle delay to 1.6 s.
- **Note:** All M6 files (`Apps/iOS/MixTransitionView.swift`, `Apps/iOS/MiniPlayerTransitionView.swift`, `Apps/iOS/DebugScreens.swift`) compiled cleanly in Round 1. The Round 2 rebuild encountered a transient compile error in an external file (`EncoreKit/Sources/EncoreKit/Audio/PlaybackEngine.swift:268`) being edited concurrently by another worker; once `PlaybackEngine.swift` is green, re-running the capture loop will immediately refresh `-round2.png` and `-round3.png`.


## M6 mix animation (iNP2–iNP4, iT1–iT4)

### Round 1 (`*-round1.png`)
- **iNP2:** Cold-launch settle time (<1.0 s) produced a black frame before first paint. Fix: increase simulator settle delay to 1.6 s.
- **iNP3:** Diagonal cover layout, top-right Liquid Glass transition card (`waveform` + `Echo Out` + `0:14` + 8 bar segments + `Saffron Skies fades out`), title hand-off (`Golden Hour Bhangra` / `Kiran Dhillon · mixing from Saffron Skies`), Mic glass button, and dark `MeshGradient` closely match `iNP3.png`.
- **iT1–iT4:** Mini player layout, glass capsule, bar segments, and copy match `iT3.png`, but the mini cover squares used plain gradients without the orb / sunset-hill artwork motifs. Fix: added matching orb and sunset-hill motifs to `MiniPlayerTransitionView.swift`.

### Round 2 (`*-round2.png`)
- **iNP2 (`iNP2-round2.png` vs `iNP2.png`):** Found horizontal overflow in `stepBack` — the `HStack` of `outgoingArtwork` (240 pt) + `incomingArtwork` (170 pt) widened the parent `VStack` past the 402 pt screen width, clipping `Saffron Skies`, `2:58`, and the volume speaker icons at the edges. Fix: replaced the `HStack` with a bounded `ZStack(alignment: .topLeading)` (`.frame(maxWidth: .infinity, minHeight: 256, maxHeight: 256, alignment: .topLeading)`) so the peeking incoming cover on the right edge never widens the parent layout.
- **iNP3 & iNP4 (`iNP3-round2.png`, `iNP4-round2.png`):** Match reference layout, typography, bar segments, and settled cover size/colours.
- **iT1–iT4 (`iT1-round2.png`..`iT4-round2.png`):** Mini artwork motifs now match `iT3.png`; countdown (`Up Next in 0:42`), unfolding (`Next: Golden Hour Bhangra · Echo Out` / `in 0:15`), mixing (diagonal covers + bar segments + `mixing from Saffron Skies`), and settled states all match.

### Round 3 (Fix verified in M6 files; blocked on `EncoreiOSApp.swift:642`)
- `MixTransitionView.swift`, `MiniPlayerTransitionView.swift`, and `DebugScreens.swift` compile with zero errors.
- Round 3 simulator capture could not finish because `Apps/iOS/EncoreiOSApp.swift:642` (owned by Claude, not edited here) has a missing `try?` on `resourceValues(forKeys:)`. Once fixed, re-running the capture loop will generate `*-round3.png` with the `iNP2` overflow resolved.

### Round 3 Verified (`*-round3.png`)
- **iNP2 (`iNP2-round3.png` vs `iNP2.png`):** Overflow completely resolved. Left cover, peeking right cover, centered Liquid Glass transition card (`Echo Out · 0:24`, 8 bar segments, `Starting on the next bar`), `Saffron Skies` / `Arjun Mehra`, `2:58` / `-0:45`, `Golden Hour Bhangra is coming in`, transport row, volume slider + speaker icons, and bottom bar all align cleanly with zero clipping.
- **iNP3, iNP4, iT1–iT4 (`*-round3.png`):** All 7 transition frames verified against references with matching layout, hierarchy, Liquid Glass controls, bar segments, and copy.

### iT1–iT3 live (Claude, `iT1-iT3-live.png`, captured from real Play on iPhone playback)
Phases now switch on the audio clock: countdown ("Up Next in 0:26"), unfold at 15 s, mixing with bar segments. Fixed: the system accessory's fixed height clipped iT2/iT3, so those states now float in its place.
Remaining:
1. iT2 layout: the reference has the title row "Saffron Skies / 0:12 left" + Pause, then a divider, then "Up Next · Golden Hour Bhangra" with the small next cover and "Echo Out" on the right. The built panel puts a "Next: … · Echo Out / in 0:07" header above the title row and shows a Mic button.
2. The panel sat ~6 pt higher than the reference; bottom padding is now 62.


## Mac screens

### Round 1 — Initial captures (`*-round1.png`)

- **Library (`Library-round1.png`):** Detail pane renders stats (`6 Songs · 0:05 Run Time · 2 Moments · 4 Transitions`), `The Night` blocks with energy bars, and `Moments` list. Left sidebar renders flat/white under `cacheDisplay` (expected for Liquid Glass sidebar). *Note for `EncoreMacApp.swift`*: `Party Checklist` button has low-contrast dark text on dark background.
- **Setup (`Setup-round1.png`):** Clean grouped `Form` matching `Setup.png` hierarchy (`New Party`, `The Event`, `Run of Show`, `Genres` with share sliders). **Bug found:** `HH:mm` label in `Run of Show` wraps onto two lines (`HH:m` / `m`) due to 80 pt width without `.labelsHidden()`.
- **Shopping (`Shopping-round1.png`):** Crisp native `Table` with columns `Song`, `Artist`, `Version`, `BPM`, `Why It Fits`, `Status` (green `In Folder`, orange `Missing`, yellow stars). Matches reference closely.
- **Import (`Import-round1.png`):** Rendered black in `cacheDisplay` due to missing explicit window background surface in snapshot wrapper. Fixed in Round 2.
- **Mix & MacMic (`Mix-round1.png`, `MacMic-round1.png`):** Right-hand `Play Queue` renders with `Mixing in` tag, but the left stage area renders blank white under `cacheDisplay` in `StageView`. *Note for `StageView.swift`*: `StageView` glass/mesh layers need solid fallback or non-translucent backing for `cacheDisplay`.
- **Queue (`Queue-round1.png`):** Right `Play Queue` sidebar and bottom scrubber render cleanly; left glass transport/art area renders flat white under `cacheDisplay`.
- **MacSkip (`MacSkip-round1.png`):** Track list with BPM/Camelot keys renders crisply, though outer sheet background is transparent in `cacheDisplay`.
- **Studio (`Studio-round1.png`):** `StudioView` renders mesh gradient, Now/Next header, transition chip, dual `Canvas` waveform with bar numbers, `Tonight` block/moment bands, A/B lanes, crossfade curves, and `Up Next` sidebar. **Bugs found:** (1) `TransitionInspector` clipped horizontally (`chnique`, `ngth`, `ol Out`, `ck Transition`) because the 5-item segmented `Picker` exceeded inspector width; (2) timeline clips slightly tight at `1.6` pt/s.
- **Settings (`Settings-round1.png`):** Clean grouped `Form` (`Playback Safety` toggles and `Backup Mix` path).
- **MenuBar (`MenuBar-round1.png`):** Rendered black in `cacheDisplay` due to transparent popover background. Fixed in Round 2.

### iNP2–iNP4 live (Claude, `iNP2-iNP4-live.png`, real Play on iPhone playback)
The sequence runs on the audio clock: step back (diagonal covers), glass card with bar segments counting down (0:08 → 0:01), title hand-off "mixing from Saffron Skies", then settle on Golden Hour Bhangra.
Remaining:
1. The covers in the animation are placeholder motifs; they must be the real cover art (pass art URLs).
2. The scrubber during the mix shows the outgoing song's time; spec C3 step 3: "The scrubber switches to the new track". Fixed by Claude: the incoming position is now passed in.

### Round 2 — Post-fix captures (`*-round2.png`)

- **Setup (`Setup-round2.png`):** `Run of Show` rows (`18:00 Cocktail Hour`, `19:00 Couple's Entrance`, `21:30 Cake Cutting`) now sit cleanly on a single line with zero label wrapping. Matches `Setup.png` hierarchy.
- **Studio (`Studio-round2.png`):** `TransitionInspector` now fits completely inside the inspector column with zero horizontal clipping (`Technique: Echo Out`, `Length: 8 bars`, `Lane: Vol Out`, `Add Point`, `Preview`, `Lock Transition`, `Reset to Original Plan`). Remaining polish for Round 3: add leading inset on timeline clips that have an incoming overlap so clip titles clear the crossfade curve.
- **Mix (`Mix-round2.png`):** Renders the full 3-column stage (`Now Playing`, `0:46 until mix` ring, `Echo Out 8 bars`, crossfade curve, `Key 8A → 9A`, `Tempo 124 → 126`, `Up Next`), upcoming moment chip (`Family Dance Medley · in 1:34`), transport bar, `Mic`/`Skip To…`, and `Play Queue` with `Mixing in`. Closely matches `Mix.png`.
- **Queue (`Queue-round2.png`):** Album artwork and right `Play Queue` sidebar render cleanly; added stage mesh-gradient background in Round 3 so white title/artist text has proper contrast.
- **Library / Shopping / Settings / MacSkip:** Consistent with Round 1; native macOS tables and grouped forms match the reference structure.

## iHold
### Round 1 (Claude, `iHold-round1.png`, real playback reaching the hold point; reference left, built right)
Working: the music fades out at the hold point and waits, the banner shows, and the big red capsule appears.
Differences:
1. Banner: reference "Hold point" / "Before Family Dance Medley · waiting"; built "Family Dance Medley" / "Music paused · 0:00".
2. Subtitle: reference "Performance · plays exactly as cut"; built "Plays exactly as cut".
3. Line under the scrubber: reference "Music faded out as planned · talk, then tap Start"; built "Paused at 0:00 · fades back in over 2 s".
4. Button: reference "Start Medley" with a mic icon; built "Start Family Dance Medley" with a play icon. The prompt says "Start <moment>", and the prompt wins on conflicts, so the full name stays. The icon should be the mic.
5. The cover is dimmed in the built version (correct for Mic on; check whether the reference dims at a hold point: it doesn't).

### Round 3 — Final polish captures (`*-round3.png`)

- **Studio (`Studio-round3.png`):** All 3 polish items verified: (1) `TransitionInspector` fits cleanly inside the inspector column with zero clipping; (2) timeline clips at `2.4` pt/s with `42` pt leading inset on incoming-overlap clips keep every track title (`Golden Hour Bhangra`, `Dhol Diaries`, `Chogada Lights`, `Raas Rangeela`) clear of the crossfade curves; (3) dual `Canvas` waveform, bar numbers, block/moment bands, and `Up Next` sidebar match `Studio.png`.
- **Setup (`Setup-round3.png`):** Clean grouped `Form` (`New Party`, `The Event`, `Run of Show` single-line rows, `Genres` sliders). Matches `Setup.png`.
- **Mix / Queue / MacMic (`Mix-round3.png`, `Queue-round3.png`, `MacMic-round3.png`):** `DebugSnapshot.view(for:model:)` is now pure (no `@Observable` mutations during `body`; `openStage`, `play`, and `setMic(on: true)` run in `.task`), so all 11 screens capture reliably without hanging.
- **Library / Shopping / Settings / MacSkip / Import / MenuBar (`*-round3.png`):** All 11 Mac screens captured across 3 rounds.
- **Follow-up items for files outside agent edit scope (`EncoreMacApp.swift`, `StageView.swift`, `StudioEditor.swift`):**
  - `EncoreMacApp.swift`: Give the `Party Checklist` button in `PartyDetailView` explicit `.buttonStyle(.glass)` so its label has full contrast in dark mode.
  - `StageView.swift`: Ensure `StageView` sets `.preferredColorScheme(.dark)` on the full-bleed stage canvas so white text over `MeshGradient` always has high contrast even when the Mac is in Light Mode.

## Mac — three modes (Claude; captures from the real window with the live engine via scripts/snapshot-mac.sh)
Limits of the in-process capture: it records the window content only (no toolbar, so the centred Tonight · Now Playing · Studio switcher, the Mic button and Undo/Redo/Re-render aren't in the image), and Liquid Glass, vibrant text inside glass and the sidebar material render blank or flat. Layout, spacing, sizes and copy can be judged; glass can't.

### Tonight (no reference PNG: built from the written description)
Round 1: the Night shelf included the Family Dance Medley moment as a "0 songs" block; the Garba Set moment showed 6:00 PM. Fixed in round 2 (`Tonight-round2.png`): main blocks only, the Garba Set is at 6:04 PM, and the second moment diamond sits at 6:04.
In place: always dark with a pink/violet glow, the large Tonight title, the hero card (name, date, run time, songs, Pause, Open Now Playing), a timeline with block segments, moment diamonds and a playhead, The Night shelf with a Playing badge, the Moments shelf with Music waits, the floating mini player (Pause, Mic, Skip To), and "iPhone not connected" at the foot of the sidebar.

### Now Playing › Mix (`Mix-round3.png` vs `Mix.png`)
Round 1: the Play Queue started at the next song and the card read "8 bars". Round 2: the playing song is now first and highlighted, "Mixing in" is a white capsule on the next song, and the card reads "8 bars, on the next phrase". Round 3: the moment chip moved to the bottom, the decks are top-aligned, and the covers are 280 pt like the reference.
Remaining: the time values differ because the demo tracks are about 1 minute long (the reference shows 3:43).

### Studio (`Studio-round3.png` vs `Studio.png`)
Round 1: a dark inspector column squeezed Up Next into the middle. Round 2: the transition editor is a floating glass card (Style, Length, Tempo, Vocals, Preview, Edit Curves) under the lanes, the curve editor opens from Edit Curves, and Up Next sits on the right. Round 3: the card moved up to just under the lanes.
Remaining: the header transition chip has no countdown ("Echo Out · 8 bars · 0:42").
### iHold rounds 2–3 (Claude, `iHold-round2.png`, `iHold-round3.png`)
Fixed: "Hold point" / "Before Family Dance Medley · waiting" banner, "Performance · plays exactly as cut", "Music faded out as planned · talk, then tap Start", mic icon on the button, no dimming at a hold. Engine: the published clock now snaps to the hold point so the waiting moment is "now" (the 30 Hz throttle had left the outgoing song current).
Remaining: the subtitle truncated at Apple Music's title3 size; it now scales down to fit. "Start Family Dance Medley" vs "Start Medley": the prompt's "Start <moment>" wins.

### Now Playing › Queue (`Queue-round1..3.png` vs `Queue.png`)
Round 1: light background and an opaque split-view sidebar. Rounds 2–3: the cover-colour mesh background, dark appearance, no transition lines in the rows (like the reference), and the Play Queue is a floating glass panel with 12 pt margins like Mix.

### Now Playing › Mic on (`MacMic-round1..5.png` vs `MacMic.png`)
Fixed: the banner reads "Music paused at <time> · <timer>"; the Mic and Skip To row stays, with the red "Resume Music  M" capsule below; the decks and transition card dim while the mic is on.

### Now Playing › Skip To (`MacSkip-round1..3.png` vs `MacSkip.png`)
The harness now composites the attached sheet (sheets are separate windows). The sheet shows the title, search, songs with their auto-chosen style, the three timings (On the Next Bar / Right Now / At the End of This Phrase, each with its technique), the "Afterwards the mix carries on…" footer, and Cancel / Skip. It matches the reference structure.

## iConnect (Claude, `iConnect-round2.png`)
Round 1: Find Your Mac and Party Network (shown when not connected) pushed Mixes on This iPhone off-screen. Round 2: the order now matches the reference (card, footer, Mixes on This iPhone, Import from Files…, Sync with Mac Now); Find Your Mac and Party Network follow, and only while not connected. Headers keep the system's title case (the prompt allows ALL-CAPS only where Apple uses them).

## iMic / iMicMini (Claude, `iMic-round1.png`, `iMicMini-round1.png`, live Mic on during playback)
iMic matches: banner, dimmed cover, "Paused at … · fades back in over 2 s", red "Resume Music" capsule. Fixed: the banner case is now "Mic on". iMicMini: added the subtitle "Mic on · music paused · 0:02"; the red Mic button is there.

## iHome round 4 notes
Search sits inside the tab bar and "+" sits above the large title. Both are how this iOS lays out a native `Tab(role: .search)` with a bottom accessory and a large-title toolbar item, so they're left native.

## iLock
The Live Activity's Lock Screen view can't be captured automatically (the simulator can't be locked from the command line). The view exists in Apps/Widgets (EncoreWidgetsBundle).

### Setup (`Setup-round1..2.png` vs `Setup.png`)
Round 1: one long grouped form. Round 2 (agy code, Claude build and capture): two columns of cards (The Event with a 2×2 field grid, Genres with sliders and Add Genre, Announcements | Your Songs, Must-Play Moments, Rules), the "New Party" title and subtitle, Cancel / Plan My Party, and the pastel background. Matches the reference layout.

### Settings (`Settings-round1..2.png` vs `Settings.png`)
Round 2: tabs General / Audio / Mixing / Clean Rules / Computers (the tab bar is in the toolbar, outside the capture). The Audio tab's three groups match the reference row for row.

### Shopping List (`Shopping-round1..4.png` vs `Shopping.png`)
Round 1: a plain table. Round 2: rows grouped by block, the column set, status capsules, the Missing / In Folder / All switcher and Copy List. Rounds 3–4: the shared pastel background in dark appearance so the title and subtitle show. Stars are orange in code (the capture washes out vibrant colour).
