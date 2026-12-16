// Generated from Format/encore.schema.json — keep identical (a test checks). Embedded so `encore schema` works
// wherever the program is copied, without its resource bundle beside it.
enum EmbeddedSchema {
    static let json = #"""
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "https://encore.app/schema/v2/manifest.json",
  "title": "Encore Mix Manifest",
  "description": "The single source of truth inside a .encore package (manifest.json). Field names on disk are snake_case.",
  "type": "object",
  "additionalProperties": true,
  "required": [
    "format",
    "version",
    "created_by",
    "created_at",
    "event",
    "tracks",
    "transitions",
    "moments",
    "hold_points",
    "rules",
    "recommendations",
    "render"
  ],
  "oneOf": [
    {
      "required": ["timeline"],
      "title": "v1: a single top-level timeline (loads as one set, \"Main\")"
    },
    {
      "required": ["sets"],
      "title": "v2: one or more sets"
    }
  ],
  "properties": {
    "format": {
      "type": "string",
      "const": "encore",
      "description": "Format identifier. Always \"encore\"."
    },
    "version": {
      "type": "integer",
      "minimum": 1,
      "maximum": 2,
      "description": "Manifest schema version (1 = a single timeline, 2 = song sets; currently 2)."
    },
    "created_by": {
      "$ref": "#/$defs/CreatedBy",
      "description": "Tool and model metadata describing what produced this manifest."
    },
    "created_at": {
      "type": "string",
      "format": "date-time",
      "description": "ISO 8601 creation timestamp."
    },
    "event": {
      "$ref": "#/$defs/Event",
      "description": "Event metadata and run of show."
    },
    "tracks": {
      "type": "object",
      "description": "Dictionary of tracks keyed by track id.",
      "additionalProperties": {
        "$ref": "#/$defs/Track"
      }
    },
    "timeline": {
      "type": "array",
      "description": "v1 only: ordered list of blocks forming the main path of the night. Loads as one set (\"Main\"); use exactly one of timeline or sets.",
      "items": {
        "$ref": "#/$defs/Block"
      }
    },
    "sets": {
      "type": "array",
      "description": "v2: the event's mixes (song sets) in run-of-show order. Use exactly one of timeline or sets.",
      "items": {
        "$ref": "#/$defs/MixSet"
      }
    },
    "default_set_order": {
      "type": "array",
      "description": "Set ids in the order the night moves through them (omit = the order of sets).",
      "items": {
        "type": "string"
      }
    },
    "start_set_id": {
      "type": "string",
      "description": "The set the night starts with (omit = the first set in order)."
    },
    "transitions": {
      "type": "array",
      "description": "Planned transitions between tracks.",
      "items": {
        "$ref": "#/$defs/Transition"
      }
    },
    "moments": {
      "type": "array",
      "description": "Special dances, performances, and ceremonies.",
      "items": {
        "$ref": "#/$defs/Moment"
      }
    },
    "hold_points": {
      "type": "array",
      "description": "Planned fade-and-pause points before moments or announcements.",
      "items": {
        "$ref": "#/$defs/HoldPoint"
      }
    },
    "rules": {
      "$ref": "#/$defs/Rules",
      "description": "Clean-version, lyric blur, artist spacing, and time-stretch rules."
    },
    "recommendations": {
      "type": "array",
      "description": "Shopping list of recommended tracks to acquire.",
      "items": {
        "$ref": "#/$defs/Recommendation"
      }
    },
    "render": {
      "$ref": "#/$defs/RenderInfo",
      "description": "Loudness targets, sample rate, valid pre-rendered segments, and gapless segment chain."
    }
  },
  "$defs": {
    "CreatedBy": {
      "type": "object",
      "description": "Tool and model that generated the manifest.",
      "required": ["tool"],
      "properties": {
        "tool": {
          "type": "string",
          "description": "Name of the authoring tool."
        },
        "model": {
          "type": "string",
          "description": "Optional AI model identifier used during mixing."
        },
        "tool_version": {
          "type": "string",
          "description": "Optional version string of the authoring tool."
        }
      }
    },
    "Event": {
      "type": "object",
      "description": "Event details and run of show.",
      "required": ["name", "date", "timezone", "run_of_show"],
      "properties": {
        "name": {
          "type": "string",
          "description": "Display name of the event."
        },
        "date": {
          "type": "string",
          "description": "ISO date, yyyy-MM-dd."
        },
        "timezone": {
          "type": "string",
          "description": "IANA identifier, e.g. America/Chicago."
        },
        "venue": {
          "type": "string",
          "description": "Optional venue name."
        },
        "start_time": {
          "type": "string",
          "description": "Local start time of the mix, HH:mm."
        },
        "run_of_show": {
          "type": "array",
          "description": "Ordered schedule items for the event.",
          "items": {
            "$ref": "#/$defs/RunOfShowItem"
          }
        }
      }
    },
    "RunOfShowItem": {
      "type": "object",
      "description": "A single scheduled milestone in the event run of show.",
      "required": ["time", "label"],
      "properties": {
        "time": {
          "type": "string",
          "description": "Local time, HH:mm."
        },
        "label": {
          "type": "string",
          "description": "Description of the scheduled item."
        }
      }
    },
    "Rules": {
      "type": "object",
      "description": "Mixing and playback policy rules.",
      "required": [
        "user_picks_always_allowed",
        "additions_must_be_clean",
        "lyric_blur",
        "no_same_artist_back_to_back",
        "max_stretch_percent"
      ],
      "properties": {
        "user_picks_always_allowed": {
          "type": "boolean",
          "description": "Songs the user picked are always kept, even if explicit."
        },
        "additions_must_be_clean": {
          "type": "boolean",
          "description": "Anything the AI DJ adds must be CLEAN."
        },
        "lyric_blur": {
          "type": "boolean",
          "description": "Whether profanity spans are blurred in the on-screen lyrics view."
        },
        "no_same_artist_back_to_back": {
          "type": "boolean",
          "description": "Prevent scheduling two consecutive tracks by the same artist."
        },
        "max_stretch_percent": {
          "type": "number",
          "description": "Maximum allowed tempo time-stretch percentage."
        }
      }
    },
    "RecommendationStatus": {
      "type": "string",
      "enum": ["in_folder", "missing"],
      "description": "Whether a recommended track is present in the music folder or still missing."
    },
    "Recommendation": {
      "type": "object",
      "description": "A recommended track for the shopping list.",
      "required": ["id", "title", "artist", "version", "why", "star", "status"],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique recommendation identifier."
        },
        "title": {
          "type": "string",
          "description": "Track title."
        },
        "artist": {
          "type": "string",
          "description": "Track artist."
        },
        "version": {
          "type": "string",
          "description": "The exact version to get, e.g. \"Clean / Radio Edit\"."
        },
        "bpm_low": {
          "type": "number",
          "description": "Optional lower bound of the target BPM range."
        },
        "bpm_high": {
          "type": "number",
          "description": "Optional upper bound of the target BPM range."
        },
        "why": {
          "type": "string",
          "description": "Reason this track fits the mix."
        },
        "star": {
          "type": "boolean",
          "description": "Whether the recommendation is starred as high priority."
        },
        "status": {
          "$ref": "#/$defs/RecommendationStatus",
          "description": "Availability status in the user's music folder."
        },
        "block_id": {
          "type": "string",
          "description": "Optional target block id where this recommendation fits."
        }
      }
    },
    "RenderInfo": {
      "type": "object",
      "description": "Audio rendering targets and pre-rendered segment cache state.",
      "required": [
        "loudness_target_lufs",
        "true_peak_ceiling_dbtp",
        "sample_rate",
        "valid_segments",
        "segment_chain"
      ],
      "properties": {
        "loudness_target_lufs": {
          "type": "number",
          "description": "Target integrated loudness in LUFS (e.g. -9)."
        },
        "true_peak_ceiling_dbtp": {
          "type": "number",
          "description": "True peak limiter ceiling in dBTP (e.g. -1)."
        },
        "sample_rate": {
          "type": "integer",
          "description": "Output sample rate in Hz (e.g. 44100)."
        },
        "valid_segments": {
          "type": "array",
          "description": "Segment ids under segments/ that match the current manifest. Anything else is dirty.",
          "items": {
            "type": "string"
          }
        },
        "segment_chain": {
          "type": "array",
          "description": "Ordered segment chain for gapless playback of the main path.",
          "items": {
            "$ref": "#/$defs/Segment"
          }
        }
      }
    },
    "SegmentKind": {
      "type": "string",
      "enum": ["body", "transition", "moment"],
      "description": "Role of a pre-rendered audio segment."
    },
    "Segment": {
      "type": "object",
      "description": "A pre-rendered audio piece (segments/<id>.flac). A cache: rebuildable from the manifest.",
      "required": ["id", "kind", "file", "mix_start", "duration", "source"],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique segment identifier."
        },
        "kind": {
          "$ref": "#/$defs/SegmentKind",
          "description": "Segment kind: body, transition, or moment."
        },
        "file": {
          "type": "string",
          "description": "Package-relative path to the segment audio file."
        },
        "mix_start": {
          "type": "number",
          "description": "Start of this segment on the mix timeline, in seconds."
        },
        "duration": {
          "type": "number",
          "description": "Duration of this segment, in seconds."
        },
        "source": {
          "type": "string",
          "description": "Track or transition or moment id this segment renders."
        }
      }
    },
    "CleanStatus": {
      "type": "string",
      "enum": ["CLEAN", "SUSPECT", "EXPLICIT"],
      "description": "Lyrical cleanliness classification for a track."
    },
    "Track": {
      "type": "object",
      "description": "A track in the mix library, including audio paths, musical analysis, and Emergency Skip data.",
      "required": [
        "id",
        "title",
        "artist",
        "duration",
        "bpm",
        "bpm_confidence",
        "key",
        "camelot",
        "energy",
        "genre",
        "language",
        "clean_status",
        "user_added",
        "must_play",
        "file",
        "cue_points",
        "beatgrid",
        "phrases",
        "vocal_activity",
        "entry_cues"
      ],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique track identifier (matches its key in manifest.tracks)."
        },
        "title": {
          "type": "string",
          "description": "Track title."
        },
        "artist": {
          "type": "string",
          "description": "Track artist."
        },
        "album": {
          "type": "string",
          "description": "Optional album name."
        },
        "duration": {
          "type": "number",
          "description": "Seconds."
        },
        "bpm": {
          "type": "number",
          "description": "Tempo in beats per minute."
        },
        "bpm_confidence": {
          "type": "number",
          "description": "Confidence score for the analysed BPM."
        },
        "key": {
          "type": "string",
          "description": "Musical key, e.g. \"A minor\"."
        },
        "camelot": {
          "type": "string",
          "description": "Camelot code, e.g. \"8A\"."
        },
        "energy": {
          "type": "integer",
          "minimum": 1,
          "maximum": 10,
          "description": "Energy level, 1-10."
        },
        "genre": {
          "type": "string",
          "description": "Primary genre."
        },
        "language": {
          "type": "string",
          "description": "ISO language code (e.g. \"en\")."
        },
        "clean_status": {
          "$ref": "#/$defs/CleanStatus",
          "description": "Cleanliness classification."
        },
        "user_added": {
          "type": "boolean",
          "description": "True if the user supplied or requested this track."
        },
        "must_play": {
          "type": "boolean",
          "description": "True if this track is marked must-play."
        },
        "loudness_lufs": {
          "type": "number",
          "description": "Integrated loudness of file, LUFS."
        },
        "file": {
          "type": "string",
          "description": "Package-relative path to the loudness-matched track audio."
        },
        "stems": {
          "$ref": "#/$defs/Stems",
          "description": "Optional package-relative paths to separated audio stems."
        },
        "analysis": {
          "type": "string",
          "description": "Optional package-relative path to detailed analysis JSON."
        },
        "lyrics": {
          "type": "string",
          "description": "Optional package-relative path to timed lyrics JSON."
        },
        "waveform": {
          "type": "string",
          "description": "Optional package-relative path to waveform peaks JSON."
        },
        "art": {
          "type": "string",
          "description": "Optional package-relative path to album artwork."
        },
        "cue_points": {
          "type": "array",
          "description": "Named cue points within the track.",
          "items": {
            "$ref": "#/$defs/CuePoint"
          }
        },
        "beatgrid": {
          "$ref": "#/$defs/Beatgrid",
          "description": "Beat and downbeat timestamps for beat-accurate transitions and Emergency Skip."
        },
        "phrases": {
          "type": "array",
          "description": "Musical phrase boundaries and section labels.",
          "items": {
            "$ref": "#/$defs/Phrase"
          }
        },
        "vocal_activity": {
          "type": "array",
          "description": "One value per bar, 0 (no vocals) ... 1 (lead vocal), from the vocal stem.",
          "items": {
            "type": "number",
            "minimum": 0,
            "maximum": 1
          }
        },
        "entry_cues": {
          "type": "array",
          "description": "3-5 ranked places a skip may land, best first.",
          "items": {
            "$ref": "#/$defs/EntryCue"
          }
        }
      }
    },
    "Stems": {
      "type": "object",
      "description": "Package-relative paths to separated stem audio files.",
      "properties": {
        "vocals": {
          "type": "string",
          "description": "Package-relative path to the vocals stem."
        },
        "drums": {
          "type": "string",
          "description": "Package-relative path to the drums stem."
        },
        "bass": {
          "type": "string",
          "description": "Package-relative path to the bass stem."
        },
        "other": {
          "type": "string",
          "description": "Package-relative path to the other instruments stem."
        },
        "instrumental": {
          "type": "string",
          "description": "Everything except vocals. Needed to drop vocals out instantly during a skip."
        }
      }
    },
    "CuePoint": {
      "type": "object",
      "description": "A named cue point inside a track.",
      "required": ["name", "time"],
      "properties": {
        "name": {
          "type": "string",
          "description": "Cue point name: mix_in, mix_out, drop, vocal_start, hook, etc."
        },
        "time": {
          "type": "number",
          "description": "Timestamp in seconds."
        },
        "bar": {
          "type": "integer",
          "description": "Optional 1-based bar number."
        }
      }
    },
    "Beatgrid": {
      "type": "object",
      "description": "Beat and downbeat grid for a track.",
      "required": ["beats", "downbeats", "beats_per_bar"],
      "properties": {
        "beats": {
          "type": "array",
          "description": "Every beat, seconds, ascending.",
          "items": {
            "type": "number"
          }
        },
        "downbeats": {
          "type": "array",
          "description": "Every downbeat (bar start), seconds, ascending. Bar 1 = downbeats[0].",
          "items": {
            "type": "number"
          }
        },
        "beats_per_bar": {
          "type": "integer",
          "minimum": 1,
          "description": "Number of beats per bar (typically 4)."
        }
      }
    },
    "PhraseLabel": {
      "type": "string",
      "enum": [
        "intro",
        "verse",
        "pre_chorus",
        "chorus",
        "drop",
        "breakdown",
        "build",
        "bridge",
        "outro",
        "instrumental"
      ],
      "description": "Musical section label for a phrase."
    },
    "Phrase": {
      "type": "object",
      "description": "A musical phrase starting on a 1-based bar.",
      "required": ["start_bar", "bars", "label"],
      "properties": {
        "start_bar": {
          "type": "integer",
          "minimum": 1,
          "description": "1-based bar where the phrase starts."
        },
        "bars": {
          "type": "integer",
          "minimum": 1,
          "description": "Length of the phrase in bars."
        },
        "label": {
          "$ref": "#/$defs/PhraseLabel",
          "description": "Section label for the phrase."
        }
      }
    },
    "EntryCue": {
      "type": "object",
      "description": "A ranked landing point for Emergency Skip.",
      "required": ["rank", "bar", "time", "label", "vocal_free"],
      "properties": {
        "rank": {
          "type": "integer",
          "minimum": 1,
          "description": "Priority rank (1 = best)."
        },
        "bar": {
          "type": "integer",
          "minimum": 1,
          "description": "1-based bar where the entry cue begins."
        },
        "time": {
          "type": "number",
          "description": "Timestamp in seconds."
        },
        "label": {
          "type": "string",
          "description": "Human-readable label (e.g. intro, first hook, drop)."
        },
        "vocal_free": {
          "type": "boolean",
          "description": "Whether this entry point starts without lead vocals."
        }
      }
    },
    "BlockKind": {
      "type": "string",
      "enum": ["main", "moment"],
      "description": "Whether a timeline block is a regular mix block or a special moment block."
    },
    "Block": {
      "type": "object",
      "description": "An ordered section of the night's timeline.",
      "required": ["id", "name", "kind", "planned_start", "entries", "transition_ids"],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique block identifier."
        },
        "name": {
          "type": "string",
          "description": "Display name of the block."
        },
        "kind": {
          "$ref": "#/$defs/BlockKind",
          "description": "Block kind: main or moment."
        },
        "planned_start": {
          "type": "number",
          "description": "Planned start, seconds from the start of the mix."
        },
        "energy_target": {
          "type": "integer",
          "minimum": 1,
          "maximum": 10,
          "description": "Optional energy target, 1-10."
        },
        "entries": {
          "type": "array",
          "description": "Ordered track entries in this block.",
          "items": {
            "$ref": "#/$defs/BlockEntry"
          }
        },
        "transition_ids": {
          "type": "array",
          "description": "Transition ids between consecutive entries (count = entries.count - 1), plus optionally the transition out of this block into the next one, last.",
          "items": {
            "type": "string"
          }
        },
        "moment_id": {
          "type": "string",
          "description": "Set when kind == \"moment\"."
        }
      }
    },
    "BlockEntry": {
      "type": "object",
      "description": "A single track entry inside a timeline block.",
      "required": ["track_id"],
      "properties": {
        "track_id": {
          "type": "string",
          "description": "Key in manifest.tracks."
        },
        "play_from": {
          "type": "number",
          "description": "Seconds into the track where it starts playing (omit = from the mix-in point / start)."
        },
        "play_to": {
          "type": "number",
          "description": "Seconds into the track where it stops (omit = to the mix-out point / end)."
        },
        "cuts": {
          "type": "array",
          "description": "Sections left out of the middle (playlist sets only): playback jumps from each cut's from to its to.",
          "items": {
            "type": "object",
            "required": ["from", "to"],
            "properties": {
              "from": { "type": "number", "minimum": 0, "description": "Track seconds where the cut starts." },
              "to": { "type": "number", "minimum": 0, "description": "Track seconds where playback picks up again." }
            }
          }
        },
        "fade_out_seconds": {
          "type": "number",
          "minimum": 0,
          "description": "Fade over the song's last seconds (playlist sets only; omit or 0 = ends as is)."
        },
        "mutes": {
          "type": "array",
          "description": "Moments silenced in place, e.g. explicit words (track seconds). Unlike cuts the song keeps its length. Works in mix and playlist sets.",
          "items": {
            "type": "object",
            "required": ["from", "to"],
            "properties": {
              "from": { "type": "number", "minimum": 0, "description": "Track seconds where the silence starts." },
              "to": { "type": "number", "minimum": 0, "description": "Track seconds where the sound comes back." }
            }
          }
        }
      }
    },
    "Technique": {
      "type": "string",
      "enum": [
        "blend",
        "quick_blend",
        "cut",
        "echo_out",
        "filter_sweep",
        "vocal_drop",
        "acapella_tease",
        "backspin",
        "brake",
        "bridge_edit",
        "fade"
      ],
      "description": "DJ transition technique."
    },
    "AutomationLane": {
      "type": "string",
      "enum": [
        "vol_out",
        "vol_in",
        "low_out",
        "low_in",
        "mid",
        "high",
        "hp_in",
        "lp_out",
        "fx_send",
        "echo_feedback"
      ],
      "description": "Automation lane names. Values are normalised 0-1 over normalised 0-1 transition time."
    },
    "CurvePoint": {
      "type": "object",
      "description": "A normalised automation curve control point.",
      "required": ["t", "v"],
      "properties": {
        "t": {
          "type": "number",
          "minimum": 0,
          "maximum": 1,
          "description": "Normalised transition time (0 to 1)."
        },
        "v": {
          "type": "number",
          "minimum": 0,
          "maximum": 1,
          "description": "Normalised parameter value (0 to 1)."
        }
      }
    },
    "TempoPlanCurve": {
      "type": "string",
      "enum": ["none", "linear", "s_curve"],
      "description": "Interpolation curve for a tempo ramp."
    },
    "TempoPlan": {
      "type": "object",
      "description": "Tempo-matching and ramp-back plan for a transition or group dance.",
      "required": ["from_bpm", "to_bpm", "curve", "ramp_back_bars"],
      "properties": {
        "from_bpm": {
          "type": "number",
          "description": "Starting tempo in BPM."
        },
        "to_bpm": {
          "type": "number",
          "description": "Target tempo in BPM."
        },
        "curve": {
          "$ref": "#/$defs/TempoPlanCurve",
          "description": "Tempo ramp curve shape."
        },
        "ramp_back_bars": {
          "type": "integer",
          "minimum": 0,
          "description": "Bars after the outgoing track is gone over which the incoming returns to its natural tempo."
        }
      }
    },
    "StemSource": {
      "type": "string",
      "enum": ["full", "instrumental", "acapella"],
      "description": "Which stem source to use for a deck during a transition."
    },
    "StemChoice": {
      "type": "object",
      "description": "Stem selection for outgoing and incoming tracks during a transition.",
      "required": ["outgoing", "incoming"],
      "properties": {
        "outgoing": {
          "$ref": "#/$defs/StemSource",
          "description": "Stem source for the outgoing track."
        },
        "incoming": {
          "$ref": "#/$defs/StemSource",
          "description": "Stem source for the incoming track."
        }
      }
    },
    "QCStatus": {
      "type": "string",
      "enum": ["PASS", "WARN", "FAIL", "UNCHECKED"],
      "description": "Quality-check result status."
    },
    "QCResult": {
      "type": "object",
      "description": "Quality-check outcome for a transition.",
      "required": ["status", "notes"],
      "properties": {
        "status": {
          "$ref": "#/$defs/QCStatus",
          "description": "QC pass/warn/fail/unchecked status."
        },
        "notes": {
          "type": "array",
          "description": "Diagnostic notes from QC.",
          "items": {
            "type": "string"
          }
        }
      }
    },
    "Transition": {
      "type": "object",
      "description": "A planned transition between two tracks.",
      "required": [
        "id",
        "from",
        "to",
        "technique",
        "out_bar",
        "in_bar",
        "length_bars",
        "automation",
        "stems",
        "reason",
        "qc",
        "locked",
        "dirty"
      ],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique transition identifier."
        },
        "from": {
          "type": "string",
          "description": "Outgoing track id."
        },
        "to": {
          "type": "string",
          "description": "Incoming track id."
        },
        "technique": {
          "$ref": "#/$defs/Technique",
          "description": "Transition technique."
        },
        "out_bar": {
          "type": "integer",
          "minimum": 1,
          "description": "1-based bar in the outgoing track where the transition starts."
        },
        "in_bar": {
          "type": "integer",
          "minimum": 1,
          "description": "1-based bar in the incoming track that lines up with out_bar."
        },
        "length_bars": {
          "type": "integer",
          "minimum": 1,
          "description": "Length of the transition in bars."
        },
        "tempo_plan": {
          "$ref": "#/$defs/TempoPlan",
          "description": "Optional tempo ramp plan."
        },
        "automation": {
          "type": "object",
          "description": "Automation curves keyed by lane name (vol_out, vol_in, low_out, low_in, mid, high, hp_in, lp_out, fx_send, echo_feedback).",
          "propertyNames": {
            "$ref": "#/$defs/AutomationLane"
          },
          "additionalProperties": {
            "type": "array",
            "items": {
              "$ref": "#/$defs/CurvePoint"
            }
          }
        },
        "stems": {
          "$ref": "#/$defs/StemChoice",
          "description": "Stem choices for outgoing and incoming decks."
        },
        "reason": {
          "type": "string",
          "description": "Why this transition technique and placement were chosen."
        },
        "qc": {
          "$ref": "#/$defs/QCResult",
          "description": "Quality-check result."
        },
        "locked": {
          "type": "boolean",
          "description": "Whether the transition is locked against automatic changes."
        },
        "segment_id": {
          "type": "string",
          "description": "Optional pre-rendered segment id."
        },
        "baked_into": {
          "type": "array",
          "items": { "enum": ["outgoing", "incoming"] },
          "uniqueItems": true,
          "description": "Tracks whose audio files already contain this transition's effects. Moving out_bar (outgoing) or in_bar (incoming) strands them, so the app warns before a move."
        },
        "dirty": {
          "type": "boolean",
          "description": "True if the transition needs to be re-rendered."
        }
      }
    },
    "MomentKind": {
      "type": "string",
      "enum": [
        "performance",
        "group_dance",
        "couple_dance",
        "entrance",
        "ceremony",
        "announcement",
        "slow_song"
      ],
      "description": "Category of a special moment."
    },
    "Moment": {
      "type": "object",
      "description": "A special dance, performance, ceremony, or announcement placed on the timeline.",
      "required": [
        "id",
        "name",
        "kind",
        "block_id",
        "hold_before",
        "audio",
        "rules",
        "cue_sheet",
        "performers"
      ],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique moment identifier."
        },
        "name": {
          "type": "string",
          "description": "Display name of the moment."
        },
        "kind": {
          "$ref": "#/$defs/MomentKind",
          "description": "Moment category."
        },
        "block_id": {
          "type": "string",
          "description": "The block that holds this moment in the timeline."
        },
        "hold_before": {
          "type": "boolean",
          "description": "When true, the music fades out and waits before the moment (a hold point)."
        },
        "audio": {
          "type": "array",
          "description": "Ordered audio pieces that make up the moment.",
          "items": {
            "$ref": "#/$defs/MomentAudio"
          }
        },
        "rules": {
          "$ref": "#/$defs/MomentRules",
          "description": "Playback rules for the moment."
        },
        "tempo_plan": {
          "$ref": "#/$defs/TempoPlan",
          "description": "Group dances: e.g. garba that starts moderate and accelerates."
        },
        "cue_sheet": {
          "type": "array",
          "description": "Timed cue sheet lines for whoever runs the night.",
          "items": {
            "$ref": "#/$defs/CueSheetLine"
          }
        },
        "performers": {
          "type": "array",
          "description": "Names of performers or participants.",
          "items": {
            "type": "string"
          }
        },
        "notes": {
          "type": "string",
          "description": "Optional notes for the moment."
        }
      }
    },
    "MomentAudio": {
      "type": "object",
      "description": "One piece of a moment's audio: a track region, or a pre-cut performance file.",
      "required": ["in", "out"],
      "properties": {
        "track_id": {
          "type": "string",
          "description": "Optional track id in manifest.tracks."
        },
        "file": {
          "type": "string",
          "description": "Package-relative path to a pre-cut file (e.g. segments/m-couple.flac)."
        },
        "in": {
          "type": "number",
          "description": "Start time in seconds."
        },
        "out": {
          "type": "number",
          "description": "End time in seconds."
        }
      }
    },
    "MomentRules": {
      "type": "object",
      "description": "Playback rules controlling how a moment starts, plays, and finishes.",
      "required": [
        "no_transitions_inside",
        "hard_start",
        "pre_roll_seconds",
        "countdown",
        "fade_out_seconds"
      ],
      "properties": {
        "no_transitions_inside": {
          "type": "boolean",
          "description": "When true, nothing is mixed into or inside this moment."
        },
        "hard_start": {
          "type": "boolean",
          "description": "When true, the moment starts sharply on cue."
        },
        "pre_roll_seconds": {
          "type": "number",
          "minimum": 0,
          "description": "Pre-roll silence duration in seconds before the moment begins."
        },
        "countdown": {
          "type": "boolean",
          "description": "Whether to show a countdown during pre-roll."
        },
        "fade_out_seconds": {
          "type": "number",
          "minimum": 0,
          "description": "Fade-out duration in seconds at the end of the moment."
        },
        "after": {
          "type": "string",
          "description": "What plays after, e.g. a track id or a note."
        }
      }
    },
    "CueSheetLine": {
      "type": "object",
      "description": "A single timed instruction in a moment's cue sheet.",
      "required": ["time", "text"],
      "properties": {
        "time": {
          "type": "number",
          "description": "Seconds from the start of the moment."
        },
        "text": {
          "type": "string",
          "description": "Cue instruction text."
        }
      }
    },
    "SetKind": {
      "type": "string",
      "enum": ["background", "dance", "performance", "ceremony", "entrance", "group_dance", "slow", "custom"],
      "default": "custom",
      "description": "What the set is for. A performance set plays exactly as cut (no transitions inside)."
    },
    "SetStartMode": {
      "type": "string",
      "enum": ["manual", "at_time", "after_previous"],
      "default": "manual",
      "description": "manual: when the host starts it. at_time: at a clock time. after_previous: right after the previous set ends."
    },
    "SetEndMode": {
      "type": "string",
      "enum": ["loop", "next_set", "stop", "hold"],
      "default": "stop",
      "description": "loop: repeat the set. next_set: mix into the next set. stop: fade out and end. hold: fade out and wait for the host."
    },
    "SetEntryTiming": {
      "type": "string",
      "enum": ["next_bar", "phrase_end", "now"],
      "default": "next_bar",
      "description": "When the change into this set happens: the next bar, the end of the phrase, or now (the next beat)."
    },
    "SetEntryTechnique": {
      "type": "string",
      "enum": ["echo_out", "filter_sweep", "fade", "quick_blend", "cut"],
      "default": "quick_blend",
      "description": "Transition techniques allowed when the host moves into a set."
    },
    "SetStart": {
      "type": "object",
      "description": "How the set starts.",
      "properties": {
        "mode": {
          "$ref": "#/$defs/SetStartMode"
        },
        "time": {
          "type": "string",
          "pattern": "^([01]\\d|2[0-3]):[0-5]\\d$",
          "description": "Local HH:mm in event.timezone on event.date. Only with mode at_time."
        }
      }
    },
    "SetEnd": {
      "type": "object",
      "description": "How the set ends.",
      "properties": {
        "mode": {
          "$ref": "#/$defs/SetEndMode"
        },
        "loop_transition_id": {
          "type": "string",
          "description": "loop: id of the transition from the set's last song back to a song in its first block."
        },
        "exit_transition_id": {
          "type": "string",
          "description": "next_set: id of the transition from the set's last song into the next set's first song."
        },
        "next_set_id": {
          "type": "string",
          "description": "The set that follows (next_set, hold, or stop into an after_previous set). Default: the next set in default_set_order."
        },
        "fade_out_seconds": {
          "type": "number",
          "minimum": 0,
          "default": 2,
          "description": "Fade length for stop and hold, in seconds."
        }
      }
    },
    "SetEntry": {
      "type": "object",
      "description": "How the night enters this set when the host starts it while something else is playing.",
      "properties": {
        "technique": {
          "$ref": "#/$defs/SetEntryTechnique"
        },
        "timing": {
          "$ref": "#/$defs/SetEntryTiming"
        },
        "length_bars": {
          "type": "integer",
          "minimum": 0,
          "default": 2,
          "description": "Transition length in bars."
        },
        "entry_cue_rank": {
          "type": "integer",
          "minimum": 1,
          "default": 1,
          "description": "Which entry cue of the set's first song to land on (1 = best)."
        }
      }
    },
    "MixSet": {
      "type": "object",
      "description": "One mix inside an event (format v2): dinner background, the dance party, a performance, cake cutting. Tracks, transitions, moments and hold points are shared at the top level.",
      "required": ["id", "name"],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique set identifier."
        },
        "name": {
          "type": "string",
          "description": "Display name of the set."
        },
        "style": {
          "type": "string",
          "enum": ["mix", "playlist"],
          "description": "mix (default): songs blend through planned transitions. playlist: each song plays on its own with its trims, cuts and fade, one after another."
        },
        "gap_seconds": {
          "type": "number",
          "minimum": 0,
          "description": "Playlist sets: silence between songs, seconds (default 0)."
        },
        "kind": {
          "$ref": "#/$defs/SetKind"
        },
        "art": {
          "type": "string",
          "description": "Optional package-relative path to the set's cover art."
        },
        "timeline": {
          "type": "array",
          "description": "Ordered blocks of this set.",
          "items": {
            "$ref": "#/$defs/Block"
          }
        },
        "hold_points": {
          "type": "array",
          "description": "Hold point ids that belong to this set (omit = any hold point after a track this set plays).",
          "items": {
            "type": "string"
          }
        },
        "moments": {
          "type": "array",
          "description": "Moment ids that belong to this set.",
          "items": {
            "type": "string"
          }
        },
        "start": {
          "$ref": "#/$defs/SetStart"
        },
        "end": {
          "$ref": "#/$defs/SetEnd"
        },
        "level_db": {
          "type": "number",
          "minimum": -18,
          "maximum": 0,
          "default": 0,
          "description": "Gain offset for the whole set in dB. Level changes between sets ramp, never jump."
        },
        "entry": {
          "$ref": "#/$defs/SetEntry"
        }
      }
    },
    "HoldPoint": {
      "type": "object",
      "description": "A planned point where the music fades out and pauses until resumed.",
      "required": ["id", "after_track_id", "label", "fade_out_seconds"],
      "properties": {
        "id": {
          "type": "string",
          "description": "Unique hold point identifier."
        },
        "after_track_id": {
          "type": "string",
          "description": "Track id after (or during) which the hold occurs."
        },
        "at_bar": {
          "type": "integer",
          "minimum": 1,
          "description": "1-based bar in that track where the fade starts (omit = at its end / mix-out)."
        },
        "label": {
          "type": "string",
          "description": "Display label (e.g. \"Before Couple Dance\")."
        },
        "moment_id": {
          "type": "string",
          "description": "Optional associated moment id."
        },
        "fade_out_seconds": {
          "type": "number",
          "minimum": 0,
          "description": "Fade-out duration in seconds."
        }
      }
    }
  }
}
"""#
}
