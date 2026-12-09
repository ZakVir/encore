import Foundation

/// The single source of truth inside a `.encore` package (`manifest.json`).
/// Field names on disk are snake_case; see `Format/MIX_FORMAT_SPEC.md`.
public struct Manifest: Codable, Sendable, Equatable {
    public static let formatName = "encore"
    /// v2 adds song sets. v1 files still load (their timeline becomes one set, "Main").
    public static let currentVersion = 2
    public static let supportedVersions: ClosedRange<Int> = 1...2

    public var format: String
    public var version: Int
    public var createdBy: CreatedBy
    public var createdAt: Date
    public var event: Event
    public var tracks: [String: Track]
    /// The event's mixes, in run-of-show order. A v1 file has one, `main`.
    public var sets: [MixSet]
    /// Set ids in the order the night moves through them (nil = `sets` order).
    public var defaultSetOrder: [String]?
    /// The set the night starts with (nil = the first in order).
    public var startSetID: String?
    public var transitions: [Transition]
    public var moments: [Moment]
    public var holdPoints: [HoldPoint]
    public var rules: Rules
    public var recommendations: [Recommendation]
    public var render: RenderInfo

    enum CodingKeys: String, CodingKey {
        case format, version, event, tracks, timeline, sets, transitions, moments, rules, recommendations, render
        case createdBy = "created_by"
        case createdAt = "created_at"
        case holdPoints = "hold_points"
        case defaultSetOrder = "default_set_order"
        case startSetID = "start_set_id"
    }

    public init(
        format: String = Manifest.formatName,
        version: Int = Manifest.currentVersion,
        createdBy: CreatedBy,
        createdAt: Date = .now,
        event: Event,
        tracks: [String: Track] = [:],
        timeline: [Block] = [],
        sets: [MixSet]? = nil,
        defaultSetOrder: [String]? = nil,
        startSetID: String? = nil,
        transitions: [Transition] = [],
        moments: [Moment] = [],
        holdPoints: [HoldPoint] = [],
        rules: Rules = Rules(),
        recommendations: [Recommendation] = [],
        render: RenderInfo = RenderInfo()
    ) {
        self.format = format
        self.version = version
        self.createdBy = createdBy
        // Whole seconds, so a manifest equals itself after an ISO 8601 round trip.
        self.createdAt = Date(timeIntervalSince1970: createdAt.timeIntervalSince1970.rounded(.down))
        self.event = event
        self.tracks = tracks
        self.sets = sets ?? [MixSet.legacy(timeline: timeline)]
        self.defaultSetOrder = defaultSetOrder
        self.startSetID = startSetID
        self.transitions = transitions
        self.moments = moments
        self.holdPoints = holdPoints
        self.rules = rules
        self.recommendations = recommendations
        self.render = render
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(String.self, forKey: .format)
        version = try c.decode(Int.self, forKey: .version)
        createdBy = try c.decode(CreatedBy.self, forKey: .createdBy)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        event = try c.decode(Event.self, forKey: .event)
        tracks = try c.decode([String: Track].self, forKey: .tracks)
        if let decoded = try c.decodeIfPresent([MixSet].self, forKey: .sets) {
            sets = decoded
        } else {
            // v1: the top-level timeline is the night's only set.
            sets = [MixSet.legacy(timeline: try c.decodeIfPresent([Block].self, forKey: .timeline) ?? [])]
        }
        defaultSetOrder = try c.decodeIfPresent([String].self, forKey: .defaultSetOrder)
        startSetID = try c.decodeIfPresent(String.self, forKey: .startSetID)
        transitions = try c.decode([Transition].self, forKey: .transitions)
        moments = try c.decode([Moment].self, forKey: .moments)
        holdPoints = try c.decode([HoldPoint].self, forKey: .holdPoints)
        rules = try c.decode(Rules.self, forKey: .rules)
        recommendations = try c.decode([Recommendation].self, forKey: .recommendations)
        render = try c.decode(RenderInfo.self, forKey: .render)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format)
        // A v1 file that gained sets is saved as v2 (sets need it).
        try c.encode(isLegacyShape ? version : max(version, 2), forKey: .version)
        try c.encode(createdBy, forKey: .createdBy)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(event, forKey: .event)
        try c.encode(tracks, forKey: .tracks)
        if isLegacyShape {
            try c.encode(sets[0].timeline, forKey: .timeline)
        } else {
            try c.encode(sets, forKey: .sets)
            try c.encodeIfPresent(defaultSetOrder, forKey: .defaultSetOrder)
            try c.encodeIfPresent(startSetID, forKey: .startSetID)
        }
        try c.encode(transitions, forKey: .transitions)
        try c.encode(moments, forKey: .moments)
        try c.encode(holdPoints, forKey: .holdPoints)
        try c.encode(rules, forKey: .rules)
        try c.encode(recommendations, forKey: .recommendations)
        try c.encode(render, forKey: .render)
    }

    /// A v1 file that still has just its one `main` set is written back exactly as v1.
    public var isLegacyShape: Bool {
        version < 2 && sets.count == 1 && sets[0] == MixSet.legacy(timeline: sets[0].timeline)
    }

    // MARK: Sets

    /// Every set's blocks in run-of-show order (read-only views use this; set-aware code uses `sets`).
    /// Setting it writes blocks back to their sets by id; new blocks join the last set.
    public var timeline: [Block] {
        get { orderedSets.flatMap(\.timeline) }
        set {
            var remaining = newValue
            for index in sets.indices {
                let ids = Set(sets[index].timeline.map(\.id))
                sets[index].timeline = remaining.filter { ids.contains($0.id) }
                remaining.removeAll { ids.contains($0.id) }
            }
            if !remaining.isEmpty, !sets.isEmpty { sets[sets.count - 1].timeline += remaining }
        }
    }

    /// Sets in the order the night moves through them.
    public var orderedSets: [MixSet] {
        guard let order = defaultSetOrder, !order.isEmpty else { return sets }
        let byID = Dictionary(sets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let listed = order.compactMap { byID[$0] }
        return listed + sets.filter { !order.contains($0.id) }
    }

    public func set(id: String) -> MixSet? { sets.first { $0.id == id } }

    public var startSet: MixSet? { startSetID.flatMap(set(id:)) ?? orderedSets.first }

    /// The set after `id`: its `end.next_set_id`, else the next one in order.
    public func nextSet(after id: String) -> MixSet? {
        if let explicit = set(id: id)?.end.nextSetID { return set(id: explicit) }
        let order = orderedSets
        guard let index = order.firstIndex(where: { $0.id == id }), index + 1 < order.count else { return nil }
        return order[index + 1]
    }

    public func previousSet(before id: String) -> MixSet? {
        let order = orderedSets
        guard let index = order.firstIndex(where: { $0.id == id }), index > 0 else { return nil }
        return order[index - 1]
    }

    /// The set a block belongs to.
    public func setID(forBlock blockID: String) -> String? { sets.first { $0.timeline.contains { $0.id == blockID } }?.id }

    /// The set that plays a track (`preferring` wins if it plays it too).
    public func setID(forTrack trackID: String, preferring: String? = nil) -> String? {
        if let preferring, set(id: preferring)?.playOrder.contains(trackID) == true { return preferring }
        return orderedSets.first { $0.playOrder.contains(trackID) || $0.timeline.contains { $0.momentID == trackID } }?.id
    }

    /// True when the event has more than one set (UI shows set controls).
    public var hasSets: Bool { sets.count > 1 }

    public func transition(id: String) -> Transition? { transitions.first { $0.id == id } }
    public func moment(id: String) -> Moment? { moments.first { $0.id == id } }

    /// A track to show for a schedule id: the track itself, or, for a moment (e.g. a performance edit waiting
    /// at a hold point), a stand-in with the moment's name, length and the first piece's cover art.
    public func displayTrack(for id: String) -> Track? {
        if let track = tracks[id] { return track }
        guard let moment = moment(id: id) ?? moments.first(where: { $0.audio.first?.trackID == id }) else { return nil }
        let source = moment.audio.compactMap(\.trackID).first.flatMap { tracks[$0] }
        let subtitle = moment.kind == .performance ? "Performance · plays exactly as cut" : moment.kind.rawValue.replacingOccurrences(of: "_", with: " ").capitalized
        return Track(id: moment.id, title: moment.name, artist: subtitle, duration: moment.duration + moment.rules.preRollSeconds,
                     bpm: source?.bpm ?? 120, key: source?.key ?? "", camelot: source?.camelot ?? "8A", energy: source?.energy ?? 5,
                     genre: source?.genre ?? "Moment", file: moment.audio.first?.file ?? source?.file ?? "",
                     art: source?.art ?? tracks[playOrder.first ?? ""]?.art,
                     beatgrid: source?.beatgrid ?? Beatgrid(beats: [], downbeats: []))
    }

    /// Every track id in planned play order (all sets, in run-of-show order).
    public var playOrder: [String] { timeline.flatMap { $0.entries.map(\.trackID) } }
}

public struct CreatedBy: Codable, Sendable, Equatable {
    public var tool: String
    public var model: String?
    public var toolVersion: String?

    enum CodingKeys: String, CodingKey {
        case tool, model
        case toolVersion = "tool_version"
    }

    public init(tool: String, model: String? = nil, toolVersion: String? = nil) {
        self.tool = tool
        self.model = model
        self.toolVersion = toolVersion
    }
}

public struct Event: Codable, Sendable, Equatable {
    public var name: String
    /// ISO date, `yyyy-MM-dd`.
    public var date: String
    /// IANA identifier, e.g. `America/Chicago`.
    public var timezone: String
    public var venue: String?
    /// Local start time of the mix, `HH:mm`.
    public var startTime: String?
    public var runOfShow: [RunOfShowItem]

    enum CodingKeys: String, CodingKey {
        case name, date, timezone, venue
        case startTime = "start_time"
        case runOfShow = "run_of_show"
    }

    public init(name: String, date: String, timezone: String, venue: String? = nil,
                startTime: String? = nil, runOfShow: [RunOfShowItem] = []) {
        self.name = name
        self.date = date
        self.timezone = timezone
        self.venue = venue
        self.startTime = startTime
        self.runOfShow = runOfShow
    }
}

public struct RunOfShowItem: Codable, Sendable, Equatable {
    /// Local time, `HH:mm`.
    public var time: String
    public var label: String

    public init(time: String, label: String) {
        self.time = time
        self.label = label
    }
}

public struct Rules: Codable, Sendable, Equatable {
    /// Songs the user picked are always kept, even if explicit.
    public var userPicksAlwaysAllowed: Bool
    /// Anything the AI DJ adds must be CLEAN.
    public var additionsMustBeClean: Bool
    public var lyricBlur: Bool
    public var noSameArtistBackToBack: Bool
    public var maxStretchPercent: Double

    enum CodingKeys: String, CodingKey {
        case userPicksAlwaysAllowed = "user_picks_always_allowed"
        case additionsMustBeClean = "additions_must_be_clean"
        case lyricBlur = "lyric_blur"
        case noSameArtistBackToBack = "no_same_artist_back_to_back"
        case maxStretchPercent = "max_stretch_percent"
    }

    public init(userPicksAlwaysAllowed: Bool = true, additionsMustBeClean: Bool = true, lyricBlur: Bool = true,
                noSameArtistBackToBack: Bool = true, maxStretchPercent: Double = 6) {
        self.userPicksAlwaysAllowed = userPicksAlwaysAllowed
        self.additionsMustBeClean = additionsMustBeClean
        self.lyricBlur = lyricBlur
        self.noSameArtistBackToBack = noSameArtistBackToBack
        self.maxStretchPercent = maxStretchPercent
    }
}

public struct Recommendation: Codable, Sendable, Equatable, Identifiable {
    public enum Status: String, Codable, Sendable { case inFolder = "in_folder", missing }

    public var id: String
    public var title: String
    public var artist: String
    /// The exact version to get, e.g. "Clean / Radio Edit".
    public var version: String
    public var bpmLow: Double?
    public var bpmHigh: Double?
    public var why: String
    public var star: Bool
    public var status: Status
    public var blockID: String?

    enum CodingKeys: String, CodingKey {
        case id, title, artist, version, why, star, status
        case bpmLow = "bpm_low"
        case bpmHigh = "bpm_high"
        case blockID = "block_id"
    }

    public init(id: String, title: String, artist: String, version: String, bpmLow: Double? = nil,
                bpmHigh: Double? = nil, why: String, star: Bool = false, status: Status = .missing,
                blockID: String? = nil) {
        self.id = id
        self.title = title
        self.artist = artist
        self.version = version
        self.bpmLow = bpmLow
        self.bpmHigh = bpmHigh
        self.why = why
        self.star = star
        self.status = status
        self.blockID = blockID
    }
}

public struct RenderInfo: Codable, Sendable, Equatable {
    public var loudnessTargetLUFS: Double
    public var truePeakCeilingDBTP: Double
    public var sampleRate: Int
    /// Segment ids under `segments/` that match the current manifest. Anything else is dirty.
    public var validSegments: [String]
    /// Ordered segment chain for gapless playback of the main path.
    public var segmentChain: [Segment]

    enum CodingKeys: String, CodingKey {
        case loudnessTargetLUFS = "loudness_target_lufs"
        case truePeakCeilingDBTP = "true_peak_ceiling_dbtp"
        case sampleRate = "sample_rate"
        case validSegments = "valid_segments"
        case segmentChain = "segment_chain"
    }

    public init(loudnessTargetLUFS: Double = -9, truePeakCeilingDBTP: Double = -1, sampleRate: Int = 44_100,
                validSegments: [String] = [], segmentChain: [Segment] = []) {
        self.loudnessTargetLUFS = loudnessTargetLUFS
        self.truePeakCeilingDBTP = truePeakCeilingDBTP
        self.sampleRate = sampleRate
        self.validSegments = validSegments
        self.segmentChain = segmentChain
    }
}

/// A pre-rendered audio piece (`segments/<id>.flac`). A cache: rebuildable from the manifest.
public struct Segment: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case body, transition, moment }

    public var id: String
    public var kind: Kind
    public var file: String
    /// Start of this segment on the mix timeline, in seconds.
    public var mixStart: Double
    public var duration: Double
    /// Track or transition or moment id this segment renders.
    public var source: String

    enum CodingKeys: String, CodingKey {
        case id, kind, file, duration, source
        case mixStart = "mix_start"
    }

    public init(id: String, kind: Kind, file: String, mixStart: Double, duration: Double, source: String) {
        self.id = id
        self.kind = kind
        self.file = file
        self.mixStart = mixStart
        self.duration = duration
        self.source = source
    }
}
