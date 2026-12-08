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
