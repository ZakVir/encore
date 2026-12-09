# Song sets: implementation plan

This adds multi-set events: one `.encore` file is one event that holds several mixes. It follows the design brief. Places where the code led me to do something different are marked **Change** and give the reason.

## What the current code does

- `Manifest` has a single top-level `timeline: [Block]`.
- `MixSchedule(manifest:)` lays that timeline out as `Item`s on one mix clock:
  - transitions overlap neighbouring tracks;
  - a hold point ends a track and sets `holdAt`;
  - a moment block becomes one item.
- `PlaybackEngine` plays `timeline` (the items) on four decks against a shared clock.
  - Emergency Skip plans a `SkipPlan` (technique, quantised start, landing entry cue) with `SkipPlanner`.
  - `commitSkip` then fades whatever is sounding and **re-flows** the timeline: the target item and everything after it is shifted to start at the landing point.
- About 70 places in the apps read `manifest.timeline` and `playOrder`: Tonight shelves, Studio, the queue, summaries, Quick Look and thumbnails.

## Format (v2)

- **New model:** `MixSet` (`id`, `name`, `kind`, `art?`, `timeline`, `hold_points?`, `moments?`, `start`, `end`, `level_db`, `entry`), plus top-level `sets`, `default_set_order?` and `start_set_id?`. `Manifest.currentVersion = 2`.
- **Storage:** `Manifest.sets` is the stored source of truth.
  - **Decoding:** if `sets` is missing (any v1 file), the top-level `timeline` becomes one set: `id "main"`, `name "Main"`, kind `dance`, start `manual`, end `stop`, level 0, default entry.
  - **Encoding:** a manifest whose `version` is 1 and has exactly that one `main` set writes the v1 shape (top-level `timeline`, no `sets`). A v1 file therefore round-trips byte-for-byte equivalent and plays exactly as before.
  - New manifests are v2 and write `sets` (and no top-level `timeline`).
- **Change: `timeline` becomes a computed property.** It returns every set's blocks in run-of-show order, and its setter writes them back by set. **Why:** the many read-only uses in the apps (summaries, The Night shelf, Quick Look, thumbnails, validator walks) keep working with no change. Set-aware screens use `sets` directly.
- **Shared content:** `tracks`, `transitions`, `moments` and `hold_points` stay at the top level and are shared.
  - A set's `hold_points` / `moments` lists say which ones belong to it. If omitted, a hold point applies wherever its track plays in that set, which is the v1 behaviour.
- **Change: added `end.next_set_id` (optional).** It defaults to the next set in `default_set_order`. **Why:** the demo needs "Cake cutting holds, then goes *back* to Dance party", which plain run-of-show order can't express. `hold`, `next_set` and `stop`→`after_previous` all use it.
- **Defaults:**
  - `start = {mode: manual}`; `end = {mode: stop}`; `level_db = 0`;
  - `entry = {technique: quick_blend, timing: next_bar, length_bars: 2, entry_cue_rank: 1}`;
  - `default_set_order` = order of `sets`; `start_set_id` = first set.

## How sets play

- **The night as a chain.** `MixSchedule(manifest:, setID:)` lays out one set and follows its end mode into the next:
  - `next_set`: the next set's blocks are appended, and the exit transition (a normal from/to transition) overlaps them.
  - `hold`: the set's last track fades out over 2 s with `holdAt`, labelled "Start <next set>". The next set follows after the wait, the same way a moment hold works today.
  - `stop`: the last track fades out and the chain ends. If the next set starts `after_previous`, it is appended straight after the fade instead.
  - `loop`: the chain ends after one pass. The last item is flagged, and the engine extends the loop live (below).
  - Every `Item` gains `setID`.
  - `MixSchedule(manifest:)` keeps working: it is the chain from the start set, used for run time and summaries.
- **Loop.** When the last item of a looping set comes within the look-ahead window, the engine appends another pass of that set, starting through `loop_transition_id`. The renderer finds that transition by its from/to pair, as it does for any transition. Item ids already include the start time, so repeated passes don't collide.
- **Change set.** `goToSet(id, timing)`:
  1. Plan a skip to the target set's first song with `SkipPlanner`.
  2. Override the technique and length with the set's `entry`, and the landing with entry cue `entry_cue_rank`.
  3. Commit through the existing `commitSkip` path. Its re-flow base becomes the chain *starting at the target set* rather than the start set.
  - `entry.timing` `now` maps to the skip timing `next_beat` (quantised to the beat grid).
  - Skip To… a song in another set uses the same path, so skipping into another set's song changes the current set.
- **`at_time` sets.** `SetScheduler` is a pure type tested on its own. It turns `event.date` + `time` (in `event.timezone`) into a `Date`.
  - The engine checks once a second. Within 60 s it publishes `pendingSetChange` (set, fire date), which the UI shows as a countdown with Cancel and +5 min.
  - When the time comes, the set changes at the next phrase end, using the set's entry.
- **`level_db`.** A gain stage on `deckSum` sits after the decks (the tracks are already loudness-matched) and before the limiter.
  - The target level comes from the timeline. During an overlap between items of two different sets, it interpolates across the overlap. Otherwise it is the sounding item's set level.
  - A slew limit (at most 12 dB per second) means a cut never jumps.
  - `SetGain` is pure and covered by "no jumps" tests.
- **Mic, hold and Skip** work inside every set unchanged. A set hold reuses `MicState(reason: .holdPoint, momentName: "<next set>")`, so the Mic button reads "Start <next set>" everywhere. "Next Set" (⇧⌘→) means: start the held set, or go to the next set in order on the next bar.

## Validator

All new codes are listed in the spec. The brief's E5xx codes clash with the hold-point checks that already use E500–E504, so the set codes are **E7xx/W7xx**. **Change, why:** to keep the existing codes stable.

| Code | Check |
|---|---|
| E700 | Duplicate set id |
| E701 | Set with no entries |
| E702 | A set's block, transition, hold point or moment doesn't exist |
| E703 | `loop` without a valid `loop_transition_id` (must go from the set's last song to one of its first-block songs) |
| E704 | `next_set` on the last set with no `next_set_id` |
| E705 | `at_time` without a time, or outside the event (before `event.start_time` or more than 24 h after it) |
| E706 | `level_db` outside −18…0 |
| E707 | `entry.technique` not allowed |
| E708 | Performance set with transitions inside it |
| E709 | Unknown set id in `default_set_order`, `start_set_id` or `next_set_id` |
| E710 | `exit_transition_id` doesn't go from this set's last song to the next set's first song |
| W711 | Background set shorter than its slot (until the next `at_time` set), when it doesn't loop |
| W712 | Two sets with the same name |
| W713 | Set no other set can reach (`after_previous` behind a looping or missing set) |

## CLI, demo, tools

- **CLI:** `encore schema` prints the updated schema. `encore info` lists sets. `encore skiptest --sets 200` runs random set changes and checks for clicks, gaps, peaks and loudness jumps of 2 LU or more after removing the `level_db` difference. `encore setrender <file> <out-dir> [--count 10]` renders representative set changes to WAV files.
- **Demo:** Dinner (background, loops saffron → golden → saffron, −8 dB, start set) → Dance party (manual, ends `next_set` into Cake cutting) → Cake cutting (ceremony, `after_previous`, `hold`, `next_set_id: dance`).
- **`make-encore.py`:** accepts a top-level `sets` array (each with its tracks, blocks, start/end/level/entry and loop/exit transitions). The old single-mix plan still works.

## Apps

- **Mac:**
  - **Tonight:** a Sets shelf, set bands in the hero timeline, and The Night showing the selected set.
  - **Now Playing:** a set chip, a Sets popover, and a "Start <set>" transport button when holding.
  - **Playback menu:** "Next Set" ⇧⌘→.
  - **Studio:** a set picker, a set inspector, and moving songs between sets.
  - **Menu bar mini player:** the current set and Next Set.
- **iPhone:**
  - **Home:** a Sets shelf.
  - **Now Playing:** the set name above the title, and a Sets menu.
  - **Queue:** grouped by set.
  - **Live Activity:** shows the set and "Start <next set>".
- **Protocol:** `ClientCommand.goToSet(id, timing)` and `.cancelSetChange`; `ServerMessage.setState(SetState)` and `.setPlan([SetSummary])`.

## Order of work

1. EncoreKit model, coding and `MixSchedule` chain (me).
2. Engine: set changes, loop, level and scheduler (me).
3. In parallel, by helpers:
   - validator and its tests;
   - spec, schema, CLI, demo and `make-encore.py`;
   - Mac UI;
   - iPhone UI, protocol and widgets.
4. Build, test, fuzz, render, screenshots and the guides (me).
