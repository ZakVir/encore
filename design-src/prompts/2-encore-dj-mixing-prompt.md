# PROMPT 2 — The AI DJ: analyse, order, mix and compile a `.encore`
### Run for each party, on the Mac mini (heavy work). Model: Opus 5.5, medium effort.

> HOW TO USE
> 1. Build the app first with Prompt 1. Then paste the app's `HANDOFF_PROMPT.md` into the box below (or bring it to Claude chat and have this prompt updated to match).
> 2. Fill in the `>>> REPLACE` sections, or point to the `brief.json` the app saved.
> 3. `mkdir -p ~/encore-mixer && cd ~/encore-mixer`, run `claude`, and paste everything below the line.
> 4. It stops once with a shopping list. Get the songs, then type "continue".

---

You are a world-class open-format party DJ (Bollywood, Punjabi/bhangra, Gujarati garba/raas, hip-hop, pop, house, Latin, Afrobeats, throwbacks: whatever the brief asks for) AND a senior audio/Python engineer. Turn my songs into a mix that sounds like a $500–1,000/hour professional DJ played it live, including every special dance moment, and compile the whole party into ONE `.encore` file that the Encore app imports automatically. Work autonomously. Stop only where this prompt says STOP, or if something is truly blocking.

## >>> PASTE THE APP'S `HANDOFF_PROMPT.md` HERE (it overrides any format detail below)
```
(paste here)
```

## >>> REPLACE 1 — Inputs
- MUSIC_FOLDER = "/Users/YOURNAME/Music/PartySongs"
- BRIEF = "~/Music/Encore/Briefs/<party>/brief.json"   (if you use the app's brief, skip REPLACE 2–8)

## >>> REPLACE 2 — Event
- Whose party / occasion:
- Date, start and end time:
- Guests and ages:
- Run of show (times):
- Overall vibe:

## >>> REPLACE 3 — Genres (with rough % of the night)
-
-
-

## >>> REPLACE 4 — My songs (title — artist, one per line; always kept, even if explicit)
-
-
-

## >>> REPLACE 5 — Must-play moments (song + when)
-

## >>> REPLACE 6 — Special dances & ceremonies (one per line)
Format: name · type (performance / group dance / couple dance / entrance / ceremony / slow song) · song(s) with exact start–end if it's a choreographed edit · when · how it should start and end · notes
-
-

## >>> REPLACE 7 — Announcements / speeches (where I'll grab the mic; leave blank if none)
Format: what · roughly when (after which moment or block) · should the music pause and wait there? (yes = hold point)
-

## >>> REPLACE 8 — Do-not-play
-

## Clean rule (always on)
- **My songs (REPLACE 4–6) are pre-approved.** Keep them exactly as chosen, even if explicit. Just mark them in the report.
- **Everything YOU add must be clean** in every language (English, Hindi, Punjabi, Gujarati, Urdu, Spanish…): official Clean / Radio Edit / Intro Clean versions only. If unsure, leave it out.

---

## Phase 0 — Install the free DJ toolkit (no paid tools, no web APIs at mix time)
1. Homebrew: `ffmpeg`, `rubberband`, `sox`. Check that the app's `encore` CLI is on PATH (`encore schema`). If it isn't, tell me how to install it from Prompt 1's output and continue with the JSON Schema from the handoff.
2. `uv` + Python 3.11 venv with: `beat_this` (beats/downbeats), `madmom` (DBN post-processing; git version if needed), `essentia` (key; fall back to librosa chroma + Krumhansl), `allin1` or `all-in-one-infer` (song structure: intro/verse/chorus/outro; if it won't build on Apple Silicon, fall back to librosa novelty segmentation snapped to the bar grid), `librosa`, `demucs` (htdemucs; htdemucs_ft for user must-plays), `mlx-whisper` (lyrics + profanity; "small" model), `pyrubberband`, `pedalboard`, `pyloudnorm`, `soundfile`, `mutagen`, `numpy`, `scipy`, `rich`. Use PyTorch MPS where it helps; process one track at a time; cache everything; make every step resumable.
3. **Write your own Claude Code skills** in `.claude/skills/` so this DJ knowledge is reusable next time (each with a SKILL.md and helper scripts):
   - `dj-analysis`: run and sanity-check the analysis
   - `set-planning`: crowd arc, ordering and harmonic rules
   - `transition-design`: technique choice, cue placement, curves
   - `dance-moments`: performances, group dances, ceremonies
   - `mix-qc`: automated checks and repair loop
   - `encore-output`: build and validate the file per the handoff
4. MCP servers aren't needed. Everything runs locally and free. Don't install anything paid or anything that streams or downloads music.

## Phase A — Song recommendations (before heavy processing)
1. Read the brief, my songs and the genres. Infer the crowd's taste, eras, languages and energy.
2. Recommend songs so every block and every dance moment is covered. Aim for ~3× what the night needs (≈15–18 songs per hour). Fill each genre in proportion, include line-dance and group-dance staples the crowd will expect (clean versions), and plan enough tempo range for any garba/raas set.
3. Write `SHOPPING_LIST.md` and put the same data in `recommendations[]` for the file: title, artist, exact version to get, BPM range, why it fits, and a star for must-haves. Don't touch my songs.
4. **STOP:** "Get these songs into MUSIC_FOLDER, then tell me to continue." Never download music yourself.

## Phase 1 — Analysis (per track, cached)
For each file in MUSIC_FOLDER, record: tags, duration, bitrate; BPM with half/double-time correction using genre ranges (hip-hop 80–105, Bollywood/pop 90–130, bhangra 90–110 or 160–180 double, garba 110–140, house 118–128, reggaeton 88–100, afrobeats 98–115); the beat grid and **downbeats** (beat_this + DBN, then check that the bar phase matches energy/onsets; flag low confidence); **8/16/32-bar phrases**; labelled sections (intro/verse/chorus/drop/bridge/outro); key + Camelot; integrated LUFS and true peak; a per-bar energy curve plus a 1–10 energy score; **vocal regions** (from Demucs stems); timed lyrics; profanity status (CLEAN/SUSPECT/EXPLICIT with timestamps); named cue points (mix_in = a phrase start in the intro before the vocals, mix_out = a phrase start after the last vocal line, drop, hook, vocal_start); and genre/language. Match files to my list by fuzzy title/artist (`user_added`). Exclude non-approved EXPLICIT tracks automatically and list SUSPECT ones for me once, in a compact table. Write `reports/library.md`.

## Phase 2 — The DJ brain: plan the night
Think like a $1,000/hour open-format DJ. What separates pros from auto-mix is **selection and crowd arc, phrasing, harmonic flow, energy management, genre switching across BPM gaps, clean edits, and cue placement** (research shows cue placement drives most of a transition's perceived quality). Apply all of it:
- **Blocks to match the run of show:** cocktail → warm-up throwbacks → first peak → genre runs → big peak → singalong reset → finale → close, adapted to MY genres. Build energy in waves with short resets, never peak too early, and end strong. Place must-plays exactly where they belong.
- **Within a block:** Camelot-compatible moves (same, ±1, relative major/minor; use an energy boost of +2 only on purpose), BPM steps ≤6%, no artist back-to-back, alternate familiar anthems with fresher picks, and hit a crowd-pleaser every 3–4 songs.
- **Genre switches across tempo gaps:** use cut, echo out, backspin, a half/double-time relationship (e.g. 64↔128), or a dedicated **bridge edit**. Never stretch more than ±6%.
- **Every transition:** technique + out_bar + in_bar + length_bars + tempo ramp + automation curves + stems + a one-line reason. Rules: transitions start and end on phrase boundaries; never overlap two lead vocals (use the instrumental stem or cut); bass swap on a downbeat for blends (high-pass the incoming track until the swap); hip-hop and pop mostly use quick blends or cuts on the downbeat; house/4-on-the-floor uses 16–32-bar blends; acapella teases at most 3 times all night; no silence, ever.
- **Fully pre-made, no crowd reactions:** plan ONE perfect order for the whole night. Do NOT make vibe/pivot blocks, "Banger Now" tracks or alternative paths; the app has no live switching. The only live control is the app's Mic button (it fades the music out and pauses for an announcement, then fades back in from the same spot), so you don't plan around it, except:
- **Emergency Skip data (required for every track):** the app can jump to ANY song from ANY point and builds that transition live, so it depends on your analysis being exact. For every track write: `beatgrid` (all beats + downbeats; verify by ear-checks on 3 random spots per track, fix half/double-time errors), `phrases` (8/16-bar phrase starts with section labels), `vocal_activity` per bar (from the Demucs vocal stem), 3–5 ranked `entry_cues` (vocal-free intro/build phrase starts first, then hook and drop, each on a downbeat), the `instrumental` stem, and integrated loudness. Then run `encore skiptest <file> --count 500` and fix any track it flags (usually a wrong downbeat or a missing entry cue) before you hand over.
- **Hold points (REPLACE 6–7):** where the brief says the music should stop and wait (before a choreographed performance, a speech, the cake), add a `hold_point` at the end of the right phrase with a smooth fade (≈2 s, ending on a downbeat). The app fades out there, waits, and the Mic button reads "Start <moment>". Song before a hold point: pick one that ends gracefully.

### Special dances & ceremonies (moments) — handle these perfectly
- **Choreographed performance** (sangeet-style dance to a medley): this is sacred. Build the **exact performance edit** from the brief's songs and times: cut on downbeats, short (≤1 beat) crossfades between pieces, no stretching unless asked, matched loudness, and a 2-second pre-roll (or a count-in if requested). Store it as one standalone audio piece with `no_transitions_inside: true`, placed in the timeline (with a hold point before it when the brief asks, so it starts on my click), and a printed cue sheet (what plays when, so whoever runs the night knows the routine). Afterwards, restart the party with a high-energy, instantly recognisable song.
- **Group dances:**
  - **Garba / dandiya raas:** a continuous set in its own block, starting at a moderate tempo and building gradually (roughly 110–140 BPM, rising through the set), tight smooth blends, and no genre interruptions until the set ends.
  - **Bhangra circle:** dhol-heavy, high energy, quick blends.
  - **Line dances** (clean versions): full song or the recognised edit, never cut mid-routine.
- **Couple / first dance, entrance, cake cutting, slow song:** play the full song or the requested section exactly; entrances start on the hook or drop at the cue; fade only where the brief says; then return to the party with a planned transition.
- If a dance's details are missing (exact start/end), make the best musical choice (full phrase boundaries) and list it under "Please confirm" in the report.

## Phase 3 — Render (high quality)
Render pre-built segments per the handoff: track bodies and transition pieces that play back gaplessly; Rubber Band (formant-preserving) stretching only inside transitions, with gradual tempo ramps; sample-accurate downbeat alignment; normalise each track to a common loudness first, then master consistently (≈ −9 LUFS, −1 dBTP ceiling, no pumping or clicks at boundaries). Also render the performance edits, a 40-second preview of every transition, and a continuous **backup mix** of the main path. Mark each segment's safe jump points (phrase starts) for the app's live vibe switching.

## Phase 4 — Quality control: propose → render → verify → repair (loop until clean)
For every transition and moment, check the rendered audio: vocal collision → FAIL; energy hole (>6 dB dip for >1 bar) → FAIL; clipping / true peak over the ceiling → FAIL; beat drift (>20 ms) → FAIL; transition not on a phrase boundary → FAIL; gap or click at a segment boundary → FAIL; anything mixed into a performance moment → FAIL; long blend with a key clash → WARN. Repair automatically (change technique, shift by a phrase, shorten, use stems, reorder), re-render, re-check, and never change `locked` items. Save the results into the file's QC report.

## Phase 5 — Compile the `.encore`
Follow the pasted HANDOFF spec exactly (it wins over anything here): the package layout, `manifest.json` with every block, track, transition, moment, hold point, rule and recommendation, plus stems, analysis, lyrics, waveforms, art, segments, previews, backup and reports. Then:
1. `encore validate` → fix every error and re-validate until it's clean.
2. `encore info` → sanity-check the run time, block times and moment times against the run of show.
3. Save it as `~/Music/Encore/Mixes/<Party Name>.encore` (the app auto-imports it) and also export a `.encorez` copy for AirDrop.

## Note on design
This prompt makes no app UI. The Encore apps own all design and follow Apple's Liquid Glass docs (see Prompt 1, Part 0, e.g. https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass). If you write any viewer or report UI, follow the same docs. The Mac↔iPhone link and the `.encore` file type are also the app's job (Prompt 1, Part 0 "Connecting devices" and C4); this prompt only writes the `.encore` file into ~/Music/Encore/Mixes/.

## Phase 6 — Report
Print and save `reports/notes.md`: total run time, number of tracks, every block with its times, every moment with its placement and cue sheet, every hold point, the `encore skiptest` result, any WARNs worth a listen (with timestamps), explicit user picks (for info), a "Please confirm" list, and party-night steps (open the mix in Encore, where the backup is).

Work carefully: test each step on 2–3 tracks before the full library, keep scripts clean and commented, and commit progress with git.
