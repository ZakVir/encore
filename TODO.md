# Encore build to-do

The spec is `design-src/prompts/1-encore-app-builder-prompt.md`; the references are in `design-src/screens/` and `design/reference/`.
Legend: [x] done · [~] in progress · [ ] not started. `agy` = delegated to an Antigravity agent (t17/t18/t19), then reviewed and built by Claude.

## M0 — Foundation
- [x] Git repo, folder layout, design references copied to `design/reference/`
- [x] EncoreKit Swift package + `encore` CLI target
- [x] Xcode project (xcodegen `project.yml`) with EncoreMac + EncoreiOS targets, `.encore`/`.encorez` document types, Liquid Glass AppIcon.icon
- [x] SwiftLint / SwiftFormat config (agy)
- [x] `scripts/test.sh`, `scripts/install-cli.sh` (agy)
- [x] Apple docs notes in `docs/apple/` (agy)

## M1 — The `.encore` format
- [x] Codable models, atomic save + rolling backups, migrations
- [x] Validator with numbered plain-English errors
- [x] `.encorez` pack/unpack, manifest diff, schedule/summary
- [x] CLI: validate, info, schema, new, pack, unpack, skipplan, skiptest, demo
- [x] JSON Schema + `Format/MIX_FORMAT_SPEC.md` (agy, checked against the demo: 0 errors)
- [x] Demo mix "Cousin's Party" (6 tracks, stems, hold point, performance, garba block)
- [x] Unit tests (27 passing)
- [x] `HANDOFF_PROMPT.md` draft (agy) — finalise after M2–M9

## M2 — Audio core
- [~] Offline MixRenderer (blends, bass swap, echo out, moments exactly as cut, limiter) + `encore render` → backup mix
- [~] Mic fade (equal-power, no clicks) + MicState
- [ ] High-quality time-stretch for tempo plans (AVAudioUnitTimePitch, offline manual rendering)
- [ ] Live engine: AVAudioEngine player nodes, gapless segments, preload 3 ahead, master chain, device selection
- [ ] Emergency Skip live engine + 500-skip audio fuzz test (clicks, peaks, silence, beat alignment, loudness)
- [ ] Backup fallback, IOPMAssertion keep-awake
- [ ] `encore preview --transition`, `render --only-dirty`

## M3 — Mac: Library, auto-import, Stage
- [~] Library sidebar + party detail (basic)
- [ ] FSEvents auto-import of Mixes/ and Inbox/, import toast, Import/Validate sheet with "Needs Your Eye" + Copy Errors
- [ ] Stage: Mix / Lyrics / Queue views, transition card, transport capsule, Mic button, Skip Here + skip picker, moments chips
- [ ] Dynamic colour from album art, full screen

## M4 — Mac: Studio and the rest
- [ ] Studio: dual waveform, timeline lanes, transition popover, inspector curve editor, Lock/Reset, drag reorder, undo/redo, re-render + hot-swap, write-back
- [~] New Party brief + Copy Mixing Prompt (agy: PartyBrief.swift, NewPartyBriefView.swift — review + wire up)
- [~] Shopping List (basic table)
- [~] Settings (Mic tab only) — add General, Audio, Clean Rules, Library folders
- [~] Party Checklist sheet (agy — review + wire up)
- [ ] Full menu bar commands (File / Mix / Playback / View / Help)
- [~] MenuBarExtra mini player (agy view — review + wire up)

## M5 — iPhone shell
- [~] TabView (Home, Library, Moments, Mac, Search), minimize on scroll
- [ ] Mini player as tabViewBottomAccessory, Now Playing zoom sheet, Lyrics, Queue
- [~] Skip sheet (agy: SkipSheet.swift — review + wire up)
- [ ] Play on iPhone mode against the demo file

## M6 — Signature mix animation
- [ ] MixTransitionView (KeyframeAnimator), bar segments locked to the audio clock, mini-player unfold, Reduce Motion version, Previews

## M7 — Mac ↔ iPhone connection
- [ ] Bonjour `_encore._tcp`, pairing code + Keychain, TLS live channel, protocol in EncoreKit, clock sync, remote Mic/Skip, file sync, network check, Connect by IP

## M8 — Live Activity, widgets, icon
- [ ] Live Activity / Dynamic Island / Lock Screen with Mic, Control Center control, Next-moment widget
- [ ] Verify icon renders with ictool; `.encore` document icon

## M9 — Polish and hardening
- [ ] Re-read Apple docs, audit every screen, log results in `docs/apple/REVIEW.md`
- [ ] **Screen-by-screen comparison with the references (repeat until every screen matches in layout AND behaviour):**
  for each screen, capture the built app (XCUITest screenshots into `design/final/`), put it next to
  `design-src/screens/<platform>/<Screen>.png` + its `.html`, list every difference (layout, spacing, copy,
  colours, components, behaviour), fix, re-capture. At least 3 critique-and-fix rounds; don't stop until it matches.
  - Mac: [ ] Library [ ] Setup (New Party) [ ] Shopping [ ] Import [ ] Main [ ] Mix [ ] Queue [ ] Studio [ ] Settings [ ] MenuBar [ ] MacMic [ ] MacSkip [ ] AppIcon
  - iPhone: [~] iHome (3 rounds, see design/final/COMPARISON.md) [ ] iConnect [ ] iMoments [ ] iHold [ ] iNowPlaying [ ] iNP2 [ ] iNP3 [ ] iNP4 [ ] iT1 [ ] iT2 [ ] iT3 [ ] iT4 [ ] iLyrics [ ] iQueue [ ] iSkip [ ] iMic [ ] iMicMini [ ] iLock
- [ ] Soak test (4 h), network-drop test, corrupt-file test, unplugged-output test, accessibility audit (Reduce Transparency / Motion, Increase Contrast)
- [ ] TestFlight-ready archive or a direct device install

## Handoff (C6)
- [ ] Final `Format/MIX_FORMAT_SPEC.md` + `HANDOFF_PROMPT.md`, shown in Help › Format Spec and the Copy Mixing Prompt button

## Notes
- Taking screenshots needs Screen Recording permission for the terminal (System Settings › Privacy & Security › Screen Recording) or XCUITest screenshots.
