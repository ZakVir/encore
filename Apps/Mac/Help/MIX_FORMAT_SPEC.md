# Encore Mix Format Specification (`.encore` v2)

This document specifies the `.encore` document package format and `manifest.json` schema (`https://encore.app/schema/v2/manifest.json`). Version 2 adds **song sets** (section 4); version 1 files still open and play exactly as before.

---

## 1. Container & UTI

- **`.encore` package:** A macOS **document package** (a directory presented by Finder as a single file) with extension `.encore`.
  - **Exported UTI:** `app.encore.mix`
  - **Conforms to:** `com.apple.package`, `public.composite-content`
- **`.encorez` archive:** The exact same `.encore` package zipped into a single archive file for sharing or AirDrop. Both macOS and iOS apps open `.encore` and `.encorez`; importing a `.encorez` unpacks it into the library.
- **Relative paths:** Every path referenced inside `manifest.json` MUST be relative to the package root so a `.encore` package remains valid when moved, copied, synced, or AirDropped.

### Package Folder Layout

```text
Party Name.encore/
  manifest.json                                 # Single source of truth (JSON, snake_case)
  brief.json                                    # Party brief used to generate the mix
  tracks/<id>.flac                              # Loudness-matched audio for every track
  stems/<id>/{vocals,drums,bass,other}.flac     # Optional separated stems (plus instrumental)
  analysis/<id>.json                            # Beats, downbeats, bars, phrases, key, energy, vocals
  lyrics/<id>.json                              # Timed lines/words + profanity spans
  waveforms/<id>.json                           # ~100 peaks/s + 3-band values for fast drawing
  art/<id>.jpg                                  # Album art (or generated placeholder)
  segments/<seg>.flac                           # Optional pre-rendered gapless audio cache (rebuildable)
  previews/<transition>.m4a                     # Optional 40 s transition previews
  backup/full_mix.m4a                           # Emergency continuous mix of the main path
  reports/qc.json                               # Quality-check results
  reports/notes.md                              # DJ notes
  thumbnail.png                                 # Finder / Quick Look thumbnail
```

---

## 2. `manifest.json` Conventions

- **Field naming:** All JSON keys use exact `snake_case` matching `EncoreKit`'s `CodingKeys`.
- **Optionality:** Non-optional Swift properties are required in JSON; optional properties may be omitted.
- **Dates:** ISO 8601 strings (`date-time`, e.g. `2026-06-14T19:00:00Z`). Local dates use `yyyy-MM-dd`; local clock times use `HH:mm`.
- **Enums:** Serialised as their exact raw string values (e.g. `quick_blend`, `CLEAN`, `s_curve`).
- **Forward compatibility:** Top-level `additionalProperties: true` allows future extensions without breaking existing readers.

---

## 3. Manifest Object Reference

### `Manifest` (Root)

| Name | Type | Required | Meaning |
|---|---|---|---|
| `format` | `string` (`"encore"`) | Yes | Format identifier; always `"encore"`. |
| `version` | `integer` (`1`–`2`) | Yes | Schema version (currently `2`). |
| `created_by` | `CreatedBy` | Yes | Authoring tool and model metadata. |
| `created_at` | `string` (ISO 8601) | Yes | Creation timestamp. |
| `event` | `Event` | Yes | Event details and run of show. |
| `tracks` | `object<string, Track>` | Yes | Map of tracks keyed by track `id`. |
| `timeline` | `Block[]` | v1 only | Ordered blocks forming the main path of the night. Present in a v1 file *instead of* `sets`; it loads as one set, "Main". |
| `sets` | `MixSet[]` | v2 only | The event's mixes in run-of-show order (see section 4). Present *instead of* `timeline`. Exactly one of `timeline` or `sets` is required. |
| `default_set_order` | `string[]` | No | Set ids in the order the night moves through them (omit = the order of `sets`). |
| `start_set_id` | `string` | No | The set the night starts with (omit = the first set in order). |
| `transitions` | `Transition[]` | Yes | Planned transitions between tracks. |
| `moments` | `Moment[]` | Yes | Special dances, performances, and ceremonies. |
| `hold_points` | `HoldPoint[]` | Yes | Planned fade-and-pause points. |
| `rules` | `Rules` | Yes | Clean policy, lyric blur, artist spacing, and max time-stretch. |
| `recommendations` | `Recommendation[]` | Yes | Shopping list of recommended tracks. |
| `render` | `RenderInfo` | Yes | Loudness targets, sample rate, and pre-rendered segment cache state. |

### `CreatedBy`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `tool` | `string` | Yes | Name of the authoring tool. |
| `model` | `string` | No | AI model identifier used during mixing. |
| `tool_version` | `string` | No | Version of the authoring tool. |

### `Event`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `name` | `string` | Yes | Event display name. |
| `date` | `string` | Yes | ISO date (`yyyy-MM-dd`). |
| `timezone` | `string` | Yes | IANA timezone identifier (e.g. `America/Chicago`). |
| `venue` | `string` | No | Venue name. |
| `start_time` | `string` | No | Local start time of the mix (`HH:mm`). |
| `run_of_show` | `RunOfShowItem[]` | Yes | Ordered event schedule items. |

### `RunOfShowItem`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `time` | `string` | Yes | Local time (`HH:mm`). |
| `label` | `string` | Yes | Description of the scheduled item. |

### `Rules`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `user_picks_always_allowed` | `boolean` | Yes | Songs the user picked are always kept, even if explicit. |
| `additions_must_be_clean` | `boolean` | Yes | Anything the AI DJ adds must have `clean_status: "CLEAN"`. |
| `lyric_blur` | `boolean` | Yes | Blur profanity spans in the on-screen lyrics view. |
| `no_same_artist_back_to_back` | `boolean` | Yes | Prevent two consecutive tracks by the same artist. |
| `max_stretch_percent` | `number` | Yes | Maximum allowed tempo time-stretch percentage (default `6`). |

### `Recommendation`

`status` enum: `in_folder` | `missing`.

| Name | Type | Required | Meaning |
|---|---|---|---|
| `id` | `string` | Yes | Unique recommendation id. |
| `title` | `string` | Yes | Track title. |
| `artist` | `string` | Yes | Track artist. |
| `version` | `string` | Yes | Exact version to get (e.g. `"Clean / Radio Edit"`). |
| `bpm_low` | `number` | No | Lower bound of target BPM range. |
| `bpm_high` | `number` | No | Upper bound of target BPM range. |
| `why` | `string` | Yes | Reason this track fits the mix. |
| `star` | `boolean` | Yes | High-priority star flag. |
| `status` | `RecommendationStatus` | Yes | `in_folder` or `missing`. |
| `block_id` | `string` | No | Target block id where the track fits. |

### `RenderInfo`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `loudness_target_lufs` | `number` | Yes | Target integrated loudness in LUFS (default `-9`). |
| `true_peak_ceiling_dbtp` | `number` | Yes | True peak limiter ceiling in dBTP (default `-1`). |
| `sample_rate` | `integer` | Yes | Output sample rate in Hz (default `44100`). |
| `valid_segments` | `string[]` | Yes | Segment ids under `segments/` matching the current manifest; others are dirty. |
| `segment_chain` | `Segment[]` | Yes | Ordered segment chain for gapless playback of the main path. |

### `Segment`

`kind` enum: `body` | `transition` | `moment`.

| Name | Type | Required | Meaning |
|---|---|---|---|
| `id` | `string` | Yes | Unique segment id. |
| `kind` | `SegmentKind` | Yes | `body`, `transition`, or `moment`. |
| `file` | `string` | Yes | Package-relative path (e.g. `segments/<id>.flac`). |
| `mix_start` | `number` | Yes | Start of this segment on the mix timeline, in seconds. |
| `duration` | `number` | Yes | Segment duration in seconds. |
| `source` | `string` | Yes | Track, transition, or moment id rendered by this segment. |

### `Track`

`clean_status` enum: `CLEAN` | `SUSPECT` | `EXPLICIT`.

| Name | Type | Required | Meaning |
|---|---|---|---|
| `id` | `string` | Yes | Unique track id (matches its key in `manifest.tracks`). |
| `title` | `string` | Yes | Track title. |
| `artist` | `string` | Yes | Track artist. |
| `album` | `string` | No | Album name. |
| `duration` | `number` | Yes | Track duration in seconds. |
| `bpm` | `number` | Yes | Tempo in beats per minute. |
| `bpm_confidence` | `number` | Yes | Confidence score for the analysed BPM. |
| `key` | `string` | Yes | Musical key (e.g. `"A minor"`). |
| `camelot` | `string` | Yes | Camelot code (e.g. `"8A"`). |
| `energy` | `integer` (1–10) | Yes | Energy rating from 1 to 10. |
| `genre` | `string` | Yes | Primary genre. |
| `language` | `string` | Yes | Language code (e.g. `"en"`). |
| `clean_status` | `CleanStatus` | Yes | `CLEAN`, `SUSPECT`, or `EXPLICIT`. |
| `user_added` | `boolean` | Yes | True if user-supplied/requested. |
| `must_play` | `boolean` | Yes | True if must-play. |
| `loudness_lufs` | `number` | No | Integrated loudness of `file` in LUFS. |
| `file` | `string` | Yes | Package-relative path to track audio (`tracks/<id>.flac`). |
| `stems` | `Stems` | No | Package-relative paths to separated stems. |
| `analysis` | `string` | No | Package-relative path to `analysis/<id>.json`. |
| `lyrics` | `string` | No | Package-relative path to `lyrics/<id>.json`. |
| `waveform` | `string` | No | Package-relative path to `waveforms/<id>.json`. |
| `art` | `string` | No | Package-relative path to `art/<id>.jpg`. |
| `cue_points` | `CuePoint[]` | Yes | Named cue points (`mix_in`, `mix_out`, `drop`, `vocal_start`, `hook`, …). |
| `beatgrid` | `Beatgrid` | Yes | Beat and downbeat timestamps. |
| `phrases` | `Phrase[]` | Yes | Musical phrase boundaries and section labels. |
| `vocal_activity` | `number[]` (0–1) | Yes | One value per bar (`0` = no vocals, `1` = lead vocal). |
| `entry_cues` | `EntryCue[]` | Yes | 3–5 ranked landing points for Emergency Skip, best first. |

### `Stems`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `vocals` | `string` | No | Package-relative path to vocals stem. |
| `drums` | `string` | No | Package-relative path to drums stem. |
| `bass` | `string` | No | Package-relative path to bass stem. |
| `other` | `string` | No | Package-relative path to other instruments stem. |
| `instrumental` | `string` | No | Everything except vocals; enables instant vocal drop during Emergency Skip. |

### `CuePoint`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `name` | `string` | Yes | Cue name (`mix_in`, `mix_out`, `drop`, `vocal_start`, `hook`, …). |
| `time` | `number` | Yes | Timestamp in seconds. |
| `bar` | `integer` | No | 1-based bar number. |

### `Beatgrid`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `beats` | `number[]` | Yes | Every beat timestamp in seconds, ascending. |
| `downbeats` | `number[]` | Yes | Every downbeat (bar start) in seconds, ascending. Bar 1 = `downbeats[0]`. |
| `beats_per_bar` | `integer` | Yes | Beats per bar (typically `4`). |

### `Phrase`

`label` enum: `intro` | `verse` | `pre_chorus` | `chorus` | `drop` | `breakdown` | `build` | `bridge` | `outro` | `instrumental`.

| Name | Type | Required | Meaning |
|---|---|---|---|
| `start_bar` | `integer` | Yes | 1-based bar where the phrase starts. |
| `bars` | `integer` | Yes | Length of the phrase in bars. |
| `label` | `PhraseLabel` | Yes | Section label. |

### `EntryCue`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `rank` | `integer` | Yes | Priority rank (`1` = best). |
| `bar` | `integer` | Yes | 1-based bar where the entry cue starts. |
| `time` | `number` | Yes | Timestamp in seconds. |
| `label` | `string` | Yes | Human-readable label (e.g. `"intro"`, `"first hook"`, `"drop"`). |
| `vocal_free` | `boolean` | Yes | True if this entry point starts without lead vocals. |

### `Block`

`kind` enum: `main` | `moment`.

| Name | Type | Required | Meaning |
|---|---|---|---|
| `id` | `string` | Yes | Unique block id. |
| `name` | `string` | Yes | Display name of the block. |
| `kind` | `BlockKind` | Yes | `main` or `moment`. |
| `planned_start` | `number` | Yes | Planned start in seconds from the start of the mix. |
| `energy_target` | `integer` (1–10) | No | Target energy for the block. |
| `entries` | `BlockEntry[]` | Yes | Ordered track entries in this block. |
| `transition_ids` | `string[]` | Yes | Transition ids between consecutive entries (`entries.count - 1`), plus optionally the outgoing transition into the next block last. |
| `moment_id` | `string` | No | Set when `kind == "moment"`. |

### `BlockEntry`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `track_id` | `string` | Yes | Key in `manifest.tracks`. |
| `play_from` | `number` | No | Seconds into the track where playback starts (omit = mix-in / start). |
| `play_to` | `number` | No | Seconds into the track where playback stops (omit = mix-out / end). |

### `Transition`

`technique` enum: `blend` | `quick_blend` | `cut` | `echo_out` | `filter_sweep` | `vocal_drop` | `acapella_tease` | `backspin` | `brake` | `bridge_edit` | `fade`.

`automation` keys (`AutomationLane` enum): `vol_out`, `vol_in`, `low_out`, `low_in`, `mid`, `high`, `hp_in`, `lp_out`, `fx_send`, `echo_feedback`. Each key maps to an array of `CurvePoint` (`{ "t": 0..1, "v": 0..1 }`).

| Name | Type | Required | Meaning |
|---|---|---|---|
| `id` | `string` | Yes | Unique transition id. |
| `from` | `string` | Yes | Outgoing track id. |
| `to` | `string` | Yes | Incoming track id. |
| `technique` | `Technique` | Yes | Transition technique. |
| `out_bar` | `integer` | Yes | 1-based bar in outgoing track where the transition starts. |
| `in_bar` | `integer` | Yes | 1-based bar in incoming track that aligns with `out_bar`. |
| `length_bars` | `integer` | Yes | Transition length in bars. |
| `tempo_plan` | `TempoPlan` | No | Tempo-matching and ramp-back plan. |
| `automation` | `object<AutomationLane, CurvePoint[]>` | Yes | Normalised automation curves over `0..1` transition time. |
| `stems` | `StemChoice` | Yes | Stem source for outgoing and incoming tracks. |
| `reason` | `string` | Yes | Explanation of why this transition was chosen. |
| `qc` | `QCResult` | Yes | Quality-check status and notes. |
| `locked` | `boolean` | Yes | Prevents automatic re-planning/overwriting. |
| `segment_id` | `string` | No | Pre-rendered segment id. |
| `dirty` | `boolean` | Yes | True if the transition needs re-rendering. |

### `CurvePoint`, `TempoPlan`, `StemChoice`, `QCResult`

- **`CurvePoint`:** `t` (`number`, 0–1, required), `v` (`number`, 0–1, required).
- **`TempoPlan`:** `from_bpm` (`number`, req), `to_bpm` (`number`, req), `curve` (`none` | `linear` | `s_curve`, req), `ramp_back_bars` (`integer`, req — bars after the outgoing track is gone over which the incoming track returns to its natural tempo).
- **`StemChoice`:** `outgoing` (`full` | `instrumental` | `acapella`, req), `incoming` (`full` | `instrumental` | `acapella`, req).
- **`QCResult`:** `status` (`PASS` | `WARN` | `FAIL` | `UNCHECKED`, req), `notes` (`string[]`, req).

### `Moment`

`kind` enum: `performance` | `group_dance` | `couple_dance` | `entrance` | `ceremony` | `announcement` | `slow_song`.

| Name | Type | Required | Meaning |
|---|---|---|---|
| `id` | `string` | Yes | Unique moment id. |
| `name` | `string` | Yes | Display name. |
| `kind` | `MomentKind` | Yes | Moment category. |
| `block_id` | `string` | Yes | Block holding this moment on the timeline. |
| `hold_before` | `boolean` | Yes | When true, music fades out and pauses before the moment (a hold point). |
| `audio` | `MomentAudio[]` | Yes | Ordered audio regions or pre-cut performance files. |
| `rules` | `MomentRules` | Yes | Playback rules (`no_transitions_inside`, `hard_start`, etc.). |
| `tempo_plan` | `TempoPlan` | No | Optional tempo progression (e.g. accelerating garba group dance). |
| `cue_sheet` | `CueSheetLine[]` | Yes | Timed cue sheet lines for whoever runs the night. |
| `performers` | `string[]` | Yes | Performer/participant names. |
| `notes` | `string` | No | Additional notes. |

### `MomentAudio`, `MomentRules`, `CueSheetLine`

- **`MomentAudio`:** `track_id` (`string`, opt), `file` (`string`, opt — package-relative path to a pre-cut file), `in` (`number`, req, seconds), `out` (`number`, req, seconds).
- **`MomentRules`:** `no_transitions_inside` (`boolean`, req), `hard_start` (`boolean`, req), `pre_roll_seconds` (`number`, req), `countdown` (`boolean`, req), `fade_out_seconds` (`number`, req), `after` (`string`, opt — track id or note).
- **`CueSheetLine`:** `time` (`number`, req — seconds from moment start), `text` (`string`, req).

### `HoldPoint`

| Name | Type | Required | Meaning |
|---|---|---|---|
| `id` | `string` | Yes | Unique hold point id. |
| `after_track_id` | `string` | Yes | Track id after (or during) which the hold occurs. |
| `at_bar` | `integer` | No | 1-based bar where the fade starts (omit = at track end / mix-out). |
| `label` | `string` | Yes | Display label (e.g. `"Before Couple Dance"`). |
| `moment_id` | `string` | No | Associated moment id. |
| `fade_out_seconds` | `number` | Yes | Fade-out duration in seconds. |

---

## 4. Sets (v2)

One `.encore` file is one event, and an event can hold several mixes: a dinner background loop, the dance party, a performance, cake cutting. Each is a **set**. `tracks`, `transitions`, `moments` and `hold_points` stay at the top level and are shared by every set. A set owns its own `timeline` of blocks and says how it starts, how it ends, how loud it plays, and how the night enters it.

A set's `hold_points` and `moments` lists say which of the shared hold points and moments belong to it. If `hold_points` is omitted, a hold point applies wherever its track plays in that set (the v1 behaviour).

### `MixSet`

`kind` enum: `background` | `dance` | `performance` | `ceremony` | `entrance` | `group_dance` | `slow` | `custom`.

| Name | Type | Required | Default | Meaning |
|---|---|---|---|---|
| `id` | `string` | Yes | | Unique set id. |
| `name` | `string` | Yes | | Display name (e.g. `"Dinner"`). |
| `kind` | `SetKind` | No | `custom` | What the set is for. A `performance` set plays exactly as cut: no transitions inside it. |
| `art` | `string` | No | | Package-relative cover art path. |
| `timeline` | `Block[]` | No | `[]` | Ordered blocks of this set. A set needs at least one song or moment block. |
| `hold_points` | `string[]` | No | any | Hold point ids that belong to this set. |
| `moments` | `string[]` | No | | Moment ids that belong to this set. |
| `start` | `SetStart` | No | `{ "mode": "manual" }` | How the set starts. |
| `end` | `SetEnd` | No | `{ "mode": "stop" }` | How the set ends. |
| `level_db` | `number` (−18…0) | No | `0` | Gain offset for the whole set, in dB. |
| `entry` | `SetEntry` | No | see below | How the night enters this set when the host starts it while something else is playing. |

### `SetStart`

`mode` enum: `manual` | `at_time` | `after_previous`.

| Name | Type | Required | Default | Meaning |
|---|---|---|---|---|
| `mode` | `SetStartMode` | No | `manual` | `manual`: when the host starts it. `at_time`: at a clock time. `after_previous`: right after the previous set ends. |
| `time` | `string` (`HH:mm`) | With `at_time` | | Local time on `event.date` in `event.timezone`. Not before `event.start_time`, and within 24 hours of it. |

### `SetEnd`

`mode` enum: `loop` | `next_set` | `stop` | `hold`.

| Name | Type | Required | Default | Meaning |
|---|---|---|---|---|
| `mode` | `SetEndMode` | No | `stop` | What happens when the set runs out. |
| `loop_transition_id` | `string` | With `loop` | | Transition from the set's last song back to a song in its first block. |
| `exit_transition_id` | `string` | No | | `next_set`: transition from the set's last song into the next set's first song. |
| `next_set_id` | `string` | No | next in order | The set that follows (`next_set`, `hold`, or `stop` into an `after_previous` set). |
| `fade_out_seconds` | `number` | No | `2` | Fade length for `stop` and `hold`. |

### `SetEntry`

`technique` enum: `echo_out` | `filter_sweep` | `fade` | `quick_blend` | `cut`. `timing` enum: `next_bar` | `phrase_end` | `now`.

| Name | Type | Required | Default | Meaning |
|---|---|---|---|---|
| `technique` | `Technique` | No | `quick_blend` | How the music changes into this set. |
| `timing` | `SetEntryTiming` | No | `next_bar` | When it happens. `now` means the next beat. |
| `length_bars` | `integer` (`>= 0`) | No | `2` | Transition length in bars (a `cut` is one beat). |
| `entry_cue_rank` | `integer` (`>= 1`) | No | `1` | Which entry cue of the set's first song to land on (`1` = best; if that rank is missing, the nearest lower one). |

### Order, start set, and v1 files

- **`default_set_order`** lists set ids in the order the night moves through them; sets it doesn't list follow in `sets` order. **`start_set_id`** picks the set the night begins with. Both are optional.
- A v1 file has a top-level `timeline` and no `sets`. It loads as one set: `id "main"`, `name "Main"`, kind `dance`, start `manual`, end `stop`, level `0`, default entry. A manifest with `version` 1 that still has just that one set is written back as v1 (top-level `timeline`, no `sets`), so a v1 file round-trips and plays exactly as before. New files are v2 and write `sets` with no top-level `timeline`.

### Playback

- **Start.** `manual` starts when the host taps. `at_time` shows a countdown in the last 60 seconds (with Cancel and +5 min) and changes sets at the next phrase end using the set's `entry`; a timed start missed by more than 15 minutes (the app wasn't playing) doesn't fire late. `after_previous` follows the previous set's end.
- **End.**
  - `loop`: the set repeats through `loop_transition_id`; the engine appends another pass when the last song nears its end.
  - `next_set`: the next set's blocks follow, and `exit_transition_id` (a normal from/to transition) overlaps them.
  - `hold`: the last song fades out over `fade_out_seconds` and the music waits. The Mic button reads "Start `<next set>`"; one tap starts it.
  - `stop`: the last song fades out and the night ends there, unless the next set starts `after_previous`, which then follows straight after the fade.
- **Changing sets.** Going to a set (the host picks it, a timed start fires, or Skip To a song in another set) is an Emergency Skip shaped by the target set's `entry`: its technique and length, quantised to `timing`, landing on `entry_cue_rank` of the set's first song. A performance moment as the first item fades out cleanly and plays from the top.
- **Level.** `level_db` is a gain stage after the decks and before the limiter. During an overlap between two sets the level moves across the overlap from the outgoing set's level to the incoming one; otherwise it is the sounding set's level. It never changes faster than 12 dB per second, so a cut between sets never jumps.
- **Mic, hold points and Emergency Skip** work inside every set unchanged. **Next Set** starts the held set, or goes to the next set in order on the next bar.

### Validator codes

Set codes are `E7xx` (errors) and `W7xx` (warnings); the `E5xx` codes belong to hold points. Set checks run only for `version >= 2` or a manifest with more than one set; a v1 file is validated exactly as before. Paths use `sets[i]…` and `sets[i].timeline[j]` when the manifest has sets.

| Code | Severity | Check |
|---|---|---|
| `E700_DUPLICATE_SET` | error | Two sets share an id. |
| `E701_EMPTY_SET` | error | A set has no songs and no moment blocks. |
| `E702_UNKNOWN_REFERENCE` | error | The set's `hold_points` or `moments`, or `loop_transition_id` / `exit_transition_id`, names something that doesn't exist. (A block's unknown `moment_id` or `transition_ids` entry is `E302_UNKNOWN_MOMENT` / `E307_UNKNOWN_TRANSITION`; block ids repeated across sets are `E300_DUPLICATE_ID`.) |
| `E703_LOOP` | error | `loop` without a `loop_transition_id`, or a transition that doesn't go from the set's last song to a song in its first block. |
| `E704_NEXT_SET` | error | `next_set` on the last set in order, with no `next_set_id`. |
| `E705_AT_TIME` | error | `at_time` without a `time`, an unparsable time, a time before `event.start_time`, or more than 24 hours after it. |
| `E706_LEVEL` | error | `level_db` outside −18…0. |
| `E707_ENTRY_TECHNIQUE` | error | `entry.technique` not allowed, `length_bars` below 0, or `entry_cue_rank` below 1. |
| `E708_PERFORMANCE_TRANSITIONS` | error | A `performance` set has a block with `transition_ids` or two songs. |
| `E709_UNKNOWN_SET` | error | An unknown set id in `default_set_order`, `start_set_id` or `end.next_set_id`. |
| `E710_EXIT_TRANSITION` | error | `exit_transition_id` doesn't go from this set's last song to the next set's first song. |
| `W711_BACKGROUND_SHORT` | warning | A `background` set that doesn't loop plays for less time than the gap before the next `at_time` set starts. |
| `W712_DUPLICATE_SET_NAME` | warning | Two sets have the same name. |
| `W713_UNREACHABLE` | warning | An `after_previous` set that is not the start set, and no set leads into it (a previous set that loops never leads anywhere). |

Existing checks stay set-aware: block order (`W301_ORDER`) is compared within each set, and a hold point (`E501_NOT_IN_TIMELINE`) may sit after a song in any set.

---

## 5. Musical & Playback Rules

### Transitions on Phrase Boundaries
- Every transition's `out_bar` and `in_bar` are 1-based indices into each track's `beatgrid.downbeats` (Bar 1 = `downbeats[0]`).
- Transitions MUST sit on musical phrase boundaries (`phrases[].start_bar`) so outgoing and incoming phrases align cleanly on downbeats without cutting mid-phrase.
- `length_bars` is typically a phrase multiple (e.g. 4, 8, or 16 bars).
- Pre-rendered segments in `render.segment_chain` must be continuous and gapless; any edited transition marks `dirty: true` and is omitted from `render.valid_segments` until re-rendered.

### Emergency Skip Data
Every track MUST carry complete skip data so the live engine can build a clean real-time transition from any point in any song to any target song:
- **`beatgrid`:** Ascending `beats` and `downbeats` in seconds plus `beats_per_bar`, used to quantise outgoing skips to the next beat, next downbeat, or next phrase start.
- **`phrases`:** 8/16-bar phrase boundaries with section labels (`intro`, `verse`, `chorus`, `drop`, `outro`, etc.) so skips never land mid-phrase.
- **`vocal_activity`:** Per-bar vocal energy (`0`–`1`) derived from the vocal stem; used to detect vocal clashes during live blends.
- **`entry_cues`:** 3–5 ranked landing points (best first), each with `bar`, `time`, `label`, and `vocal_free`. The engine prefers vocal-free phrase starts (intro/instrumental) or drops/hooks depending on energy.
- **`stems.instrumental`:** Instrumental stem path so the engine can instantly drop outgoing vocals if a skip occurs during a vocal bar.

### Moments & Hold Points
- **Moments** represent choreographed performances, group dances, couple dances, entrances, ceremonies, announcements, or slow songs.
  - When `rules.no_transitions_inside` is `true`, the performance audio plays **exactly as cut** with nothing mixed into it.
  - Group dances (e.g. garba/raas/bhangra) may specify a `tempo_plan` to accelerate across the set.
- **Hold Points** (and moments with `hold_before: true`) cause the engine to fade out smoothly over `fade_out_seconds` and pause at that exact spot, reusing the Mic-on paused state. The Mic button changes to **"Start `<moment>`"** (or the hold point label); one tap resumes/starts the moment and shifts all subsequent planned times automatically.

---

## Example manifest

Built from the demo mix (`encore demo`, `"Cousin's Party.encore/manifest.json"`), abridged to one track (`saffron-skies`), one transition (`tr-01`), both moments, and two recommendations (the other tracks and transitions it names are omitted). It has three sets: a dinner loop at −8 dB, the dance party that moves on with `next_set`, and cake cutting, which holds and then returns to the dance:

```json
{
  "format": "encore",
  "version": 2,
  "created_by": {
    "tool": "encore demo",
    "tool_version": "1.0"
  },
  "created_at": "2026-12-08T00:58:10Z",
  "event": {
    "name": "Cousin's Party",
    "date": "2026-12-20",
    "timezone": "America/Chicago",
    "venue": "Community Hall",
    "start_time": "18:00",
    "run_of_show": []
  },
  "tracks": {
    "saffron-skies": {
      "id": "saffron-skies",
      "title": "Saffron Skies",
      "artist": "Arjun Mehra",
      "album": "Encore Demo",
      "duration": 61.935,
      "bpm": 124,
      "bpm_confidence": 1,
      "key": "A minor",
      "camelot": "8A",
      "energy": 6,
      "genre": "Bollywood",
      "language": "hi",
      "clean_status": "CLEAN",
      "user_added": false,
      "must_play": false,
      "loudness_lufs": -15.1,
      "file": "tracks/saffron-skies.flac",
      "stems": {
        "vocals": "stems/saffron-skies/vocals.flac",
        "drums": "stems/saffron-skies/drums.flac",
        "bass": "stems/saffron-skies/bass.flac",
        "other": "stems/saffron-skies/other.flac",
        "instrumental": "stems/saffron-skies/instrumental.flac"
      },
      "analysis": "analysis/saffron-skies.json",
      "lyrics": "lyrics/saffron-skies.json",
      "waveform": "waveforms/saffron-skies.json",
      "art": "art/saffron-skies.jpg",
      "cue_points": [
        { "name": "mix_in", "time": 0, "bar": 1 },
        { "name": "vocal_start", "time": 15.484, "bar": 9 },
        { "name": "hook", "time": 30.968, "bar": 17 },
        { "name": "mix_out", "time": 46.452, "bar": 25 }
      ],
      "beatgrid": {
        "beats_per_bar": 4,
        "beats": [
          0, 0.484, 0.968, 1.452, 1.935, 2.419, 2.903, 3.387
          // ... truncated (first 8 of 128 beats shown)
        ],
        "downbeats": [
          0, 1.935, 3.871, 5.806, 7.742, 9.677, 11.613, 13.548
          // ... truncated (first 8 of 32 downbeats shown)
        ]
      },
      "phrases": [
        { "start_bar": 1, "bars": 8, "label": "intro" },
        { "start_bar": 9, "bars": 8, "label": "verse" },
        { "start_bar": 17, "bars": 8, "label": "chorus" },
        { "start_bar": 25, "bars": 8, "label": "outro" }
      ],
      "vocal_activity": [
        0, 0, 0, 0, 0, 0, 0, 0,
        1, 1, 1, 1, 1, 1, 1, 1,
        1, 1, 1, 1, 1, 1, 1, 1,
        0, 0, 0, 0, 0, 0, 0, 0
      ],
      "entry_cues": [
        { "rank": 1, "bar": 1, "time": 0, "label": "Intro", "vocal_free": true },
        { "rank": 2, "bar": 17, "time": 30.968, "label": "Hook", "vocal_free": false },
        { "rank": 3, "bar": 9, "time": 15.484, "label": "Verse", "vocal_free": false },
        { "rank": 4, "bar": 25, "time": 46.452, "label": "Outro", "vocal_free": true }
      ]
    }
  },
  "sets": [
    {
      "id": "dinner",
      "name": "Dinner",
      "kind": "background",
      "timeline": [
        {
          "id": "b-warmup",
          "name": "Warm-up",
          "kind": "main",
          "planned_start": 0,
          "energy_target": 5,
          "entries": [
            { "track_id": "saffron-skies" },
            { "track_id": "golden-hour-bhangra" }
          ],
          "transition_ids": ["tr-01"]
        }
      ],
      "start": { "mode": "manual" },
      "end": { "mode": "loop", "loop_transition_id": "tr-05" },
      "level_db": -8,
      "entry": { "technique": "fade", "timing": "phrase_end", "length_bars": 4, "entry_cue_rank": 1 }
    },
    {
      "id": "dance",
      "name": "Dance Party",
      "kind": "dance",
      "timeline": [
        {
          "id": "b-peak",
          "name": "Bhangra Peak",
          "kind": "main",
          "planned_start": 0,
          "energy_target": 9,
          "entries": [
            { "track_id": "dil-nachda" },
            { "track_id": "dhol-diaries" }
          ],
          "transition_ids": ["tr-02"]
        },
        {
          "id": "b-garba",
          "name": "Garba Set",
          "kind": "main",
          "planned_start": 110,
          "energy_target": 8,
          "entries": [
            { "track_id": "chogada-lights" },
            { "track_id": "raas-rangeela" }
          ],
          "transition_ids": ["tr-04"]
        }
      ],
      "start": { "mode": "manual" },
      "end": { "mode": "next_set", "next_set_id": "cake" },
      "level_db": 0,
      "entry": { "technique": "echo_out", "timing": "next_bar", "length_bars": 2, "entry_cue_rank": 2 }
    },
    {
      "id": "cake",
      "name": "Cake Cutting",
      "kind": "ceremony",
      "timeline": [
        {
          "id": "b-family",
          "name": "Family Dance Medley",
          "kind": "moment",
          "planned_start": 0,
          "entries": [],
          "transition_ids": [],
          "moment_id": "m-family"
        }
      ],
      "moments": ["m-family"],
      "start": { "mode": "after_previous" },
      "end": { "mode": "hold", "next_set_id": "dance", "fade_out_seconds": 2 },
      "level_db": -3
    }
  ],
  "default_set_order": ["dinner", "dance", "cake"],
  "start_set_id": "dinner",
  "transitions": [
    {
      "id": "tr-01",
      "from": "saffron-skies",
      "to": "golden-hour-bhangra",
      "technique": "echo_out",
      "out_bar": 25,
      "in_bar": 1,
      "length_bars": 8,
      "automation": {
        "vol_out": [{ "t": 0, "v": 1 }, { "t": 0.5, "v": 0.6 }, { "t": 1, "v": 0 }],
        "vol_in": [{ "t": 0, "v": 0 }, { "t": 0.5, "v": 0.2 }, { "t": 1, "v": 1 }],
        "lp_out": [{ "t": 0, "v": 1 }, { "t": 1, "v": 0.2 }],
        "fx_send": [{ "t": 0, "v": 0 }, { "t": 0.4, "v": 0.8 }, { "t": 1, "v": 0.8 }],
        "echo_feedback": [{ "t": 0, "v": 0.45 }, { "t": 1, "v": 0.45 }]
      },
      "stems": {
        "outgoing": "full",
        "incoming": "full"
      },
      "reason": "8A → 9A is one step up; the echo out keeps the hook from clashing.",
      "qc": {
        "status": "PASS",
        "notes": ["Synthetic demo: no vocals overlap (outro and intro are instrumental)."]
      },
      "locked": false,
      "dirty": true
    }
  ],
  "moments": [
    {
      "id": "m-family",
      "name": "Family Dance Medley",
      "kind": "performance",
      "block_id": "b-family",
      "hold_before": true,
      "audio": [
        {
          "file": "segments/m-family.flac",
          "in": 0,
          "out": 60.47392290249433
        }
      ],
      "rules": {
        "no_transitions_inside": true,
        "hard_start": true,
        "pre_roll_seconds": 2,
        "countdown": false,
        "fade_out_seconds": 0,
        "after": "dil-nachda"
      },
      "cue_sheet": [
        { "time": 0, "text": "Two-second pause" },
        { "time": 2, "text": "Kids open" },
        { "time": 32.476, "text": "Everyone, finale" }
      ],
      "performers": ["The cousins", "The aunties"],
      "notes": "Plays exactly as cut. Toasts follow; music waits."
    },
    {
      "id": "m-garba",
      "name": "Garba Set",
      "kind": "group_dance",
      "block_id": "b-garba",
      "hold_before": false,
      "audio": [
        { "track_id": "chogada-lights", "in": 0, "out": 65.085 },
        { "track_id": "raas-rangeela", "in": 0, "out": 61.935 }
      ],
      "rules": {
        "no_transitions_inside": false,
        "hard_start": false,
        "pre_roll_seconds": 0,
        "countdown": false,
        "fade_out_seconds": 0
      },
      "tempo_plan": {
        "from_bpm": 118,
        "to_bpm": 124,
        "curve": "linear",
        "ramp_back_bars": 0
      },
      "cue_sheet": [],
      "performers": [],
      "notes": "Builds 118 → 124 BPM; no genre interruptions until the set ends."
    }
  ],
  "hold_points": [],
  "rules": {
    "user_picks_always_allowed": true,
    "additions_must_be_clean": true,
    "lyric_blur": true,
    "no_same_artist_back_to_back": true,
    "max_stretch_percent": 6
  },
  "recommendations": [
    {
      "id": "r-01",
      "title": "Dhol Diaries",
      "artist": "Sukh Brar",
      "version": "Clean",
      "bpm_low": 125,
      "bpm_high": 128,
      "why": "Bridges 9A to 10B and lifts the floor",
      "star": true,
      "status": "in_folder",
      "block_id": "b-peak"
    },
    {
      "id": "r-02",
      "title": "Punjab Nights",
      "artist": "Harleen Gill",
      "version": "Radio Edit",
      "bpm_low": 126,
      "bpm_high": 130,
      "why": "Peak energy, everyone knows the hook",
      "star": true,
      "status": "missing",
      "block_id": "b-peak"
    }
  ],
  "render": {
    "loudness_target_lufs": -9,
    "true_peak_ceiling_dbtp": -1,
    "sample_rate": 44100,
    "valid_segments": ["m-family"],
    "segment_chain": []
  }
}
```
