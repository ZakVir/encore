# Encore build to-do

The spec is `design-src/prompts/1-encore-app-builder-prompt.md`; the references are in `design-src/screens/` and `design/reference/`. Comparison log: `design/final/COMPARISON.md`. Deviations: `docs/apple/DEVIATIONS.md`.
Legend: [x] done · [~] partly done · [ ] not started. agy agents write code only; Claude builds, launches (one instance, `scripts/run-mac.sh`, `scripts/snapshot-mac.sh`), tests and compares.

## M0 Foundation: [x]
## M1 The `.encore` format: [x] (models, validator, schema + spec, CLI, demo, zip, diff; 38 tests)

## M2 Audio core
- [x] Offline MixRenderer + `encore render` (backup mix)
- [x] Live PlaybackEngine: 4 synced decks, peak limiter, Mic fades, hold points, live Emergency Skip re-flow, cue/resume
- [x] Time-stretch for tempo plans during the overlap (AVAudioUnitTimePitch); ramp-back still instant (documented)
- [x] Skip: outgoing switches to its instrumental stem (30 ms equal-power crossfade)
- [x] `encore preview --transition`, `render --only-dirty`

## M3 / M4 Mac
- [x] Three modes (Tonight, Now Playing, Studio), centred switcher, Cmd-1/2/3, Encore pink tint
- [x] Auto-import (folder watching) with toast
- [x] Now Playing: Mix / Lyrics / Queue, transition card, Play Queue, Mic on, Skip To sheet
- [x] Studio: header, dual waveforms, A/B lanes, floating transition card, curve editor, undo/redo, re-render, write-back, hot-swap
- [x] New Party brief, Shopping List, Settings, Party Checklist, Help windows
- [x] Menu bar: File, Mix, Playback, View, Help; MenuBarExtra player
- [x] Import / Validate sheet shown automatically when a new or updated mix arrives

## M5 / M6 iPhone
- [x] Tabs, mini player accessory, Now Playing, Lyrics, Queue, Moments, Search, skip sheet, Mac tab
- [x] Signature mix animation (Now Playing + mini player phases) on the audio clock, real cover art
- [x] Play on iPhone and Remote for Mac modes (PhoneModel)

## M7 Mac ↔ iPhone: [x]
Bonjour + fixed port 52100, Connect by IP, pairing code, TLS-PSK, framed JSON protocol, clock sync, shared Mic (desired state), remote skip, resumable file sync. Verified end to end.

## M8: [x]
- [x] Live Activity / Dynamic Island / Lock Screen with Mic, Control Center mic control, Next-moment widget, Lock Screen Now Playing
- [x] Liquid Glass app icon in both targets
- [x] Quick Look preview + thumbnail extensions (built and embedded)
- [x] `.encore` document icon (EncoreDocument.icns)

## M9 Polish: [~]
- [x] Screen comparison rounds (see COMPARISON.md): iHome, iMoments, iNowPlaying, iLyrics, iQueue, iSkip, iHold, iMic, iMicMini, iConnect, iNP2–iNP4, iT1–iT3; Mac Tonight, Mix, Queue, MacMic, MacSkip, Studio, Setup, Settings, Shopping
- [ ] Glass can't be verified in automated Mac captures (no Screen Recording permission); needs a visual pass by eye
- [ ] iLock (simulator can't be locked from the command line)
- [x] Corrupt-file and network-drop tests (RobustnessTests); unplugged output: engine restarts at the same point (AVAudioEngineConfigurationChange), exercised by `encore soak`
- [~] Soak: `encore soak` (full mix with mic, skip, holds, output change); a 4-hour run = `--loops 40`
- [x] Accessibility: REVIEW.md audit; Reduce Motion respected in the Mac Stage animations and the iPhone mix animation
- [x] `docs/apple/REVIEW.md` audit; all 5 Must-fix items fixed
- [~] Release builds pass for Mac and iOS device; signing with a team ID (for TestFlight / device install) needs your Apple developer account

## Handoff (C6): [~]
- [x] `Format/MIX_FORMAT_SPEC.md`, `HANDOFF_PROMPT.md` drafts
- [x] HANDOFF_PROMPT.md updated (render, preview, tempo plans)

## Desktop test fixes (Dec 7, overnight)
All 22 bugs in design/final/DESKTOP_TEST.md addressed. Verified in the iOS Simulator: end-of-night rewind (13), Search field (7), Library "6 songs · 5 min", moment tap opens Now Playing (16). Verified by Mac snapshots: one Studio toolbar, queue with moments/real art, "until mix" caption. Not verified live (no GUI access overnight): Studio Re-render/Reset/Swap clicks, Validate/Backup alerts, Mac hold-point banner, Remote mode on the phone, Live Activity cleanup.
Demo song set removed from the Mac library, demo-out/ and the Simulator (moved to Trash); Install Demo Mix buttons removed. The copy installed on the iPhone 15 is still there: delete it from the phone's Library.
