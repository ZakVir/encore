#!/usr/bin/env python3
"""Turn a mix plan (mix.json) plus audio files into a .encore package.

Usage: python3 make_encore.py mix.json "Out Name.encore"
Only uses the Python standard library. Audio analysis (BPM, first downbeat, key,
phrases, vocals) must already be in mix.json; this script only writes the format.

Two plan shapes:
  * one mix: top-level "blocks"  -> format v1, top-level "timeline"
  * an event with song sets: top-level "sets" -> format v2 (see docs/examples/sets.json)
"""
import json, os, shutil, sys
from datetime import datetime, timezone

plan_path, out = sys.argv[1], sys.argv[2]
plan = json.load(open(plan_path))
base = os.path.dirname(os.path.abspath(plan_path))
if os.path.exists(out):
    sys.exit(f"{out} already exists")
os.makedirs(os.path.join(out, "tracks"))

def r3(x):
    return round(x, 3)

tracks = {}
for t in plan["tracks"]:
    tid = t["id"]
    ext = os.path.splitext(t["audio"])[1]
    rel = f"tracks/{tid}{ext}"
    shutil.copy(os.path.join(base, t["audio"]), os.path.join(out, rel))

    bpb = t.get("beats_per_bar", 4)
    beat = 60.0 / t["bpm"]
    first = t.get("first_downbeat", 0.0)
    beats, x = [], first
    while x < t["duration"] - 1e-6:
        beats.append(r3(x))
        x += beat
    downbeats = beats[::bpb]
    bars = len(downbeats)

    # Phrases: given, or 8-bar blocks.
    phrases = t.get("phrases") or [
        {"start_bar": b, "bars": min(8, bars - b + 1), "label": "intro" if b == 1 else "verse"}
        for b in range(1, bars + 1, 8)
    ]
    starts = [p["start_bar"] for p in phrases]
    vocal = t.get("vocal_activity") or [0.0] * bars

    def at(bar):
        return downbeats[bar - 1]

    # 3–5 entry cues on phrase starts, vocal-free first.
    ranked = sorted(starts, key=lambda b: (vocal[b - 1] > 0.3, b))[:5]
    labels = {p["start_bar"]: p["label"] for p in phrases}
    entry_cues = [
        {"rank": i + 1, "bar": b, "time": at(b), "label": labels[b].replace("_", " ").title(),
         "vocal_free": vocal[b - 1] <= 0.3}
        for i, b in enumerate(ranked)
    ]

    tracks[tid] = {
        "id": tid, "title": t["title"], "artist": t["artist"],
        "duration": t["duration"], "bpm": t["bpm"], "bpm_confidence": t.get("bpm_confidence", 0.9),
        "key": t["key"], "camelot": t["camelot"], "energy": t["energy"],
        "genre": t.get("genre", "Unknown"), "language": t.get("language", "en"),
        "clean_status": t.get("clean_status", "CLEAN"),
        "user_added": t.get("user_added", False), "must_play": t.get("must_play", False),
        "file": rel,
        "cue_points": [{"name": "mix_in", "time": at(1), "bar": 1}],
        "beatgrid": {"beats": beats, "downbeats": downbeats, "beats_per_bar": bpb},
        "phrases": phrases,
        "vocal_activity": vocal,
        "entry_cues": entry_cues,
    }

def make_transition(tr, default_id):
    length = tr.get("length_bars", 8)
    return {
        "id": tr.get("id", default_id), "from": tr["from"], "to": tr["to"],
        "technique": tr.get("technique", "blend"),
        "out_bar": tr["out_bar"], "in_bar": tr["in_bar"], "length_bars": length,
        "automation": tr.get("automation", {
            "vol_out": [{"t": 0, "v": 1}, {"t": 1, "v": 0}],
            "vol_in": [{"t": 0, "v": 0}, {"t": 1, "v": 1}],
            "low_out": [{"t": 0, "v": 1}, {"t": 0.5, "v": 0}, {"t": 1, "v": 0}],
            "low_in": [{"t": 0, "v": 0}, {"t": 0.5, "v": 1}, {"t": 1, "v": 1}],
        }),
        "stems": {"outgoing": "full", "incoming": "full"},
        "reason": tr.get("reason", ""),
        "qc": {"status": "UNCHECKED", "notes": []},
        "locked": False, "dirty": True,
    }

transitions = []
for i, tr in enumerate(plan.get("transitions", []), 1):
    transitions.append(make_transition(tr, f"tr-{i:02d}"))
by_pair = {(t["from"], t["to"]): t["id"] for t in transitions}

if "sets" not in plan:
    timeline, clock = [], 0.0
    for bi, block in enumerate(plan["blocks"], 1):
        ids = block["tracks"]
        tids = [by_pair[p] for p in zip(ids, ids[1:])]
        nxt = plan["blocks"][bi]["tracks"][0] if bi < len(plan["blocks"]) else None
        if nxt and (ids[-1], nxt) in by_pair:
            tids.append(by_pair[(ids[-1], nxt)])   # hand-off into the next block goes last
        timeline.append({"id": block.get("id", f"b-{bi}"), "name": block["name"], "kind": "main",
                         "planned_start": r3(clock), "entries": [{"track_id": x} for x in ids],
                         "transition_ids": tids})
        clock += sum(tracks[x]["duration"] for x in ids)

    manifest = {
        "format": "encore", "version": 1,
        "created_by": {"tool": plan.get("tool", "my-ai-dj"), "model": plan.get("model")},
        "created_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "event": plan["event"] | {"run_of_show": plan["event"].get("run_of_show", [])},
        "tracks": tracks, "timeline": timeline, "transitions": transitions,
        "moments": [], "hold_points": [],
        "rules": {"user_picks_always_allowed": True, "additions_must_be_clean": True, "lyric_blur": True,
                  "no_same_artist_back_to_back": True, "max_stretch_percent": 6},
        "recommendations": [],
        "render": {"loudness_target_lufs": -9, "true_peak_ceiling_dbtp": -1, "sample_rate": 44100,
                   "valid_segments": [], "segment_chain": []},
    }

else:
    # ---- Format v2: an event with several sets ------------------------------------------------
    def ensure_transition(spec, set_id, kind, default_from, default_to):
        """A transition given inline or by id; inline ones are added to `transitions` once per from/to pair."""
        if isinstance(spec, str):
            if not any(t["id"] == spec for t in transitions):
                sys.exit(f"set {set_id}: {kind} transition \"{spec}\" is not in the top-level transitions")
            return spec
        spec = dict(spec)
        spec.setdefault("from", default_from)
        spec.setdefault("to", default_to)
        for existing in transitions:
            if existing["from"] == spec["from"] and existing["to"] == spec["to"]:
                return existing["id"]
        if "id" not in spec:
            spec["id"] = f"tr-{len(transitions) + 1:02d}"
        transitions.append(make_transition(spec, spec["id"]))
        return spec["id"]

    plan_sets = plan["sets"]
    set_order = plan.get("default_set_order") or [s["id"] for s in plan_sets]
    first_tracks = {}
    for st in plan_sets:
        blocks_in = st.get("blocks") or [{"name": st["name"], "tracks": st["tracks"]}]
        first_tracks[st["id"]] = blocks_in[0]["tracks"][0]

    def next_set_of(set_id, end):
        if end.get("next_set_id"):
            return end["next_set_id"]
        if set_id in set_order and set_order.index(set_id) + 1 < len(set_order):
            return set_order[set_order.index(set_id) + 1]
        return None

    sets = []
    for st in plan_sets:
        sid = st["id"]
        shorthand = "blocks" not in st
        blocks_in = [{"name": st["name"], "tracks": st["tracks"]}] if shorthand else st["blocks"]
        end_in = dict(st.get("end") or {"mode": "stop"})
        mode = end_in.get("mode", "stop")
        last_track = blocks_in[-1]["tracks"][-1]

        # Loop and exit transitions: inline specs or ids from the top-level list.
        loop_spec = end_in.get("loop_transition") or end_in.get("loop_transition_id")
        exit_spec = end_in.get("exit_transition") or end_in.get("exit_transition_id")
        loop_id = exit_id = None
        if loop_spec:
            loop_id = ensure_transition(loop_spec, sid, "loop", last_track, blocks_in[0]["tracks"][0])
        nxt = next_set_of(sid, end_in)
        if exit_spec:
            exit_id = ensure_transition(exit_spec, sid, "exit", last_track, first_tracks.get(nxt))
        by_pair = {(t["from"], t["to"]): t["id"] for t in transitions}

        timeline, clock = [], 0.0
        for bi, block in enumerate(blocks_in, 1):
            ids = block["tracks"]
            tids = []
            for pair in zip(ids, ids[1:]):
                if pair in by_pair:
                    tids.append(by_pair[pair])
                else:
                    print(f"note: set {sid}: no transition listed for {pair[0]} -> {pair[1]} (they play back to back)",
                          file=sys.stderr)
            if bi < len(blocks_in):
                handoff = (ids[-1], blocks_in[bi]["tracks"][0])
                if handoff in by_pair:
                    tids.append(by_pair[handoff])   # hand-off into the next block goes last
            elif exit_id:
                tids.append(exit_id)                # the set's exit transition goes last in its last block
            bid = block.get("id") or (f"b-{sid}" if shorthand else f"b-{sid}-{bi}")
            timeline.append({"id": bid, "name": block["name"], "kind": "main",
                             "planned_start": r3(clock), "entries": [{"track_id": x} for x in ids],
                             "transition_ids": tids})
            clock += sum(tracks[x]["duration"] for x in ids)

        end = {"mode": mode}
        if loop_id:
            end["loop_transition_id"] = loop_id
        if exit_id:
            end["exit_transition_id"] = exit_id
        if end_in.get("next_set_id"):
            end["next_set_id"] = end_in["next_set_id"]
        if end_in.get("fade_out_seconds") is not None:
            end["fade_out_seconds"] = end_in["fade_out_seconds"]
        start_in = st.get("start") or {"mode": "manual"}
        start = {"mode": start_in.get("mode", "manual")}
        if start_in.get("time"):
            start["time"] = start_in["time"]
        entry_in = st.get("entry") or {}
        entry = {"technique": entry_in.get("technique", "quick_blend"), "timing": entry_in.get("timing", "next_bar"),
                 "length_bars": entry_in.get("length_bars", 2), "entry_cue_rank": entry_in.get("entry_cue_rank", 1)}
        out_set = {"id": sid, "name": st["name"], "kind": st.get("kind", "dance")}
        if st.get("art"):
            out_set["art"] = st["art"]
        out_set.update({"timeline": timeline, "start": start, "end": end,
                        "level_db": st.get("level_db", 0), "entry": entry})
        sets.append(out_set)

    manifest = {
        "format": "encore", "version": 2,
        "created_by": {"tool": plan.get("tool", "my-ai-dj"), "model": plan.get("model")},
        "created_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "event": plan["event"] | {"run_of_show": plan["event"].get("run_of_show", [])},
        "tracks": tracks, "sets": sets, "transitions": transitions,
        "moments": [], "hold_points": [],
        "rules": {"user_picks_always_allowed": True, "additions_must_be_clean": True, "lyric_blur": True,
                  "no_same_artist_back_to_back": True, "max_stretch_percent": 6},
        "recommendations": [],
        "render": {"loudness_target_lufs": -9, "true_peak_ceiling_dbtp": -1, "sample_rate": 44100,
                   "valid_segments": [], "segment_chain": []},
    }
    if plan.get("default_set_order"):
        manifest["default_set_order"] = plan["default_set_order"]
    if plan.get("start_set_id"):
        manifest["start_set_id"] = plan["start_set_id"]

if manifest["created_by"]["model"] is None:
    del manifest["created_by"]["model"]
json.dump(manifest, open(os.path.join(out, "manifest.json"), "w"), indent=2)
print(f"Wrote {out}. Now run: encore validate \"{out}\"")
