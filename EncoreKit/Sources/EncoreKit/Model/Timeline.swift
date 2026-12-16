import Foundation

public struct Block: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case main, moment }

    public var id: String
    public var name: String
    public var kind: Kind
    /// Planned start, seconds from the start of the mix.
    public var plannedStart: Double
    /// 1–10.
    public var energyTarget: Int?
    public var entries: [BlockEntry]
    /// Transition ids between consecutive entries (count = entries.count − 1),
    /// plus optionally the transition out of this block into the next one, last.
    public var transitionIDs: [String]
    /// Set when `kind == .moment`.
    public var momentID: String?

    enum CodingKeys: String, CodingKey {
        case id, name, kind, entries
        case plannedStart = "planned_start"
        case energyTarget = "energy_target"
        case transitionIDs = "transition_ids"
        case momentID = "moment_id"
    }

    public init(id: String, name: String, kind: Kind = .main, plannedStart: Double, energyTarget: Int? = nil,
                entries: [BlockEntry], transitionIDs: [String] = [], momentID: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.plannedStart = plannedStart
        self.energyTarget = energyTarget
        self.entries = entries
        self.transitionIDs = transitionIDs
        self.momentID = momentID
    }
}

public struct BlockEntry: Codable, Sendable, Equatable {
    /// A section of the track left out (track seconds); playback jumps from `from` to `to`.
    public struct Cut: Codable, Sendable, Equatable {
        public var from: Double
        public var to: Double

        public init(from: Double, to: Double) {
            self.from = from
            self.to = to
        }

        public var length: Double { max(0, to - from) }
    }

    public var trackID: String
    /// Seconds into the track where it starts playing (nil = from the mix-in point / start).
    public var playFrom: Double?
    /// Seconds into the track where it stops (nil = to the mix-out point / end).
    public var playTo: Double?
    /// Sections removed from the middle (playlist sets only).
    public var cuts: [Cut]?
    /// Fade over the last seconds of this song (playlist sets only; nil or 0 = ends as is).
    public var fadeOutSeconds: Double?
    /// Moments silenced in place (track seconds), e.g. explicit words. Unlike cuts the song keeps its length.
    /// Works in mix and playlist sets.
    public var mutes: [Cut]?

    enum CodingKeys: String, CodingKey {
        case trackID = "track_id"
        case playFrom = "play_from"
        case playTo = "play_to"
        case cuts
        case fadeOutSeconds = "fade_out_seconds"
        case mutes
    }

    public init(trackID: String, playFrom: Double? = nil, playTo: Double? = nil, cuts: [Cut]? = nil, fadeOutSeconds: Double? = nil,
                mutes: [Cut]? = nil) {
        self.trackID = trackID
        self.playFrom = playFrom
        self.playTo = playTo
        self.cuts = cuts
        self.fadeOutSeconds = fadeOutSeconds
        self.mutes = mutes
    }

    /// Cuts inside `from...to`, sorted and merged, clipped to that range.
    public func keptCuts(from: Double, to: Double) -> [Cut] {
        let clipped = (cuts ?? []).map { Cut(from: max(from, $0.from), to: min(to, $0.to)) }
            .filter { $0.length > 0.01 }.sorted { $0.from < $1.from }
        var merged: [Cut] = []
        for cut in clipped {
            if let last = merged.last, cut.from <= last.to { merged[merged.count - 1].to = max(last.to, cut.to) } else { merged.append(cut) }
        }
        return merged
    }
}

public enum Technique: String, Codable, Sendable, CaseIterable {
    case blend
    case quickBlend = "quick_blend"
    case cut
    case echoOut = "echo_out"
    case filterSweep = "filter_sweep"
    case vocalDrop = "vocal_drop"
    case acapellaTease = "acapella_tease"
    case backspin
    case brake
    case bridgeEdit = "bridge_edit"
    case fade

    public var displayName: String {
        switch self {
        case .blend: "Blend"
        case .quickBlend: "Quick Blend"
        case .cut: "Cut"
        case .echoOut: "Echo Out"
        case .filterSweep: "Filter Sweep"
        case .vocalDrop: "Vocal Drop"
        case .acapellaTease: "Acapella Tease"
        case .backspin: "Backspin"
        case .brake: "Brake"
        case .bridgeEdit: "Bridge Edit"
        case .fade: "Fade"
        }
    }
}

/// Automation lane names. Values are normalised 0–1 over normalised 0–1 transition time.
public enum AutomationLane: String, Codable, Sendable, CaseIterable {
    case volOut = "vol_out", volIn = "vol_in"
    case lowOut = "low_out", lowIn = "low_in"
    case mid, high
    case hpIn = "hp_in", lpOut = "lp_out"
    case fxSend = "fx_send", echoFeedback = "echo_feedback"
}

public struct CurvePoint: Codable, Sendable, Equatable {
    public var t: Double
    public var v: Double

    public init(_ t: Double, _ v: Double) {
        self.t = t
        self.v = v
    }
}

public struct TempoPlan: Codable, Sendable, Equatable {
    public enum Curve: String, Codable, Sendable { case none, linear, sCurve = "s_curve" }

    public var fromBPM: Double
    public var toBPM: Double
    public var curve: Curve
    /// Bars after the outgoing track is gone over which the incoming returns to its natural tempo.
    public var rampBackBars: Int

    enum CodingKeys: String, CodingKey {
        case curve
        case fromBPM = "from_bpm"
        case toBPM = "to_bpm"
        case rampBackBars = "ramp_back_bars"
    }

    public init(fromBPM: Double, toBPM: Double, curve: Curve = .sCurve, rampBackBars: Int = 8) {
        self.fromBPM = fromBPM
        self.toBPM = toBPM
        self.curve = curve
        self.rampBackBars = rampBackBars
    }
}

public struct StemChoice: Codable, Sendable, Equatable {
    public enum Source: String, Codable, Sendable { case full, instrumental, acapella }

    public var outgoing: Source
    public var incoming: Source

    public init(outgoing: Source = .full, incoming: Source = .full) {
        self.outgoing = outgoing
        self.incoming = incoming
    }
}

public struct QCResult: Codable, Sendable, Equatable {
    public enum Status: String, Codable, Sendable { case pass = "PASS", warn = "WARN", fail = "FAIL", unchecked = "UNCHECKED" }

    public var status: Status
    public var notes: [String]

    public init(status: Status = .unchecked, notes: [String] = []) {
        self.status = status
        self.notes = notes
    }
}

public struct Transition: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var from: String
    public var to: String
    public var technique: Technique
    /// 1-based bar in the outgoing track where the transition starts.
    public var outBar: Int
    /// 1-based bar in the incoming track that lines up with `outBar`.
    public var inBar: Int
    public var lengthBars: Int
    public var tempoPlan: TempoPlan?
    public var automation: [String: [CurvePoint]]
    public var stems: StemChoice
    public var reason: String
    public var qc: QCResult
    public var locked: Bool
    public var segmentID: String?
    public var dirty: Bool
    /// Which tracks' rendered audio has this transition's effects baked in ("outgoing", "incoming"). Moving the
    /// matching bar strands those effects, so the app warns first.
    public var bakedInto: [String]?

    public var bakedIntoOutgoing: Bool { bakedInto?.contains("outgoing") ?? false }
    public var bakedIntoIncoming: Bool { bakedInto?.contains("incoming") ?? false }

    enum CodingKeys: String, CodingKey {
        case id, from, to, technique, automation, stems, reason, qc, locked, dirty
        case bakedInto = "baked_into"
        case outBar = "out_bar"
        case inBar = "in_bar"
        case lengthBars = "length_bars"
        case tempoPlan = "tempo_plan"
        case segmentID = "segment_id"
    }

    public init(id: String, from: String, to: String, technique: Technique, outBar: Int, inBar: Int,
                lengthBars: Int, tempoPlan: TempoPlan? = nil, automation: [String: [CurvePoint]] = [:],
                stems: StemChoice = StemChoice(), reason: String, qc: QCResult = QCResult(),
                locked: Bool = false, segmentID: String? = nil, dirty: Bool = true) {
        self.id = id
        self.from = from
        self.to = to
        self.technique = technique
        self.outBar = outBar
        self.inBar = inBar
        self.lengthBars = lengthBars
        self.tempoPlan = tempoPlan
        self.automation = automation
        self.stems = stems
        self.reason = reason
        self.qc = qc
        self.locked = locked
        self.segmentID = segmentID
        self.dirty = dirty
    }

    public func curve(_ lane: AutomationLane) -> [CurvePoint]? { automation[lane.rawValue] }
}

public struct Moment: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case performance
        case groupDance = "group_dance"
        case coupleDance = "couple_dance"
        case entrance, ceremony, announcement
        case slowSong = "slow_song"
    }

    public var id: String
    public var name: String
    public var kind: Kind
    /// The block that holds this moment in the timeline.
    public var blockID: String
    /// When true, the music fades out and waits before the moment (a hold point).
    public var holdBefore: Bool
    public var audio: [MomentAudio]
    public var rules: MomentRules
    /// Group dances: e.g. garba that starts moderate and accelerates.
    public var tempoPlan: TempoPlan?
    public var cueSheet: [CueSheetLine]
    public var performers: [String]
    public var notes: String?

    enum CodingKeys: String, CodingKey {
        case id, name, kind, audio, rules, performers, notes
        case blockID = "block_id"
        case holdBefore = "hold_before"
        case tempoPlan = "tempo_plan"
        case cueSheet = "cue_sheet"
    }

    public init(id: String, name: String, kind: Kind, blockID: String, holdBefore: Bool = false,
                audio: [MomentAudio], rules: MomentRules = MomentRules(), tempoPlan: TempoPlan? = nil,
                cueSheet: [CueSheetLine] = [], performers: [String] = [], notes: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.blockID = blockID
        self.holdBefore = holdBefore
        self.audio = audio
        self.rules = rules
        self.tempoPlan = tempoPlan
        self.cueSheet = cueSheet
        self.performers = performers
        self.notes = notes
    }

    public var duration: Double { audio.reduce(0) { $0 + ($1.outTime - $1.inTime) } }
}

/// One piece of a moment's audio: a track region, or a pre-cut performance file.
public struct MomentAudio: Codable, Sendable, Equatable {
    public var trackID: String?
    /// Package-relative path to a pre-cut file (e.g. `segments/m-couple.flac`).
    public var file: String?
    public var inTime: Double
    public var outTime: Double

    enum CodingKeys: String, CodingKey {
        case file
        case trackID = "track_id"
        case inTime = "in"
        case outTime = "out"
    }

    public init(trackID: String? = nil, file: String? = nil, inTime: Double, outTime: Double) {
        self.trackID = trackID
        self.file = file
        self.inTime = inTime
        self.outTime = outTime
    }
}

public struct MomentRules: Codable, Sendable, Equatable {
    public var noTransitionsInside: Bool
    public var hardStart: Bool
    public var preRollSeconds: Double
    public var countdown: Bool
    public var fadeOutSeconds: Double
    /// What plays after, e.g. a track id or a note.
    public var after: String?

    enum CodingKeys: String, CodingKey {
        case countdown, after
        case noTransitionsInside = "no_transitions_inside"
        case hardStart = "hard_start"
        case preRollSeconds = "pre_roll_seconds"
        case fadeOutSeconds = "fade_out_seconds"
    }

    public init(noTransitionsInside: Bool = true, hardStart: Bool = true, preRollSeconds: Double = 2,
                countdown: Bool = false, fadeOutSeconds: Double = 0, after: String? = nil) {
        self.noTransitionsInside = noTransitionsInside
        self.hardStart = hardStart
        self.preRollSeconds = preRollSeconds
        self.countdown = countdown
        self.fadeOutSeconds = fadeOutSeconds
        self.after = after
    }
}

public struct CueSheetLine: Codable, Sendable, Equatable {
    /// Seconds from the start of the moment.
    public var time: Double
    public var text: String

    public init(time: Double, text: String) {
        self.time = time
        self.text = text
    }
}

public struct HoldPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var afterTrackID: String
    /// 1-based bar in that track where the fade starts (nil = at its end / mix-out).
    public var atBar: Int?
    public var label: String
    public var momentID: String?
    public var fadeOutSeconds: Double

    enum CodingKeys: String, CodingKey {
        case id, label
        case afterTrackID = "after_track_id"
        case atBar = "at_bar"
        case momentID = "moment_id"
        case fadeOutSeconds = "fade_out_seconds"
    }

    public init(id: String, afterTrackID: String, atBar: Int? = nil, label: String, momentID: String? = nil,
                fadeOutSeconds: Double = 2) {
        self.id = id
        self.afterTrackID = afterTrackID
        self.atBar = atBar
        self.label = label
        self.momentID = momentID
        self.fadeOutSeconds = fadeOutSeconds
    }
}
