#!/usr/bin/env python3
"""Turn a mix plan (mix.json) plus audio files into a .encore package.

Usage: python3 make_encore.py mix.json "Out Name.encore"
Only uses the Python standard library. Audio analysis (BPM, first downbeat, key,
phrases, vocals) must already be in mix.json; this script only writes the format.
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

transitions = []
for i, tr in enumerate(plan["transitions"], 1):
    length = tr.get("length_bars", 8)
    transitions.append({
        "id": tr.get("id", f"tr-{i:02d}"), "from": tr["from"], "to": tr["to"],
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
    })
by_pair = {(t["from"], t["to"]): t["id"] for t in transitions}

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
if manifest["created_by"]["model"] is None:
    del manifest["created_by"]["model"]
json.dump(manifest, open(os.path.join(out, "manifest.json"), "w"), indent=2)
print(f"Wrote {out}. Now run: encore validate \"{out}\"")
