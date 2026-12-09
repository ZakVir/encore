# Multi-set events: a guide for AI agents

This guide extends `docs/AI_AGENT_MIX_GUIDE.md`. Read that one first: it covers tracks, beat grids, phrases, entry cues, transitions and blocks, and everything there still applies. This guide adds **sets**, which let one `.encore` file hold a whole event made of several mixes.

The field reference is `Format/MIX_FORMAT_SPEC.md` (section "Sets"), and the JSON Schema is `Format/encore.schema.json` (also printed by `encore schema`).

---

## 1. What a set is

A real party is several mixes in a row, for example:

| Set | Kind | How it behaves |
|---|---|---|
| Dinner | `background` | Quiet (−8 dB), long smooth blends. Loops until the host moves on. |
| Grand entrance | `entrance` | One song, starts on the host's tap. |
| Dance party | `dance` | The full DJ set. |
| Performance | `performance` | Plays exactly as cut, with nothing mixed in. |
| Garba / raas | `group_dance` | Builds in tempo, with no genre interruptions. |
| Cake cutting | `ceremony` | One song, then waits for the host. |
| Slow dance | `slow` | One or two songs at a gentle level. |

One `.encore` file is **one event**. The event's `sets` array lists its mixes in run-of-show order. Each set has its own **timeline** of blocks, written exactly like a v1 timeline.

**Tracks, transitions and moments stay shared** at the top level. One song can appear in several sets, and one transition can be reused wherever its two songs meet.

Everything is still planned in advance; Encore never reacts to the crowd. Moving to another set is a **host action**, like the Mic button:
- **a tap:** "Go to Dance Party" or "Start Cake Cutting";
- **a planned time:** "at 20:15";
- **the previous set ending:** "after Dinner".

### How the app moves between sets

Each set says how it **starts** and how it **ends**.

**`start.mode`**, which says what brings this set on:
- **`manual`**: the host taps it, in the Sets popover on the Mac, or the Sets menu or Home shelf on the iPhone. This is the default.
- **`at_time`** with `time: "20:15"`: at that local time (in `event.timezone`), the night changes to this set at the end of the current phrase. For the last 60 seconds the host sees a countdown and can **Cancel** it or push it back by **5 minutes**. If the app wasn't playing at that time, a start missed by more than 15 minutes doesn't fire late.
- **`after_previous`**: it plays straight after the previous set in order, when that set ends with `next_set`, `stop` or `hold` (see below).

**`end.mode`**, which says what happens when this set's last song finishes:
- **`loop`**: plays `end.loop_transition_id` (from the set's last song back to one of its first songs) and goes round again, forever, until the host starts another set. Use this for background music.
- **`next_set`**: plays `end.exit_transition_id` (from this set's last song into the next set's first song) and carries straight on in the next set.
- **`stop`**: fades out over `end.fade_out_seconds` (default 2) and stops. If the next set starts `after_previous`, that set begins right after the fade. Otherwise the night waits until the host starts a set.
- **`hold`**: fades out and waits with the Mic button reading **"Start <next set>"**. One tap starts it. This is the same mechanism as a hold point.

"The next set" is `end.next_set_id` if you set it, otherwise the next set in `default_set_order`. Use `next_set_id` to go **back**, for example Cake Cutting → `hold` → `next_set_id: "dance"`.

**`entry`** says how the night enters this set when the host starts it while something else is playing:
- The change is a live, beat-matched transition built by the same engine as Emergency Skip. It is quantised to the beat grid and lands on entry cue number `entry.entry_cue_rank` of the set's first song.
- `technique` is one of `echo_out`, `filter_sweep`, `fade`, `quick_blend` or `cut`.
- `timing` is one of `next_bar`, `phrase_end` or `now` (now = the next beat).
- `length_bars` is the length of the transition in bars.
- If the set opens with a performance, the change is always a clean fade, and the performance then plays from its start exactly as cut.

**`level_db`** is a gain offset for the whole set, from −18 to 0, for example −8 for dinner.
- It is applied after each song's loudness matching and before the limiter.
- It always ramps smoothly during a set change, at most 12 dB per second, so it never jumps.
- Use it to make background music sit under conversation. Don't use it to fix songs that are too loud; that's what `loudness_lufs` is for.

During every set, the Mic button, hold points, Skip To… and the queue keep working. **Skip To…** lists songs grouped by set, and skipping to a song in another set moves the night into that set.

---

## 2. The new fields

### Top level (v2)

| Field | Type | Default | Meaning |
|---|---|---|---|
| `version` | integer | | `2` for files with sets. |
| `sets` | `MixSet[]` | | The event's mixes, in run-of-show order. Replaces the v1 top-level `timeline`. |
| `default_set_order` | string[] | order of `sets` | Set ids in the order the night moves through them. |
| `start_set_id` | string | first set in order | The set the night starts with when the host presses Play. |

`tracks`, `transitions`, `moments`, `hold_points`, `rules`, `recommendations` and `render` are unchanged and shared by every set.

### `MixSet`

| Field | Type | Default | Meaning |
|---|---|---|---|
| `id` | string | required | Unique id, for example `"dinner"`. |
| `name` | string | required | Shown everywhere, for example "Dinner". |
| `kind` | `background` \| `dance` \| `performance` \| `ceremony` \| `entrance` \| `group_dance` \| `slow` \| `custom` | `custom` | What kind of set it is, which affects how the app labels it. |
| `art` | string | first song's art | Package-relative image, for example `art/set-dinner.jpg`. |
| `timeline` | `Block[]` | `[]` | The set's blocks, exactly like a v1 timeline: `entries`, `transition_ids` and moment blocks. |
| `hold_points` | string[] | any that match | Hold point ids that belong to this set. If you omit it, a hold point applies wherever its `after_track_id` plays in this set. List them when a song is shared by several sets. |
| `moments` | string[] | | Moment ids that belong to this set. |
| `start` | `{mode, time?}` | `{"mode": "manual"}` | `mode`: `manual` \| `at_time` \| `after_previous`. `time` is `"HH:mm"` and only used with `at_time`. |
| `end` | object | `{"mode": "stop"}` | See below. |
| `level_db` | number −18…0 | `0` | Gain offset for the whole set. |
| `entry` | object | see below | How the night enters this set. |

### `end`

| Field | Type | Default | Meaning |
|---|---|---|---|
| `mode` | `loop` \| `next_set` \| `stop` \| `hold` | `stop` | What happens after the set's last song. |
| `loop_transition_id` | string | | Required for `loop`: a transition from the set's last song to a song in its first block. |
| `exit_transition_id` | string | | For `next_set`: the transition from this set's last song to the next set's first song. Also list it last in the set's last block's `transition_ids`. |
| `next_set_id` | string | next in order | The set that follows: for `next_set`, `hold`, and `stop` into an `after_previous` set. |
| `fade_out_seconds` | number | `2` | Fade length for `stop` and `hold`. |

### `entry`

| Field | Type | Default | Meaning |
|---|---|---|---|
| `technique` | `echo_out` \| `filter_sweep` \| `fade` \| `quick_blend` \| `cut` | `quick_blend` | How the change sounds. |
| `timing` | `next_bar` \| `phrase_end` \| `now` | `next_bar` | When the change starts; `now` is the next beat. |
| `length_bars` | integer | `2` | Length of the change. Ignored for `cut`, which is one beat. |
| `entry_cue_rank` | integer ≥ 1 | `1` | Which entry cue of the set's first song to land on. If that rank doesn't exist, the nearest lower rank is used. |

### A complete example

This is one event with four sets:
- **Dinner** loops quietly.
- **Dance Party** starts on the host's tap and flows into a **Performance** that plays as cut.
- The performance holds, then goes back to the dance party.
- **Cake Cutting** is started by the host at any point, then holds and goes back to the dance party.

The track objects are abridged to their ids; write them in full exactly as in the main guide.

```json
{
  "format": "encore",
  "version": 2,
  "created_by": { "tool": "my-ai-dj", "model": "<your model id>" },
  "created_at": "2026-12-08T22:00:00Z",
  "event": { "name": "Priya & Sam's Engagement", "date": "2026-12-20", "timezone": "America/Chicago",
             "venue": "Community Hall", "start_time": "18:00", "run_of_show": [
               { "time": "18:00", "label": "Dinner" }, { "time": "20:15", "label": "Dancing" } ] },
  "tracks": { "saffron-skies": { "…": "full track" }, "golden-hour-bhangra": { "…": "" },
              "dil-nachda": { "…": "" }, "dhol-diaries": { "…": "" },
              "chogada-lights": { "…": "" }, "raas-rangeela": { "…": "" } },
  "transitions": [
    { "id": "tr-dinner-1", "from": "saffron-skies", "to": "golden-hour-bhangra", "technique": "blend",
      "out_bar": 25, "in_bar": 1, "length_bars": 8, "automation": {}, "stems": { "outgoing": "full", "incoming": "full" },
      "reason": "Long, quiet blend for dinner.", "qc": { "status": "UNCHECKED", "notes": [] }, "locked": false, "dirty": true },
    { "id": "tr-dinner-loop", "from": "golden-hour-bhangra", "to": "saffron-skies", "technique": "blend",
      "out_bar": 25, "in_bar": 1, "length_bars": 8, "automation": {}, "stems": { "outgoing": "full", "incoming": "full" },
      "reason": "Loops back with the same long blend so nobody notices the repeat.",
      "qc": { "status": "UNCHECKED", "notes": [] }, "locked": false, "dirty": true },
    { "id": "tr-dance-1", "from": "dil-nachda", "to": "dhol-diaries", "technique": "blend",
      "out_bar": 25, "in_bar": 1, "length_bars": 8, "automation": {}, "stems": { "outgoing": "full", "incoming": "full" },
      "reason": "9B → 10B, a bass-swap blend lifts the floor.", "qc": { "status": "UNCHECKED", "notes": [] },
      "locked": false, "dirty": true },
    { "id": "tr-dance-out", "from": "dhol-diaries", "to": "chogada-lights", "technique": "echo_out",
      "out_bar": 25, "in_bar": 1, "length_bars": 4, "automation": {}, "stems": { "outgoing": "full", "incoming": "full" },
      "reason": "Echo out, then the performance starts clean.", "qc": { "status": "UNCHECKED", "notes": [] },
      "locked": false, "dirty": true }
  ],
  "sets": [
    { "id": "dinner", "name": "Dinner", "kind": "background",
      "timeline": [ { "id": "b-dinner", "name": "Dinner", "kind": "main", "planned_start": 0, "energy_target": 3,
                      "entries": [ { "track_id": "saffron-skies" }, { "track_id": "golden-hour-bhangra" } ],
                      "transition_ids": ["tr-dinner-1"] } ],
      "start": { "mode": "manual" },
      "end": { "mode": "loop", "loop_transition_id": "tr-dinner-loop" },
      "level_db": -8,
      "entry": { "technique": "fade", "timing": "phrase_end", "length_bars": 4, "entry_cue_rank": 1 } },
    { "id": "dance", "name": "Dance Party", "kind": "dance",
      "timeline": [ { "id": "b-dance", "name": "Bhangra Peak", "kind": "main", "planned_start": 0, "energy_target": 9,
                      "entries": [ { "track_id": "dil-nachda" }, { "track_id": "dhol-diaries" } ],
                      "transition_ids": ["tr-dance-1", "tr-dance-out"] } ],
      "start": { "mode": "at_time", "time": "20:15" },
      "end": { "mode": "next_set", "exit_transition_id": "tr-dance-out", "next_set_id": "performance" },
      "level_db": 0,
      "entry": { "technique": "echo_out", "timing": "next_bar", "length_bars": 2, "entry_cue_rank": 1 } },
    { "id": "performance", "name": "Cousins' Performance", "kind": "performance",
      "timeline": [ { "id": "b-perf", "name": "Cousins' Performance", "kind": "main", "planned_start": 0,
                      "entries": [ { "track_id": "chogada-lights" } ], "transition_ids": [] } ],
      "start": { "mode": "after_previous" },
      "end": { "mode": "hold", "next_set_id": "dance", "fade_out_seconds": 2 },
      "level_db": 0,
      "entry": { "technique": "fade", "timing": "phrase_end", "length_bars": 2, "entry_cue_rank": 1 } },
    { "id": "cake", "name": "Cake Cutting", "kind": "ceremony",
      "timeline": [ { "id": "b-cake", "name": "Cake Cutting", "kind": "main", "planned_start": 0,
                      "entries": [ { "track_id": "raas-rangeela", "play_to": 46.452 } ], "transition_ids": [] } ],
      "start": { "mode": "manual" },
      "end": { "mode": "hold", "next_set_id": "dance", "fade_out_seconds": 3 },
      "level_db": -3,
      "entry": { "technique": "filter_sweep", "timing": "phrase_end", "length_bars": 2, "entry_cue_rank": 1 } }
  ],
  "default_set_order": ["dinner", "dance", "performance", "cake"],
  "start_set_id": "dinner",
  "moments": [], "hold_points": [], "recommendations": [],
  "rules": { "user_picks_always_allowed": true, "additions_must_be_clean": true, "lyric_blur": true,
             "no_same_artist_back_to_back": true, "max_stretch_percent": 6 },
  "render": { "loudness_target_lufs": -9, "true_peak_ceiling_dbtp": -1, "sample_rate": 44100,
              "valid_segments": [], "segment_chain": [] }
}
```

How this night plays:
1. Play starts Dinner, which loops quietly.
2. At 20:15 a countdown appears. At the end of the phrase, Dinner echoes out (the dance set's entry), and the level ramps up from −8 to 0 dB.
3. The Dance Party plays, then its exit transition carries it into the Performance.
4. The Performance plays as cut, fades, and the Mic button reads "Start Dance Party".
5. Whenever the host taps Cake Cutting, the night filter-sweeps into it. After the song it holds with "Start Dance Party".

Rules this example follows:
- Each set's blocks list `transition_ids` between their consecutive songs.
- A `next_set` set lists its exit transition **last** in its last block.
- A `performance` set has no transitions inside it.

---

## 3. Writing sets with `make-encore.py`

The converter accepts a plan with a top-level `sets` array. Tracks and transitions are shared, the same as for a single mix. A working example is `docs/examples/sets.json`:

```bash
python3 scripts/make-encore.py docs/examples/sets.json "Engagement.encore"
encore validate "Engagement.encore"
```

Plan shape (abridged):

```json
{
  "tool": "my-ai-dj",
  "event": { "name": "Engagement", "date": "2026-12-20", "timezone": "America/Chicago", "start_time": "18:00" },
  "tracks": [ { "id": "saffron-skies", "audio": "saffron-skies.flac", "…": "same fields as a single-mix plan" } ],
  "transitions": [
    { "id": "tr-dinner-1", "from": "saffron-skies", "to": "golden-hour-bhangra", "out_bar": 25, "in_bar": 1, "length_bars": 8 }
  ],
  "sets": [
    { "id": "dinner", "name": "Dinner", "kind": "background",
      "blocks": [ { "name": "Dinner", "tracks": ["saffron-skies", "golden-hour-bhangra"] } ],
      "start": { "mode": "manual" },
      "end": { "mode": "loop", "loop_transition": { "from": "golden-hour-bhangra", "to": "saffron-skies",
                                                     "out_bar": 25, "in_bar": 1, "length_bars": 8, "technique": "blend" } },
      "level_db": -8,
      "entry": { "technique": "fade", "timing": "phrase_end", "length_bars": 4, "entry_cue_rank": 1 } },
    { "id": "dance", "name": "Dance Party", "kind": "dance", "tracks": ["dil-nachda", "dhol-diaries"],
      "start": { "mode": "manual" },
      "end": { "mode": "next_set", "next_set_id": "performance",
               "exit_transition": { "from": "dhol-diaries", "to": "chogada-lights", "out_bar": 25, "in_bar": 1,
                                    "length_bars": 4, "technique": "echo_out" } } }
  ],
  "default_set_order": ["dinner", "dance", "performance", "cake"],
  "start_set_id": "dinner"
}
```

How the converter handles it:
- **Song list:** a set gives either `tracks` (one block named after the set) or `blocks`.
- **Loop and exit transitions:** `loop_transition` / `exit_transition` may be written inline, as above, or as `loop_transition_id` / `exit_transition_id` naming a transition in the top-level `transitions`. Either way, the converter puts the exit transition last in the set's last block.
- **Output:** a v2 manifest with `sets`.
- **Old plans:** a plan with top-level `blocks` and no `sets` still makes a v1 single-mix file, exactly as before.

---

## 4. Validator codes for sets

`encore validate` reports these as well as the existing codes. Errors (`E…`) stop the file from playing. Warnings (`W…`) don't.

| Code | Means | Usual cause | Fix |
|---|---|---|---|
| E700 | Duplicate set id | Two sets share an `id`. | Give each set a unique id. |
| E701 | Set has no entries | An empty `timeline`, or blocks with no songs and no moment. | Add songs or a moment block, or delete the set. |
| E702 | Unknown reference | `loop_transition_id`, `exit_transition_id`, or a set's `hold_points` / `moments` names something that doesn't exist. (A block's unknown `moment_id` or `transition_ids` entry is reported as E302 / E307, and a block id repeated across sets as E300.) | Fix the id, or add the missing transition, moment or hold point at the top level. |
| E703 | Bad loop | `loop` without `loop_transition_id`, or the transition doesn't go from the set's last song to a song in its first block. | Add a transition last-song → first-song, on phrase starts, and name it in `end.loop_transition_id`. |
| E704 | `next_set` on the last set | The last set in order says `next_set` and has no `next_set_id`. | Use `stop`/`hold`/`loop`, or set `next_set_id`. |
| E705 | Bad `at_time` | `at_time` with no `time`, a time that isn't `HH:mm`, or a time before `event.start_time` or more than 24 h after it. | Give a valid local time within the event. |
| E706 | `level_db` out of range | Below −18 or above 0. | Use −18…0. Use −6 to −10 for background music. |
| E707 | Bad entry | `entry.technique` isn't one of `echo_out`, `filter_sweep`, `fade`, `quick_blend` or `cut`, `length_bars` < 0, or `entry_cue_rank` < 1. | Pick an allowed technique and valid numbers. |
| E708 | Transitions inside a performance set | A `performance` set has `transition_ids` or two songs in one block. | Make the performance one song or one pre-cut moment. Put mixing in other sets. |
| E709 | Unknown set id | `default_set_order`, `start_set_id` or `end.next_set_id` names a set that doesn't exist. | Fix the id. |
| E710 | Exit transition doesn't connect | `exit_transition_id` doesn't go from this set's last song to the next set's first song. | Point it at the right pair, or change `next_set_id`. |
| W711 | Background set shorter than its slot | A `background` set that doesn't loop runs out before the next `at_time` set starts. | Make it `loop` (recommended), or add songs. |
| W712 | Two sets with the same name | Hosts can't tell them apart. | Rename one, for example "Dance Party 2". |
| W713 | Unreachable set | The set isn't the start set, isn't `manual` or `at_time`, and no set leads into it (for example `after_previous` behind a looping set). | Make it `manual`, or end the set before it with `next_set`, `stop` or `hold`. |

---

## 5. Designing each kind of set

- **Background** (dinner, cocktails, arrivals):
  - **Structure:** end with `loop`, with a loop transition as smooth as the rest, so the repeat is invisible. Put at least 3 songs in the set so the loop isn't obvious.
  - **Level:** `level_db` −6 to −10.
  - **Mixing:** long blends (8–16 bars) on phrase starts. Choose low-energy songs (energy 2–5) and avoid big drops and vocal-heavy hooks.
  - **Entry:** `fade` on `phrase_end`, 4 bars, so going *back* to dinner is gentle.
- **Dance:**
  - **Structure:** a normal DJ set, written as blocks by energy, at `level_db` 0.
  - **Start:** `manual` or `at_time` from the run of show.
  - **Entry:** `echo_out` (or `filter_sweep` when the keys clash), 2 bars, `next_bar`, landing on a vocal-free intro or a hook (rank 1).
  - **End:** `next_set` into what follows, or `hold`.
- **Performance** (choreographed family dances):
  - **Content:** one song, or one pre-cut moment (a moment with `kind: "performance"` and `no_transitions_inside: true`). No transitions inside (E708).
  - **Start:** `after_previous` (behind a set that ends `next_set`/`stop`) or `manual`.
  - **End:** `hold` with `next_set_id` back to the dance set, so the music waits for the toasts.
  - **Entry:** the app always fades in to a performance and starts it from the top; `entry` only affects the timing.
- **Ceremony** (cake cutting, ring exchange, first look):
  - **Content:** one meaningful song, often trimmed with `play_to`.
  - **Start:** `manual`.
  - **End:** `hold` → back to the dance party.
  - **Entry and level:** `filter_sweep` or `fade` on `phrase_end`, at `level_db` −3 to 0.
- **Entrance** (grand entrance, baraat arrival):
  - **Content:** one high-energy song with a strong intro.
  - **Start:** `manual`, so the host taps when the couple is at the door.
  - **Entry:** `cut` with timing `now` for drama, or a 1-bar `echo_out`. Land on the intro (pick the `entry_cue_rank` of a vocal-free intro).
  - **End:** `next_set` into dancing, or `hold`.
- **Group dance** (garba, raas, bhangra circles):
  - **Content:** several songs of one style, with a tempo build using `tempo_plan` on the transitions (within `max_stretch_percent`).
  - **Mixing:** no genre jumps inside the set, and quick blends on phrase starts.
  - **Start and end:** `manual` or `after_previous`; end with `next_set` back into the dance party, or `hold`.
- **Slow** (couple's first dance, last dance):
  - **Content:** one or two songs.
  - **Level and entry:** `level_db` 0 to −3; `fade` entry on `phrase_end`, 4 bars.
  - **End:** `hold` or `stop`.

General rules:
- **Order and start:** list `sets` in the run of show, and set `start_set_id` to the first thing that plays.
- **Reaching every set:** every set should be reachable (W713) and have a clear "what happens next".
- **Reusing songs:** you may reuse a song in several sets. If it has a hold point that should only fire in one set, list that hold point in that set's `hold_points`.

---

## 6. What happens to v1 files

- **Reading:** v1 files (`"version": 1` with a top-level `timeline`) still open and play exactly as before. The app reads the timeline as one set:
  - `id "main"`, `name "Main"`, kind `dance`;
  - start `manual`, end `stop`, level 0, default entry;
  - the night still ends with its last song, with no extra fade.
- **Display:** set controls only appear when an event has more than one set.
- **Saving:** saving a v1 file without adding sets writes it back as v1. Adding a set (in Studio) makes it v2.
- **Writing new files:** write v2 (`"version": 2` with `sets`) whenever an event has more than one part. A one-mix party can still be v1, or v2 with a single set.
