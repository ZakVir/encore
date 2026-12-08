# Encore Mix Format Specification (`.encore` v1)

This document specifies the `.encore` document package format and `manifest.json` schema (`https://encore.app/schema/v1/manifest.json`).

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
- **Forward compatibility:** Top-level `additionalProperties: true` allows future extensions without breaking v1 readers.

---

## 3. Manifest Object Reference

### `Manifest` (Root)

| Name | Type | Required | Meaning |
|---|---|---|---|
| `format` | `string` (`"encore"`) | Yes | Format identifier; always `"encore"`. |
| `version` | `integer` (`>= 1`) | Yes | Schema version (currently `1`). |
| `created_by` | `CreatedBy` | Yes | Authoring tool and model metadata. |
| `created_at` | `string` (ISO 8601) | Yes | Creation timestamp. |
| `event` | `Event` | Yes | Event details and run of show. |
| `tracks` | `object<string, Track>` | Yes | Map of tracks keyed by track `id`. |
| `timeline` | `Block[]` | Yes | Ordered blocks forming the main path of the night. |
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

## 4. Musical & Playback Rules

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

Built from the demo mix (`encore demo`, `"Cousin's Party.encore/manifest.json"`), abridged to one track (`saffron-skies`), one transition (`tr-01`), both moments, the hold point, and two recommendations:

```json
{
  "format": "encore",
  "version": 1,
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
    },
    {
      "id": "b-family",
      "name": "Family Dance Medley",
      "kind": "moment",
      "planned_start": 107.404,
      "entries": [],
      "transition_ids": [],
      "moment_id": "m-family"
    },
    {
      "id": "b-peak",
      "name": "Bhangra Peak",
      "kind": "main",
      "planned_start": 169.87792290249433,
      "energy_target": 9,
      "entries": [
        { "track_id": "dil-nachda" },
        { "track_id": "dhol-diaries" }
      ],
      "transition_ids": ["tr-02", "tr-03"]
    },
    {
      "id": "b-garba",
      "name": "Garba Set",
      "kind": "main",
      "planned_start": 279.87792290249433,
      "energy_target": 8,
      "entries": [
        { "track_id": "chogada-lights" },
        { "track_id": "raas-rangeela" }
      ],
      "transition_ids": ["tr-04"]
    }
  ],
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
  "hold_points": [
    {
      "id": "h-family",
      "after_track_id": "golden-hour-bhangra",
      "at_bar": 25,
      "label": "Before Family Dance Medley",
      "moment_id": "m-family",
      "fade_out_seconds": 2
    }
  ],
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
