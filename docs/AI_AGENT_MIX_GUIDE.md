# Putting a mix into an `.encore` file: a guide for AI agents

You are an AI DJ. You have already picked the songs, put them in order and decided how each one mixes into the next. This guide covers only the last step: writing that mix as an `.encore` file that the Encore apps (Mac and iPhone) can play.

Encore does the mixing live, so you never render or export audio of the mix. You hand over three things:

1. **The song files**, one per track, untouched.
2. **Timing facts about each song**: tempo, where the bars start, where each section starts, and where the vocals are.
3. **Your plan**: the song order and, for every pair, which bar to leave on, which bar to land on, how long the blend lasts and what style it uses.

The full field reference is `Format/MIX_FORMAT_SPEC.md`, with the JSON Schema in `Format/encore.schema.json` (also printed by `encore schema`). This guide shows the shortest path to a valid file.

---

## 1. What an `.encore` file is

An `.encore` file is a folder whose name ends in `.encore`. Finder shows it as a single file. The smallest valid one looks like this:

```text
Test Night.encore/
  manifest.json          <- everything about the mix
  tracks/<id>.flac       <- one audio file per song
```

Everything else in the spec (stems, lyrics, waveforms, artwork, backup mix, pre-rendered segments) is optional. Each optional piece turns on a feature, as section 6 lists.

Rules that always apply:
- Every path inside `manifest.json` is **relative to the package folder**, for example `tracks/saffron-skies.flac`. An absolute path is error E106.
- Every JSON key is `snake_case`.
- Times are **seconds from the start of that song's file**. Bars are **1-based**: bar 1 starts at the first downbeat.

---

## 2. The quick way: `scripts/make-encore.py`

This repo includes a small converter that uses only the Python standard library. You describe the mix in a plan file, and it writes the package.

```bash
python3 scripts/make-encore.py docs/examples/mix.json "Test Night.encore"
encore validate "Test Night.encore"
```

Start from the plan file `docs/examples/mix.json`, which is a working two-song example. To try it, first copy two songs from the demo next to it: run `encore demo /tmp/demo.encore`, then `cp /tmp/demo.encore/tracks/{saffron-skies,golden-hour-bhangra}.flac docs/examples/`.

```json
{
  "tool": "my-ai-dj",
  "event": { "name": "Test Night", "date": "2026-12-20", "timezone": "America/Chicago", "start_time": "18:00" },
  "tracks": [
    { "id": "saffron-skies", "audio": "saffron-skies.flac",
      "title": "Saffron Skies", "artist": "Arjun Mehra",
      "duration": 61.935, "bpm": 124, "first_downbeat": 0.0,
      "key": "A minor", "camelot": "8A", "energy": 6, "genre": "Bollywood", "language": "hi",
      "phrases": [ {"start_bar": 1, "bars": 8, "label": "intro"},  {"start_bar": 9,  "bars": 8, "label": "verse"},
                   {"start_bar": 17, "bars": 8, "label": "chorus"}, {"start_bar": 25, "bars": 8, "label": "outro"} ],
      "vocal_activity": [0,0,0,0,0,0,0,0, 1,1,1,1,1,1,1,1, 1,1,1,1,1,1,1,1, 0,0,0,0,0,0,0,0] },
    { "id": "golden-hour-bhangra", "audio": "golden-hour-bhangra.flac", "...": "same fields" }
  ],
  "transitions": [
    { "from": "saffron-skies", "to": "golden-hour-bhangra", "technique": "blend",
      "out_bar": 25, "in_bar": 1, "length_bars": 8,
      "reason": "8A to 9A, outro over intro, no vocals overlap." }
  ],
  "blocks": [ { "name": "Warm-up", "tracks": ["saffron-skies", "golden-hour-bhangra"] } ]
}
```

For each track, the script:
- copies the audio into `tracks/`;
- builds the beat grid from `bpm` and `first_downbeat`;
- picks 3 to 5 entry cues on phrase starts, preferring vocal-free ones;
- writes default blend curves for any transition that doesn't supply its own `automation`.

It assumes a steady tempo. If a song's tempo drifts (live drums, older recordings), write the real beat times yourself (section 3).

The `audio` paths are relative to the plan file. Songs that change tempo, moments, hold points and stems are not covered by the script. Add them to `manifest.json` afterwards by hand (sections 4 and 6), then validate again.

---

## 3. Writing `manifest.json` yourself

These are the parts you must fill in. Every other required field has a fixed default; copy those from the output of `make-encore.py` or from the example in the spec.

### 3.1 One entry per song: `tracks`

`tracks` is an object keyed by track id, and each entry's `id` must equal its key (E100). Use ids that are lowercase, have no spaces, and are unique, for example `saffron-skies`. Name the audio file after the id.

| Field | What to put | Checked by |
|---|---|---|
| `file` | `tracks/<id>.flac`. FLAC or WAV at 44.1 kHz stereo is preferred; M4A/AAC, MP3 and AIFF also play. | E104 if missing |
| `duration` | Length of the file in seconds. | E101 if 0 or less |
| `bpm` | Tempo. Must be between 40 and 220. | E102 |
| `key`, `camelot` | For example `"A minor"`, `"8A"`. `camelot` must be a valid code from 1A to 12B. | E103 |
| `energy` | 1 to 10. | E105 |
| `clean_status` | `CLEAN`, `SUSPECT` or `EXPLICIT`. Songs you added yourself must be `CLEAN` unless `rules.additions_must_be_clean` is false. | E150 |
| `user_added`, `must_play` | `true` for songs the host asked for. | |
| `beatgrid` | See below. | E110 to E112 |
| `phrases` | See below. | E120, E121 |
| `vocal_activity` | One number from 0 to 1 per bar: 0 means no vocals, 1 means a lead vocal. | W130, W131 |
| `entry_cues` | 3 to 5 landing points for Emergency Skip, best first. | E140, E142 |
| `cue_points` | Can be `[]`. Useful names: `mix_in`, `mix_out`, `drop`, `vocal_start`, `hook`. | |

**Beat grid.** `beats` lists every beat time and `downbeats` lists every bar start. Both are in seconds, ascending, and inside the song. For a steady tempo, starting from the first downbeat `d`:

```text
beat k     = d + k * 60 / bpm
downbeat n = beats[(n - 1) * beats_per_bar]      // bar n
```

If the analyser's beat times drift from `bpm` by more than a little, you get warning W113. Bar `n` starts at `downbeats[n - 1]`, and every bar number in the file counts from this list.

**Phrases.** Sections in bars, usually 8 or 16 long, each labelled `intro`, `verse`, `pre_chorus`, `chorus`, `drop`, `breakdown`, `build`, `bridge`, `outro` or `instrumental`. They must stay inside the song's bars (E121). Phrase starts matter: **every transition must leave and land on a phrase start**.

**Entry cues.** Each one is `{ "rank", "bar", "time", "label", "vocal_free" }`. `time` must equal that bar's downbeat to within 0.02 s (E142), and each cue should sit on a phrase start (W143). Put vocal-free intros and instrumental sections first. Every track in the timeline needs 3 to 5 of them.

### 3.2 Your mix decisions: `transitions`

Write one transition for every pair of songs that play back to back.

```json
{
  "id": "tr-01", "from": "saffron-skies", "to": "golden-hour-bhangra",
  "technique": "blend", "out_bar": 25, "in_bar": 1, "length_bars": 8,
  "tempo_plan": { "from_bpm": 124, "to_bpm": 124, "curve": "s_curve", "ramp_back_bars": 8 },
  "automation": {
    "vol_out": [{"t": 0, "v": 1}, {"t": 1, "v": 0}],
    "vol_in":  [{"t": 0, "v": 0}, {"t": 1, "v": 1}],
    "low_out": [{"t": 0, "v": 1}, {"t": 0.5, "v": 0}, {"t": 1, "v": 0}],
    "low_in":  [{"t": 0, "v": 0}, {"t": 0.5, "v": 1}, {"t": 1, "v": 1}]
  },
  "stems": { "outgoing": "full", "incoming": "full" },
  "reason": "8A to 9A, outro over intro, no vocals overlap.",
  "qc": { "status": "UNCHECKED", "notes": [] },
  "locked": false, "dirty": true
}
```

- **`out_bar`**: the bar in the outgoing song where the blend starts. **`in_bar`**: the bar in the incoming song that lines up with it. Both must be phrase starts (E205) and inside their songs: `out_bar + length_bars` can be at most the outgoing song's bar count + 1 (E203, E204).
- **`length_bars`**: usually 4, 8 or 16. Use `0` with technique `cut` for a hard cut.
- **`technique`**: `blend`, `quick_blend`, `cut`, `echo_out`, `filter_sweep`, `vocal_drop`, `acapella_tease`, `backspin`, `brake`, `bridge_edit` or `fade`.
- **`automation`**: curves over the blend, where `t` is 0 at the start and 1 at the end, and `v` is a level from 0 to 1. Lanes are `vol_out`, `vol_in`, `low_out`, `low_in`, `mid`, `high`, `hp_in`, `lp_out`, `fx_send` and `echo_feedback`. Points must be in time order (E211) with `t` and `v` inside 0 to 1 (E212). Unknown lane names are ignored with a warning (W210).
- **`tempo_plan`** (optional): `to_bpm` is the tempo the incoming song plays at during the blend. It may differ from that song's own `bpm` by at most `rules.max_stretch_percent`, 6% by default (E220). After the outgoing song has gone, it returns to its own tempo over `ramp_back_bars`.
- **`stems`**: use `instrumental` or `acapella` only if you supplied stems (section 6). Otherwise use `full`.
- Leave `qc.status` as `UNCHECKED` and `dirty` as `true`. The Mac app checks transitions and fills these in.

### 3.3 The running order: `timeline`

The night is a list of **blocks**, which are named sections such as "Warm-up" or "Peak". Each block lists its songs in order.

```json
{ "id": "b-warmup", "name": "Warm-up", "kind": "main", "planned_start": 0, "energy_target": 5,
  "entries": [ { "track_id": "saffron-skies" }, { "track_id": "golden-hour-bhangra" } ],
  "transition_ids": ["tr-01"] }
```

- `transition_ids` lists the transitions between this block's songs, in order. That is `entries.count - 1` of them, each starting from a song in this block (E308). A pair with no transition is error E309.
- The transition from a block's last song into the next block's first song goes **last** in the earlier block's `transition_ids`. Without it, the change between blocks has no planned transition.
- `planned_start` is in seconds from the start of the night. It is a rough guide, and the apps recalculate real times.
- To play only part of a song, set `play_from` and/or `play_to` (seconds) on the entry. `play_from` must come before `play_to` (E305).
- **Clean versions (explicit words):** add `"mutes": [{"from": 62.40, "to": 62.95}, ...]` to the entry: each range (track seconds) is silenced in place with tiny ramps, and the song keeps its length, so beats and transitions stay put. Works in every set. Keep each range tight around the word (about 0.3–0.8 s); find words from timed lyrics or a word-level transcript of the vocals. A range must lie inside the track (E313).
- **Playlist sets** (`"style": "playlist"` on the set, optional `"gap_seconds"`): songs play one after another with no transitions. Each entry can also carry `"cuts": [{"from": 40, "to": 70}]` (sections removed, playback jumps across) and `"fade_out_seconds": 5` (fade at the song's end). Cuts and fades are ignored in mix sets (W312).
- Avoid the same artist twice in a row (W306).

### 3.4 Fixed parts

```json
"format": "encore", "version": 1,
"created_by": { "tool": "my-ai-dj", "model": "<your model id>" },
"created_at": "2026-12-08T22:00:00Z",
"event": { "name": "Test Night", "date": "2026-12-20", "timezone": "America/Chicago", "start_time": "18:00", "run_of_show": [] },
"moments": [], "hold_points": [], "recommendations": [],
"rules": { "user_picks_always_allowed": true, "additions_must_be_clean": true, "lyric_blur": true,
           "no_same_artist_back_to_back": true, "max_stretch_percent": 6 },
"render": { "loudness_target_lufs": -9, "true_peak_ceiling_dbtp": -1, "sample_rate": 44100,
            "valid_segments": [], "segment_chain": [] }
```

`event.name` cannot be empty (E010), and `timezone` should be an IANA name such as `America/Chicago` (W011).

---

## 4. Optional: moments and hold points

Use these when the night has set pieces, such as a family dance, an entrance or a speech.

- **Moment**: add a block with `"kind": "moment"`, empty `entries`, and `"moment_id"`. Then add the moment to `moments` with its `audio` list. Each item in that list uses either a `track_id` or a pre-cut `file` such as `segments/m-family.flac`, plus `in` and `out` seconds.
  - A `performance` must set `rules.no_transitions_inside: true` (E406). It then plays exactly as cut.
- **Hold point**: the music fades out and waits, and the Mic button turns into "Start <moment>". Set `hold_before: true` on the moment and add a `hold_points` entry with `after_track_id`, optional `at_bar` (where the fade starts), `label`, `moment_id` and `fade_out_seconds`.

Section 3 of the spec has every field, and its example manifest includes both.

---

## 5. Check it and hand it over

1. **Validate** with `encore validate "Test Night.encore"`.
   - Errors (`E…`) must be fixed, because the apps won't play the file. Warnings (`W…`) are allowed.
   - Add `--json` for machine-readable output.
   - If `encore` isn't on your PATH, run `scripts/install-cli.sh`, which installs it to `~/.local/bin/encore`.
2. **Optional checks**:
   - `encore info "Test Night.encore"` prints the summary the apps will show.
   - `encore skiptest "Test Night.encore"` tries 500 random Emergency Skips and reports problems.
3. **Deliver it.**
   - **Mac:** copy the `.encore` folder into `~/Music/Encore/Inbox/` or `~/Music/Encore/Mixes/`. Encore picks it up by itself and shows an Import sheet. Double-clicking the file also opens it.
   - **iPhone:** zip it with `encore pack "Test Night.encore"`, which makes `Test Night.encorez`. Send that by AirDrop, or open it from the Files app; Encore unpacks it into its library.

Don't write into a package that Encore has open. Write a new package, or write under a temporary name and then rename it into the folder.

---

## 6. Optional extras and what they turn on

| Add this | Path in the package | Field to set | What it enables |
|---|---|---|---|
| Stems (`vocals`, `drums`, `bass`, `other`, `instrumental`) | `stems/<id>/<name>.flac` | `track.stems` | Vocal swaps in transitions, and an instant vocal drop during Emergency Skip (clears W141) |
| Lyrics | `lyrics/<id>.json` | `track.lyrics` | The Lyrics view, with profanity blurred |
| Waveform | `waveforms/<id>.json` | `track.waveform` | Faster waveform drawing in Studio |
| Analysis | `analysis/<id>.json` | `track.analysis` | A copy of your analysis, kept for re-planning |
| Album art | `art/<id>.jpg` | `track.art` | Covers everywhere (otherwise a colour placeholder) |
| Backup mix | `backup/full_mix.m4a` | none | **Play Backup Mix**, a one-file emergency fallback |
| Loudness | none | `track.loudness_lufs` | Level matching between songs |

Any file you name in the manifest must exist, or you get error E104. The lyrics and waveform file formats:

```json
// lyrics/<id>.json. profanity spans are character ranges in `text`.
{ "track_id": "saffron-skies", "language": "en",
  "lines": [ { "start": 15.484, "end": 19.355, "text": "Dance like you don't give a damn",
               "profanity": [ { "location": 26, "length": 4 } ] } ] }

// waveforms/<id>.json. 100 values per second, each from 0 to 1.
{ "track_id": "saffron-skies", "points_per_second": 100,
  "peaks": [ ... ], "low": [ ... ], "mid": [ ... ], "high": [ ... ] }
```

---

## 7. Sets: several mixes in one event

An event is often several mixes in a row: dinner background music, the dance party, a performance that plays as cut, cake cutting. Format **v2** puts them all in one `.encore` file as **sets**:
- **Top-level `sets` array:** each set has its own `timeline` of blocks, written exactly as in section 3.3. It replaces the single top-level `timeline`.
- **Shared parts:** tracks, transitions and moments stay shared at the top level.
- **Per-set behaviour:** each set says how it starts (`manual`, `at_time`, `after_previous`), how it ends (`loop`, `next_set`, `stop`, `hold`), how loud it plays (`level_db`), and how the night enters it (`entry`).
- **Old files:** v1 files with one top-level `timeline` still work unchanged.

Everything about sets is in **`Format/MULTI_SET_GUIDE.md`**: the fields, a complete example, the `make-encore.py` plan format, the validator codes, and how to design each kind of set. Read it whenever the party has more than one part.

---

## 8. If you only have one finished mix recording

Encore is built to mix live from separate songs, so a single pre-mixed file loses most of what it does: no skips by song, no Studio edits and no song-by-song queue.

If a single file is all you have:
- Put it in `backup/full_mix.m4a`. **Play Backup Mix** can then play it.
- Also add it as **one track** in a one-block timeline, with its real beat grid, phrases and entry cues, so it validates and plays.

Separate songs plus transitions is always the better route.

---

## Common errors

| Code | Usual cause | Fix |
|---|---|---|
| E104 | A path in the manifest doesn't match a file | Check spelling and case. Paths are relative to the package. |
| E140 | A track in the timeline has fewer than 3 or more than 5 `entry_cues` | Add cues on phrase starts. |
| E142 | An entry cue's `time` isn't its bar's downbeat | Use `downbeats[bar - 1]` exactly. |
| E205 | A transition leaves or lands mid-phrase | Move `out_bar`/`in_bar` to a `phrases[].start_bar`. |
| E203/E204 | The blend runs past the end or start of a song | Start the blend earlier or shorten `length_bars`. |
| E220 | The tempo plan stretches more than 6% | Choose a closer tempo, or use `cut`/`echo_out`. |
| E309 | Two neighbouring songs in a block have no transition | Add one and list it in the block's `transition_ids`. |
| E150 | A song you added isn't `CLEAN` | Use a clean edit, or mark it `user_added` if the host asked for it. |
