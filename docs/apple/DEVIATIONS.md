# Deviations from the build prompt

This file lists every place the build differs from `design-src/prompts/1-encore-app-builder-prompt.md`, why, and what would close the gap.

## Audio
| Spec | What's built | Why / next step |
|---|---|---|
| Native renderer uses `AVAudioEngine` manual (offline) rendering (A4) | `MixRenderer` renders offline in pure Swift DSP: equal-power volume curves, a one-pole bass split for the bass swap, a high-pass on the incoming track, a BPM-synced echo with a low-pass, moments verbatim, and a soft limiter at −1 dBFS | It's deterministic and unit-testable, and it runs the same on Mac, iPhone and in the CLI. Next step: move filters to `AVAudioUnitEQ` in manual rendering if the sound quality needs it. |
| High-quality time-stretch in transitions, tempo ramps (A4, B5) | `tempo_plan` is applied with `AVAudioUnitTimePitch` (offline manual rendering) for the transition overlap: the incoming track plays at `to_bpm` / its own BPM, then returns to its natural tempo instantly after the overlap | `ramp_back_bars` and the curve shape aren't applied yet (no gradual ramp back). Next step: render the ramp-back as a short sequence of rate steps. |
| Limiter ceiling −1 dBTP | −1 dBFS sample-peak limiter (offline) and Apple's PeakLimiter AU (live) | True-peak needs oversampling. Next step: 4× oversampled peak detection in the offline limiter. |
| Mic fades are sample-accurate volume ramps after the limiter (B4) | 120 Hz equal-power ramp on the mic mixer's volume, after the limiter. Pausing freezes every player at the same sample. | `AVAudioMixerNode` volume can't be scheduled per sample. At 120 Hz the steps are inaudible on music. Next step: an `AVAudioSourceNode` gain stage if zipper noise is ever heard. |
| Skip outgoing → instrumental stem when vocals overlap (B5) | Implemented in the live engine: at the skip start the outgoing song switches to its instrumental stem (30 ms hand-over, then the stem fades out over the transition). Falls back to fading the full mix if the stem isn’t ready in time or no deck is free | None. |
| Skip incoming tempo-matched, then ramped back (B5) | The incoming track enters at its natural tempo in the live engine; the plan carries `incoming_rate`. The offline renderer already stretches manifest tempo plans | The live engine and the ramp-back come with the next time-stretch step. |

## Format
| Spec | What's built | Why |
|---|---|---|
| `.encorez` = the package zipped (A1) | ZIP with *stored* (uncompressed) entries, written and read by `ZipArchive` (no dependencies, works on iOS) | Audio inside is already compressed (FLAC/M4A), so deflate gains little. Archives with compressed entries are rejected with a clear error. |
| Version migrations | `Migrations.migrate` is in place, with only version 1 so far | No version 2 exists yet. |

## Apps
| Spec | What's built | Why / next step |
|---|---|---|
| FSEvents auto-import (A5) | `FolderWatcher`: kqueue/DispatchSource directory and manifest watching, debounced | It works on macOS and iOS with one code path. FSEvents is macOS-only. |
| SwiftData index (A5) | The library is rescanned from disk (fast for dozens of parties) | Next step: a SwiftData cache once libraries get large. |
| Pairing code stored in the Keychain (C4) | iPhone: Keychain. Mac: `UserDefaults` | Ad-hoc signed development builds change identity on every build, so the login keychain asks for the password on each launch. Next step: the data-protection keychain once the Mac app is signed with a team ID. |
| TLS-protected live channel (C4) | TCP with length-prefixed JSON and a pairing-code check. TLS-PSK is in progress. | See TODO.md › M7. |
| `tabViewBottomAccessory(isEnabled:)` on iOS 26.0 | The deployment target is iOS 26.1 | The API needs 26.1. |
| Mac screen comparisons via XCUITest screenshots (M9) | An in-app snapshot harness (`-snapshot <Screen> -out <png>`) that draws the window with `cacheDisplay` | It needs no Screen Recording permission. Liquid Glass may render flat in these captures. |
