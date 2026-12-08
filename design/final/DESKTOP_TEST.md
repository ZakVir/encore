# Encore desktop test, 2026-12-07 (computer use)

Build: `31eb664`, Mac debug build from 21:55. iPhone: Zakir's iPhone 15 through iPhone Mirroring. Screenshots are in `desktop/`.

**Limits**
- Audio was never judged by ear.
- iPhone Mirroring took no scroll or row-swipe gestures from the tester, and it can't show the Lock Screen.
- Zakir was using the Mac during part of the iPhone run.
- Studio tests edited `~/Music/Encore/Mixes/Cousin's Party.encore`. `manifest.json` was copied back afterwards; the app's new `.backups/` entries remain.

## Bugs, most serious first

1. **Mac Studio: every saved edit opens the import sheet.** Studio → change Style (or Undo, Redo, drag a curve point, Lock, Swap). A "Cousin's Party · 100% · Ready to open" sheet covers the window each time. `mac-10`
2. **Mac Studio: toolbar items appear twice.** ⌘3. There are two Undo/Redo pairs and two Re-render buttons, icon-only, with different enabled states. `mac-09`
3. **Mac Studio: Re-render does nothing.** Press either button, playing or paused. No progress, no new files, still "Re-render 4 Changes" (it read 4 before any edit).
4. **Mac Studio: Reset to Original Plan does nothing.** Set transition 1 (originally Echo Out) to Blend, select Saffron Skies, Mix → Reset to Original Plan. It stays Blend in the manifest.
5. **Mac Studio: Swap With Next does nothing** to the order, with or without a clip selected. On the first press the Echo Out + Lock just set on transition 1 also reverted to Blend, unlocked.
6. **Mac: Skip To can't skip during a moment.** While Family Dance Medley is current, press ⌘→ and pick a song. Skip stays disabled and the timing subtitles are missing. It works on an ordinary song. `mac-05` vs `mac-06`
7. **iPhone Search tab has no search field.** Open Search (tap the tab twice, type). Only a fixed list of songs shows and typing does nothing, although the code has `.searchable` (`EncoreiOSApp.swift:558`). `ios-14`
8. **Mac: skips rewrite the queue and the night.** Skip a few times, then open Now Playing → Queue. It shows "10 tracks" for a 6-song party, numbered from 0, with repeats and cut-off durations, and the current medley is missing. The Mix view's queue disagrees. Tonight's run time grows from 5 to 9 min and block times move. `mac-08`, `mac-11`
9. **Mac Mix and Queue views show placeholder art**, the same vinyl and orange disc for every song, not the package covers. Tonight, Lyrics and the iPhone show the real ones. `mac-02`
10. **Mac mic timer is frozen.** Press M and wait 10 s. The banner still says "· 0:01". `mac-03`
11. **Mac hold point looks like Mic on.** Let the mix reach the medley with Now Playing open. It says "Mic on · Music paused at 0:00" and "Resume Music". The mini player and iPhone correctly say "Start Family Dance Medley". `mac-04`
12. **Mac countdown disagrees with the mix marker.** At 0:48 of Saffron Skies the card read "13s left until mix" while the amber marker (about 0:46) had passed. The countdown appears to target the end of the track.
13. **iPhone got stuck at the end of the medley** (state found when mirroring connected; not reproduced after relaunch). Start showed 0:00 paused with "Next: Saffron Skies"; Play jumped to 1:02 / −0:00 and stayed. Skip (two songs, including Right Now) did nothing, and tapping either moment did nothing. Only relaunching Encore cleared it. `ios-02`, `ios-06`
14. **iPhone Remote mode shows the wrong upcoming songs.** During Golden Hour it said "Next: Dil Nachda" (the Mac's next was the medley). During the medley, Playing Next began with Saffron Skies, already played. The stuck state showed the same. `ios-03`
15. **iPhone Remote at a hold point** says "Mic on · music paused", not the hold state.
16. **iPhone Moments: tapping a moment does not open Now Playing** (seen only in the stuck state; recheck).
17. **Mac controls with no visible response:** iPhone Remote toolbar button, File → Validate Mix, Playback → Play Backup Mix (the package's `backup/` is empty and no error shows), clicking a Night card or a Moment card on Tonight.
18. **Mac Settings → Audio shows hard-coded devices.** "PA mixer · USB Audio" is not connected and `Desktop/FULL_BACKUP_MIX.mp3` does not exist (`EncoreSettingsView.swift:16-20, 92-99`).
19. **Mac sidebar Search only filters All Songs.** On Tonight, typing does nothing.
20. **Help windows show raw Markdown**, and the guide refers to "Library" and "Open Stage". `mac-15`
21. **Live Activities stack up.** After relaunching Encore on the phone, the Mac menu bar showed two Encore "Mix" activities. Before that, a red mic timer had counted for 18 min with nothing on mic.
22. **Smaller:** "1 tracks" in the Mac queue; Library says "6 songs · 0:05" instead of "5 min"; Lock saves but nothing shows it and the menu stays "Lock"; Studio's header calls the selected clip "Now Playing" and has no countdown; the curve sheet's note still mentions echo out after choosing Blend; Needs Review says nothing while the import sheet lists an explicit-lyrics warning.

**Unconfirmed:** once, in Play on iPhone, the medley was found playing without the tester pressing Start. A later run held correctly, and it may have been a manual tap.

## Controls and screens

| Where | Screen · control | Result | What happened | Shot |
|---|---|---|---|---|
| Mac | Launch with `-autoplay` | PASS | One instance, music starts | mac-01 |
| Mac | Mode switcher, ⌘1 ⌘2 ⌘3 | PASS | All switch | |
| Mac | Tonight layout, dark glow, shelves, Playing badge, Music waits | PASS | | mac-01 |
| Mac | Hero Play/Pause, mini player Play and Skip To, toolbar Mic | PASS | Skip To also moves to Now Playing | |
| Mac | Sidebar: Tonight, The Night, Moments, All Songs, Shopping List, Needs Review, Import, party; hide/show | PASS | | |
| Mac | Import → Choose File | PASS | Opens; cancelled | |
| Mac | Sidebar Search | FAIL | Bug 19 | |
| Mac | Night and Moment cards | FAIL | Bug 17 | |
| Mac | Mix view, card, transport | FAIL | Bugs 9, 12 | mac-02 |
| Mac | Lyrics | PASS | Active line follows; see differences | mac-07 |
| Mac | Queue view | FAIL | Bugs 8, 9 | mac-08 |
| Mac | M on/off, Resume Music | FAIL | Toggles correctly; timer frozen (10) | mac-03 |
| Mac | Hold point | FAIL | Bug 11 | mac-04 |
| Mac | Skip To search, timing, Skip, Cancel (song) | PASS | | mac-06 |
| Mac | Skip To during a moment | FAIL | Bug 6 | mac-05 |
| Mac | Studio waveforms, lanes, clip select | PASS | | mac-09 |
| Mac | Style, Undo, Redo, drag a curve point | PASS | Each also triggers bug 1 | mac-10 |
| Mac | Preview while playing | PASS | Asks to pause the party | |
| Mac | Re-render | FAIL | Bug 3 | mac-12 |
| Mac | Mix: Check Every Transition, Change Style, Lock | PASS | "All 4 … valid" | |
| Mac | Mix: Swap With Next, Reset | FAIL | Bugs 4, 5 | |
| Mac | New Party Brief, Add Genre, Cancel | PASS | | mac-14 |
| Mac | Shopping List filters | PASS | Copy List not pressed | mac-13 |
| Mac | Settings ⌘, five tabs | PASS | Audio tab values: bug 18 | |
| Mac | Menu bar player: Play, Mic, Resume, Skip To | PASS | | mac-16 |
| Mac | Help: Guide, Format Spec | FAIL | Bug 20 | mac-15 |
| Mac | View → Enter/Exit Full Screen | PASS | ⌃⌘F did not enter it in one try | |
| Mac | Validate Mix, Play Backup Mix, iPhone Remote button | FAIL | Bug 17 | |
| Mac | Pressed states: hero Play, toolbar Mic, mini Play | PASS | Other buttons not checked | |
| iPhone | Home, Tonight card Play/Pause | PASS | Plays and opens Now Playing | ios-04 |
| iPhone | "+" | PASS | Files opens; closed | ios-08 |
| iPhone | Shelf scrolling | BLOCKED | No scroll through Mirroring | |
| iPhone | Library | PASS | Format bug (22); tapping the party shows nothing more | ios-17 |
| iPhone | Moments cue sheet | PASS | | ios-07 |
| iPhone | Tap a moment | FAIL | Bug 16 | |
| iPhone | Search tab | FAIL | Bug 7 | ios-14 |
| iPhone | Search result → skip sheet → Skip | PASS | Three timings | ios-15 |
| iPhone | Mini player tap, Play, Mic on/off | PASS | "Mic on · music paused" | |
| iPhone | Now Playing Mic, Resume, Play/Pause | PASS | Symbol animation not judged | ios-18 |
| iPhone | Skip button | PASS | Opens Queue | |
| iPhone | ••• menu | PASS | Four items; only Skip To tapped. Pink text is hard to read | ios-05 |
| iPhone | Lyrics | PASS | Demo songs share the same lyric text | |
| iPhone | AirPlay | PASS | System picker appears; closed | |
| iPhone | Queue row tap → sheet → Skip | PASS | Except bug 13 | |
| iPhone | Queue row swipe → Skip Here | BLOCKED | Gesture didn't register through Mirroring | |
| iPhone | Volume bar drag | PASS | | |
| iPhone | Live mix, mini player: countdown, unfold, bars, settle | PASS | | ios-11 to 13 |
| iPhone | Live mix, Now Playing (iNP2–iNP4) | NOT TESTED | Cut for time | |
| iPhone | Hold point and Start | PASS | After relaunch; see bug 13 | ios-01, ios-16 |
| iPhone | Remote for Mac finds Mac, "Connected" + name | PASS | Code was already saved | ios-09 |
| iPhone | Pairing field, keyboard Done | PASS | Done floats over the Search tab. First-time pairing not tested | ios-10 |
| iPhone | Swipe list down to hide keyboard | BLOCKED | Gesture limit | |
| iPhone | Remote Mic and Skip drive the Mac | PASS | | |
| iPhone | Sync with Mac Now | UNVERIFIED | No visible feedback | |
| iPhone | Back to Play on iPhone | PASS | | |
| iPhone | Lock Screen Live Activity and its Mic | BLOCKED | Needs a person with the phone | |
| iPhone | Pressed states | BLOCKED | Not observable through Mirroring | |

## Differences from the references

Song counts, durations, dates and times differ everywhere because of the short demo party; they are not listed.

**Mac**
- **Mix** (`Mix.png`): Mic and Skip To are solid pink, not clear glass; placeholder art; the countdown switches to "13s left" near the end (reference `0:42`); the current queue row is light, not a dark pill; extra moment chip at the bottom; transport Mic has no glass circle.
- **Mic on** (`MacMic.png`): Resume Music is a rounded rectangle, not a capsule, and sits lower and centred; the transport shows Play (reference Pause).
- **Queue** (`Queue.png`): no trash button; row dividers; numbering from 0; no dark current pill.
- **Skip To** (`MacSkip.png`): Cancel is as prominent (pink) as Skip; timing titles are title case.
- **Lyrics** (`Main.png`): dark bars left and right where the background doesn't fill; no scrubber capsule, volume or "…"; no album in the subtitle; Mic is system blue.
- **Studio** (`Studio.png`): the Transition card has **no glass background**, and its pink picker text is nearly unreadable; no countdown in the chip; Re-render has no label or amber dot; extra toolbar items (bug 2).
- **Shopping** (`Shopping.png`): BPM ranges instead of single values; Copy List is icon-only; opens on All (reference Missing); extra Mic button.
- **New Party** (`Setup.png`): smaller window with Announcements cut off until scrolled; date is `2026-12-20`; Guests text truncated; no "Paste one song per line…"; Plan My Party is system blue.
- **Settings** (`Settings.png`): layout matches; switches instead of checkboxes; pink pickers.
- **Menu bar** (`MenuBar.png`): blue progress bar and Mic button; no countdown in the player or menu bar; Mic-on subtitle truncates.
- **Menus**: Mix lacks "Plan Set Again" and "Suggest Songs…"; "Lock" / "Swap With Next" (reference "Lock Transition" / "Swap With Next Song"); File lacks Open Recent; Export has only Backup Mix and .encorez; View has stray Show Tab Bar / Show All Tabs.
- **Tonight**: sidebar icons and selection are system blue against the pink accent.

**iPhone**
- **Home / tab bar**: Search is inside the tab bar, not a separate circle; "+" sits above the title (both already noted in `COMPARISON.md`).
- **Hold** (`iHold.png`): matches apart from "Start Family Dance Medley", cover art and background colour.
- **Skip sheet** (`iSkip.png`): title-case timings; shorter subtitles; none at all while a moment is current.
- **Moments** (`iMoments.png`): "Later Tonight" is a small grey header; no Done state.
- **Mac tab** (`iConnect.png`): "Encore is ready"; selected segment is grey, not white.
- **Mini player unfolded** (`iT2.png`): matches.

## Liquid Glass
Toolbar, transport, transition card on Mix, mini players and sheets render as glass, and no glass-inside-glass was seen. The exceptions are the missing Studio card and the solid pink buttons where the references show glass.
