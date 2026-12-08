# Encore AI DJ Handoff Prompt

Use this brief to produce a valid `.encore` mix package that **Encore** (macOS + iOS) imports, validates, renders, and plays automatically.

- **JSON Schema:** `Format/encore.schema.json` (also printable via `encore schema`)
- **Full Format Spec:** `Format/MIX_FORMAT_SPEC.md`
- **Worked Demo:** run `encore demo` to generate a complete, passing reference package (`Cousin's Party.encore`)
- **Save Location:** save the finished `.encore` package to **`~/Music/Encore/Mixes/<Party Name>.encore`** so the Mac app auto-imports it within seconds.

---

## 1. Package Folder Layout

A `.encore` file is a macOS document package (directory). **Every path in `manifest.json` MUST be relative to the package root** (no leading `/`, no `..`).

```text
<Party Name>.encore/
  manifest.json                                           # Required — single source of truth
  brief.json                                              # Optional — source party brief
  tracks/<id>.flac                                        # Required — loudness-matched audio
  stems/<id>/{vocals,drums,bass,other,instrumental}.flac  # Optional — instrumental strongly recommended
  analysis/<id>.json                                      # Optional — detailed analysis
  lyrics/<id>.json                                        # Optional — timed lyrics + profanity spans
  waveforms/<id>.json                                     # Optional — ~100 peaks/s + 3-band values
  art/<id>.jpg                                            # Optional — album art
  segments/<seg>.flac                                     # Optional — pre-rendered gapless cache
  previews/<transition>.m4a                               # Optional — 40 s transition previews
  backup/full_mix.m4a                                     # Optional — emergency continuous mix
  reports/qc.json, reports/notes.md                       # Optional — QC report & DJ notes
  thumbnail.png                                           # Optional — Finder / Quick Look thumbnail
```

---

## 2. Audio & Loudness Targets

- **Integrated loudness:** **`-9 LUFS`** (`render.loudness_target_lufs: -9`)
- **True peak ceiling:** **`-1 dBTP`** (`render.true_peak_ceiling_dbtp: -1`)
- **Sample rate:** **`44100` Hz** (`render.sample_rate: 44100`)

---

## 3. Required vs. Optional `manifest.json` Fields

All JSON keys are `snake_case`. Enums use exact raw values. Dates are ISO 8601 (`date-time`).

- **Root (`Manifest`) — all required:** `format` (`"encore"`), `version` (`1`), `created_by`, `created_at`, `event`, `tracks` (object keyed by track `id`), `timeline`, `transitions`, `moments`, `hold_points`, `rules`, `recommendations`, `render`.
- **`CreatedBy`:** required `tool`; optional `model`, `tool_version`.
- **`Event`:** required `name`, `date` (`yyyy-MM-dd`), `timezone` (IANA), `run_of_show`; optional `venue`, `start_time` (`HH:mm`).
- **`Track`:** required `id`, `title`, `artist`, `duration`, `bpm`, `bpm_confidence`, `key`, `camelot`, `energy` (`1`–`10`), `genre`, `language`, `clean_status` (`CLEAN`|`SUSPECT`|`EXPLICIT`), `user_added`, `must_play`, `file`, `cue_points`, `beatgrid`, `phrases`, `vocal_activity`, `entry_cues`; optional `album`, `loudness_lufs`, `stems`, `analysis`, `lyrics`, `waveform`, `art`.
- **`Block`:** required `id`, `name`, `kind` (`main`|`moment`), `planned_start`, `entries`, `transition_ids`; optional `energy_target`, `moment_id` (required when `kind == "moment"`).
- **`BlockEntry`:** required `track_id`; optional `play_from`, `play_to`.
- **`Transition`:** required `id`, `from`, `to`, `technique`, `out_bar`, `in_bar`, `length_bars`, `automation`, `stems`, `reason`, `qc`, `locked`, `dirty`; optional `tempo_plan`, `segment_id`.
- **`Moment`:** required `id`, `name`, `kind`, `block_id`, `hold_before`, `audio`, `rules`, `cue_sheet`, `performers`; optional `tempo_plan`, `notes`.
- **`HoldPoint`:** required `id`, `after_track_id`, `label`, `fade_out_seconds`; optional `at_bar`, `moment_id`.
- **`Rules`:** all required — `user_picks_always_allowed`, `additions_must_be_clean`, `lyric_blur`, `no_same_artist_back_to_back`, `max_stretch_percent`.
- **`Recommendation`:** required `id`, `title`, `artist`, `version`, `why`, `star`, `status` (`in_folder`|`missing`); optional `bpm_low`, `bpm_high`, `block_id`.
- **`RenderInfo`:** all required — `loudness_target_lufs`, `true_peak_ceiling_dbtp`, `sample_rate`, `valid_segments`, `segment_chain`.

---

## 4. Mandatory Emergency Skip Data (Every Referenced Track)

Encore's live Emergency Skip engine builds real-time transitions from any bar of any song to any target song. Every track in the timeline or moments MUST include:

1. **`beatgrid`:** strictly ascending `beats` and `downbeats` (seconds, within track duration) and `beats_per_bar` (usually `4`). Bar 1 = `downbeats[0]`.
2. **`phrases`:** 8/16-bar phrase boundaries (`start_bar`, `bars`, `label`) so skips and transitions never land mid-phrase.
3. **`vocal_activity`:** one value per bar (`0` = no vocals … `1` = lead vocal), from the vocal stem.
4. **`entry_cues`:** **3 to 5 ranked landing points** (`rank: 1..5`, best first), each with `bar`, `time`, `label`, and `vocal_free`. Every `entry_cue.time` MUST match `beatgrid.downbeats[bar - 1]` within `0.02 s` and SHOULD sit on a phrase start.
5. **`stems.instrumental`:** package-relative path to the vocal-free stem so the engine can drop outgoing vocals instantly during a skip.

---

## 5. Moments, Dances & Hold Points

- **Performances (`kind: "performance"`):** set `rules.no_transitions_inside: true`, `rules.hard_start: true`, and point `audio[]` to a pre-cut file (`file: "segments/m-name.flac"`) or exact `track_id` + `in`/`out` seconds. Plays **exactly as cut** with nothing mixed into it.
- **Group dances (`kind: "group_dance"`):** e.g. garba/raas/bhangra; may include a `tempo_plan` (e.g. `118 -> 124 BPM`, `curve: "linear"`).
- **Hold points (`hold_points[]` + `moment.hold_before: true`):** specify `after_track_id`, optional `at_bar` (omit for track end/mix-out), `label` (e.g. `"Before Family Dance Medley"`), optional `moment_id`, and `fade_out_seconds` (`0.5`–`10` s). Music fades out and pauses until one tap starts the moment.

---

## 6. `encore` CLI Commands

Run these before handing off a `.encore` package:

```bash
encore validate "<file.encore>" [--json]     # Must exit 0 with zero errors
encore info "<file.encore>" [--json]         # Inspect event, blocks, moments, runtime
encore skiptest "<file.encore>" [--count 500] # Stress-test Emergency Skip plans
encore schema                                # Print the manifest JSON Schema
encore new --brief brief.json out.encore     # Create an empty skeleton from a brief
encore pack "<file.encore>" [out.encorez]    # Zip for AirDrop / sharing
encore unpack "<file.encorez>" [dir]         # Unzip a shared mix
encore render "<file.encore>" [--only-dirty] # Render backup/full_mix.m4a with the app's renderer
encore preview "<file.encore>" --transition <id>  # 40 s preview of one transition → previews/<id>.m4a
encore skipplan "<file.encore>" --from <id> --at <s> --to <id> [--timing next_bar]  # One skip plan
encore demo [out.encore]                     # Generate the reference demo mix
```

> The app renders anything you don't pre-render. `tempo_plan` is applied during the overlap (the incoming track is time-stretched to `to_bpm` with Apple's time-pitch, then returns to its natural tempo when the overlap ends; `ramp_back_bars` is not used yet). Pre-rendered `segments/` are preferred when they're listed in `render.valid_segments`.

---

## 7. Top 10 Validation Errors & How to Avoid Them

| # | Code | Meaning | How to Avoid |
|---|---|---|---|
| 1 | `E205_PHRASE_BOUNDARY` | Transition `out_bar` or `in_bar` is not a phrase start. | Set `out_bar` and `in_bar` to exact `phrases[].start_bar` values. |
| 2 | `E140_ENTRY_CUES` | Track has fewer than 3 or more than 5 `entry_cues`. | Provide 3–5 ranked entry cues for every referenced track. |
| 3 | `E142_ENTRY_CUE_GRID` | `entry_cues[i].time` differs from `beatgrid.downbeats[bar - 1]` by > 0.02 s. | Compute `time` directly from `beatgrid.downbeats[bar - 1]`. |
| 4 | `E104_MISSING_FILE` | A referenced audio/stem/analysis/art/lyrics file does not exist in the package. | Verify every path in `tracks.*` and `moments.*.audio` exists on disk. |
| 5 | `E150_CLEAN_RULE` | AI-added track (`user_added: false`) is `SUSPECT` or `EXPLICIT` when `rules.additions_must_be_clean` is `true`. | Only add `CLEAN` tracks; reserve explicit tracks for `user_added: true`. |
| 6 | `E309_MISSING_TRANSITION` | Consecutive tracks in a `main` block have no matching transition in `transitions[]`. | Ensure every adjacent `(from, to)` pair in each `main` block has a transition. |
| 7 | `E220_STRETCH` | `tempo_plan` stretches incoming track beyond `rules.max_stretch_percent` (default 6%). | Keep `abs(to_bpm - track.bpm) / track.bpm * 100 <= max_stretch_percent`, or use `echo_out`/`cut`. |
| 8 | `E106_RELATIVE_PATH` | A file path starts with `/` or contains `..`. | Always use clean package-relative paths like `tracks/id.flac`. |
| 9 | `E111_BEATGRID_ORDER` | `beatgrid.beats` or `beatgrid.downbeats` is not strictly ascending. | Sort and deduplicate beat timestamps so every value is strictly greater than the previous. |
| 10 | `E406_PERFORMANCE_RULE` | A `performance` moment has `rules.no_transitions_inside: false`. | Always set `rules.no_transitions_inside: true` on `kind: "performance"` moments. |
