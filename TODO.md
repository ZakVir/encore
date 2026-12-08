# Encore build to-do

The spec is `design-src/prompts/1-encore-app-builder-prompt.md`; the references are in `design-src/screens/` and `design/reference/`. Comparison log: `design/final/COMPARISON.md`. Deviations: `docs/apple/DEVIATIONS.md`.
Legend: [x] done · [~] partly done · [ ] not started. agy agents write code only; Claude builds, launches (one instance, `scripts/run-mac.sh`, `scripts/snapshot-mac.sh`), tests and compares.

## M0 Foundation: [x]
## M1 The `.encore` format: [x] (models, validator, schema + spec, CLI, demo, zip, diff; 38 tests)

## M2 Audio core
- [x] Offline MixRenderer + `encore render` (backup mix)
- [x] Live PlaybackEngine: 4 synced decks, peak limiter, Mic fades, hold points, live Emergency Skip re-flow, cue/resume
- [ ] High-quality time-stretch for tempo plans (documented deviation)
- [ ] Skip: switch the outgoing track to its instrumental stem (documented deviation)
- [ ] `encore preview --transition`, `render --only-dirty`

## M3 / M4 Mac
- [x] Three modes (Tonight, Now Playing, Studio), centred switcher, Cmd-1/2/3, Encore pink tint
- [x] Auto-import (folder watching) with toast
- [x] Now Playing: Mix / Lyrics / Queue, transition card, Play Queue, Mic on, Skip To sheet
- [x] Studio: header, dual waveforms, A/B lanes, floating transition card, curve editor, undo/redo, re-render, write-back, hot-swap
- [x] New Party brief, Shopping List, Settings, Party Checklist, Help windows
- [x] Menu bar: File, Mix, Playback, View, Help; MenuBarExtra player
- [~] Import / Validate sheet built; not yet shown automatically when a file arrives

## M5 / M6 iPhone
- [x] Tabs, mini player accessory, Now Playing, Lyrics, Queue, Moments, Search, skip sheet, Mac tab
- [x] Signature mix animation (Now Playing + mini player phases) on the audio clock, real cover art
- [x] Play on iPhone and Remote for Mac modes (PhoneModel)

## M7 Mac ↔ iPhone: [x]
Bonjour + fixed port 52100, Connect by IP, pairing code, TLS-PSK, framed JSON protocol, clock sync, shared Mic (desired state), remote skip, resumable file sync. Verified end to end.

## M8: [~]
- [x] Live Activity / Dynamic Island / Lock Screen with Mic, Control Center mic control, Next-moment widget, Lock Screen Now Playing
- [x] Liquid Glass app icon in both targets
- [ ] Quick Look preview + thumbnail extensions (assigned earlier; not in the build yet)
- [ ] `.encore` document icon

## M9 Polish: [~]
- [x] Screen comparison rounds (see COMPARISON.md): iHome, iMoments, iNowPlaying, iLyrics, iQueue, iSkip, iHold, iMic, iMicMini, iConnect, iNP2–iNP4, iT1–iT3; Mac Tonight, Mix, Queue, MacMic, MacSkip, Studio, Setup, Settings, Shopping
- [ ] Glass can't be verified in automated Mac captures (no Screen Recording permission); needs a visual pass by eye
- [ ] iLock (simulator can't be locked from the command line)
- [ ] Soak test, network-drop test, corrupt-file test, unplugged-output test, accessibility audit
- [ ] `docs/apple/REVIEW.md` audit against Apple's docs
- [ ] TestFlight archive / device install

## Handoff (C6): [~]
- [x] `Format/MIX_FORMAT_SPEC.md`, `HANDOFF_PROMPT.md` drafts
- [ ] Final pass after the remaining M2 items
