import Foundation

/// One mix inside an event (format v2): dinner background, the dance party, a performance, cake cutting…
/// Tracks, transitions, moments and hold points are shared at the manifest's top level; a set has its own
/// timeline of blocks and says how it starts, ends, how loud it plays and how the night enters it.
public struct MixSet: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case background, dance, performance, ceremony, entrance
        case groupDance = "group_dance"
        case slow, custom

        public var displayName: String {
            switch self {
            case .background: "Background"
            case .dance: "Dance"
            case .performance: "Performance"
            case .ceremony: "Ceremony"
            case .entrance: "Entrance"
            case .groupDance: "Group Dance"
            case .slow: "Slow Dance"
            case .custom: "Set"
            }
        }
    }

    public struct Start: Codable, Sendable, Equatable {
        public enum Mode: String, Codable, Sendable, CaseIterable {
            case manual
            case atTime = "at_time"
            case afterPrevious = "after_previous"
        }

        public var mode: Mode
        /// Local `HH:mm` in `event.timezone`; only with `at_time`.
        public var time: String?

        public init(mode: Mode = .manual, time: String? = nil) {
            self.mode = mode
            self.time = time
        }
    }

    public struct End: Codable, Sendable, Equatable {
        public enum Mode: String, Codable, Sendable, CaseIterable {
            case loop
            case nextSet = "next_set"
            case stop, hold
        }

        public var mode: Mode
        /// `loop`: transition from the set's last song back to one of its first songs.
        public var loopTransitionID: String?
        /// `next_set`: transition from the set's last song into the next set's first song.
        public var exitTransitionID: String?
        /// The set that follows (`next_set`, `hold`, or `stop` into an `after_previous` set).
        /// Defaults to the next set in `default_set_order`.
        public var nextSetID: String?
        /// Fade length for `stop` and `hold`, seconds.
        public var fadeOutSeconds: Double?

        enum CodingKeys: String, CodingKey {
            case mode
            case loopTransitionID = "loop_transition_id"
            case exitTransitionID = "exit_transition_id"
            case nextSetID = "next_set_id"
            case fadeOutSeconds = "fade_out_seconds"
        }

        public init(mode: Mode = .stop, loopTransitionID: String? = nil, exitTransitionID: String? = nil,
                    nextSetID: String? = nil, fadeOutSeconds: Double? = nil) {
            self.mode = mode
            self.loopTransitionID = loopTransitionID
            self.exitTransitionID = exitTransitionID
            self.nextSetID = nextSetID
            self.fadeOutSeconds = fadeOutSeconds
        }

        public var fadeSeconds: Double { fadeOutSeconds ?? 2 }
    }

    /// How the night enters this set when the host starts it while something else is playing.
    public struct Entry: Codable, Sendable, Equatable {
        public enum Timing: String, Codable, Sendable, CaseIterable {
            case nextBar = "next_bar"
            case phraseEnd = "phrase_end"
            case now

            public var skipTiming: SkipTiming {
                switch self {
                case .nextBar: .nextBar
                case .phraseEnd: .phraseEnd
                case .now: .nextBeat
                }
            }

            public var displayName: String {
                switch self {
                case .nextBar: "Next Bar"
                case .phraseEnd: "End of Phrase"
                case .now: "Now"
                }
            }
        }

        /// Allowed: echo_out, filter_sweep, fade, quick_blend, cut.
        public static let allowedTechniques: [Technique] = [.echoOut, .filterSweep, .fade, .quickBlend, .cut]

        public var technique: Technique
        public var timing: Timing
        public var lengthBars: Int
        /// Which entry cue of the set's first song to land on (1 = best).
        public var entryCueRank: Int

        enum CodingKeys: String, CodingKey {
            case technique, timing
            case lengthBars = "length_bars"
            case entryCueRank = "entry_cue_rank"
        }

        public init(technique: Technique = .quickBlend, timing: Timing = .nextBar, lengthBars: Int = 2, entryCueRank: Int = 1) {
            self.technique = technique
            self.timing = timing
            self.lengthBars = lengthBars
            self.entryCueRank = entryCueRank
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            technique = try c.decodeIfPresent(Technique.self, forKey: .technique) ?? .quickBlend
            timing = try c.decodeIfPresent(Timing.self, forKey: .timing) ?? .nextBar
            lengthBars = try c.decodeIfPresent(Int.self, forKey: .lengthBars) ?? 2
            entryCueRank = try c.decodeIfPresent(Int.self, forKey: .entryCueRank) ?? 1
        }
    }

    /// `mix`: songs blend through planned transitions. `playlist`: each song plays on its own (trims, cuts and
    /// fades from its entry), one after another, in the order the host sets.
    public enum Style: String, Codable, Sendable, CaseIterable {
        case mix, playlist

        public var displayName: String { self == .mix ? "Mix" : "Playlist" }
    }

    public static let levelRange: ClosedRange<Double> = -18...0

    public var id: String
    public var name: String
    public var kind: Kind
    public var art: String?
    public var timeline: [Block]
    /// Hold point ids that belong to this set (nil = any hold point after a track this set plays).
    public var holdPoints: [String]?
    /// Moment ids that belong to this set.
    public var moments: [String]?
    public var start: Start
    public var end: End
    /// Gain offset for the whole set, −18…0 dB.
    public var levelDB: Double
    public var entry: Entry
    public var style: Style
    /// Playlist sets: silence between songs, seconds.
    public var gapSeconds: Double?

    enum CodingKeys: String, CodingKey {
        case id, name, kind, art, timeline, moments, start, end, entry, style
        case gapSeconds = "gap_seconds"
        case holdPoints = "hold_points"
        case levelDB = "level_db"
    }

    public init(id: String, name: String, kind: Kind = .dance, art: String? = nil, timeline: [Block],
                holdPoints: [String]? = nil, moments: [String]? = nil, start: Start = Start(), end: End = End(),
                levelDB: Double = 0, entry: Entry = Entry(), style: Style = .mix, gapSeconds: Double? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.art = art
        self.timeline = timeline
        self.holdPoints = holdPoints
        self.moments = moments
        self.start = start
        self.end = end
        self.levelDB = levelDB
        self.entry = entry
        self.style = style
        self.gapSeconds = gapSeconds
    }

    public var isPlaylist: Bool { style == .playlist }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .custom
        art = try c.decodeIfPresent(String.self, forKey: .art)
        timeline = try c.decodeIfPresent([Block].self, forKey: .timeline) ?? []
        holdPoints = try c.decodeIfPresent([String].self, forKey: .holdPoints)
        moments = try c.decodeIfPresent([String].self, forKey: .moments)
        start = try c.decodeIfPresent(Start.self, forKey: .start) ?? Start()
        end = try c.decodeIfPresent(End.self, forKey: .end) ?? End()
        levelDB = try c.decodeIfPresent(Double.self, forKey: .levelDB) ?? 0
        entry = try c.decodeIfPresent(Entry.self, forKey: .entry) ?? Entry()
        style = try c.decodeIfPresent(Style.self, forKey: .style) ?? .mix
        gapSeconds = try c.decodeIfPresent(Double.self, forKey: .gapSeconds)
    }

    /// The id a v1 file's top-level timeline gets as its one set.
    public static let legacyID = "main"

    /// A v1 file's timeline as one set ("Main"): plays exactly as before.
    public static func legacy(timeline: [Block]) -> MixSet {
        MixSet(id: legacyID, name: "Main", kind: .dance, timeline: timeline)
    }

    /// Track ids in planned order.
    public var playOrder: [String] { timeline.flatMap { $0.entries.map(\.trackID) } }
    public var firstTrackID: String? { playOrder.first }
    public var lastTrackID: String? { playOrder.last }
    public var isEmpty: Bool { timeline.allSatisfy { $0.entries.isEmpty && $0.momentID == nil } }

    /// "At 8:15 PM", "When you tap", "After Dinner".
    public func startDescription(previous: MixSet?) -> String {
        switch start.mode {
        case .manual: return "When you tap"
        case .afterPrevious: return previous.map { "After \($0.name)" } ?? "After the previous set"
        case .atTime: return start.time.map { "At \(Self.clockLabel($0))" } ?? "At a set time"
        }
    }

    /// "20:15" → "8:15 PM".
    public static func clockLabel(_ hhmm: String) -> String {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return hhmm }
        let hour = parts[0] % 12 == 0 ? 12 : parts[0] % 12
        return String(format: "%d:%02d %@", hour, parts[1], parts[0] < 12 ? "AM" : "PM")
    }
}
