You're testing Encore, an AI party DJ app with a Mac app and an iPhone companion, using computer use on this Mac. Another Claude session (the builder) wrote the apps and will fix what you find. Your job is to TEST and REPORT: don't change any code or files except the report.

## Where things are
- Project folder: ~/Development/DJ APP
- Mac app (debug build): ~/Development/DJ APP/build/dd/Build/Products/Debug/Encore.app. Open it only with Terminal: `cd ~/Development/DJ\ APP && scripts/run-mac.sh build/dd -- -autoplay`. The script closes any older copy first, so there's only ever one Encore window.
- iPhone app: already installed on Zakir's iPhone 15, with the demo party "Cousin's Party". Reach the phone through the iPhone Mirroring app on this Mac. Lock the phone first.
- Reference designs to compare against (open them in Preview): ~/Development/DJ APP/design/reference/ (Mac: Mix.png, Queue.png, MacMic.png, MacSkip.png, Studio.png, Setup.png, Shopping.png, Settings.png, MenuBar.png; iPhone: iHome, iMoments, iNowPlaying, iNP2–iNP4, iT1–iT4, iLyrics, iQueue, iSkip, iHold, iMic, iMicMini, iConnect, iLock).
- What was already checked automatically: ~/Development/DJ APP/design/final/COMPARISON.md. Automated captures couldn't show Liquid Glass, toolbars, sheets or the iPhone Lock Screen, so look at those closely.

## Rules
- Don't quit, force-quit or restart any app except Encore, and close Encore only through `scripts/run-mac.sh`. Droppy, Herdr and the other open apps must stay open.
- Never type passwords, passcodes or Apple ID details. If something needs one, stop that step and write it down.
- Never open Wallet, banking, Passwords, Messages or Mail on the phone.
- If a step needs the person (unlocking, a permission prompt), note it and move on.

## Test the Mac app
1. Run the Terminal command above. Music should start playing from Cousin's Party.
2. The toolbar should have a centred Tonight · Now Playing · Studio switcher. Try clicking each mode, and ⌘1, ⌘2, ⌘3.
3. **Tonight:** always dark with a pink/violet glow; the floating glass sidebar (Search; Tonight, The Night, Moments; All Songs, Shopping List, Needs Review, Import; Parties; iPhone status); the hero card with Pause, Open Now Playing and a timeline (block segments, moment diamonds, playhead); The Night shelf with a "Playing" badge; the Moments shelf with "Music waits"; the floating glass mini player (Pause, Mic, Skip To); the Mic button at the top right. Click every sidebar item and every button.
4. **Now Playing:** the Mix / Lyrics / Queue switcher; the transition card (countdown ring, style, crossfade curves, key and tempo); the glass transport; the Play Queue panel with "Mixing in". Press M (Mic on: red "Resume Music" capsule and a banner with the time), then M again. Press ⌘→ for the Skip To sheet: search, choose a song and timing, Skip, then Cancel on a second one. Compare each with Mix.png, Queue.png, MacMic.png and MacSkip.png.
5. **Studio:** the header with the transition chip countdown, dual waveforms, A/B lanes, and the floating Transition card (Style, Length, Tempo, Vocals, Preview, Edit Curves). Change a style, press Undo and Redo, try Re-render, Edit Curves (drag a point) and Preview (it should ask you to pause the party first). Try the Mix menu: Check Every Transition, Change Transition Style, Lock, Swap With Next, Reset to Original Plan.
6. **Other windows and menus:** File › New Party Brief (compare with Setup.png); the Shopping List in the sidebar (Shopping.png); Settings with ⌘, (all five tabs, Settings.png); the menu bar mini player (MenuBar.png); Help › Party Night Guide and Format Spec; the File, Mix, Playback and View menus.
7. Look closely at Liquid Glass: it should only be on controls (toolbar, transport, mini player, cards and buttons), never glass inside glass. Every button needs a visible pressed state.

## Test the iPhone app (through iPhone Mirroring)
1. Open iPhone Mirroring, then open Encore on the phone.
2. Go through every tab: Home, Library, Moments, Mac, Search (search for a song and tap the result to get the skip sheet).
3. **Home:** the Tonight card's Play button (should play and open Now Playing), "+" (Files should open; cancel it), the shelves.
4. **Mini player:** tap it (opens Now Playing), Play/Pause, Mic (turns red with "Mic on · music paused"), Mic again.
5. **Now Playing:** the Mic and Resume Music; Play/Pause (the symbol should animate); Skip; the ••• menu (Skip To, Lyrics, Mic, Connect to Mac); Lyrics; **AirPlay** (the system output picker must appear; close it); Queue (swipe a row → Skip Here → the skip sheet with three timings → Skip); drag the volume bar.
6. **A live mix:** about 45 s into a song, the mini player shows "Up Next in 0:xx", unfolds at 15 s, then shows the mixing card with bar segments. On Now Playing, the covers step back diagonally with a glass card counting down bars. Compare with iNP2–iNP4 and iT1–iT3.
7. **Moments:** the cue sheet; at a hold point (Family Dance Medley) the music waits and the button reads "Start Family Dance Medley"; tapping a moment opens Now Playing.
8. **Mac tab:** switch to "Remote for Mac". It should find the Mac by itself. Get the pairing code from Terminal: `defaults read app.encore.mac keychain.mac-pairing-code`. Type it in, and check that the keyboard's **Done** button and swiping the list down both hide the keyboard. Confirm "Connected" with the Mac's name. Then press Mic and Skip on the phone and check that the Mac follows. Try "Sync with Mac Now". Switch back to "Play on iPhone".
9. Lock the phone while music plays on the iPhone, and check the Lock Screen Live Activity and the Mic button there (compare with iLock.png).
10. Note any button with no pressed state or animation, and anything that does nothing.

## Report
Write ~/Development/DJ APP/design/final/DESKTOP_TEST.md with:
- a table of every control and screen tested: Mac/iPhone · screen · control · PASS / FAIL / BLOCKED · what happened;
- every difference from the reference PNGs (layout, spacing, colour, text);
- every bug, with exact steps to reproduce;
- screenshots saved in ~/Development/DJ APP/design/final/desktop/ and named in the table.

Then reply with a short summary: what works, what's broken, and what was blocked.
