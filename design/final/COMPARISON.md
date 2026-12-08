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
