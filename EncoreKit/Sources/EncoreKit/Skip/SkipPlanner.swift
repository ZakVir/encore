import Foundation

/// When an Emergency Skip starts in the outgoing song.
public enum SkipTiming: String, Codable, Sendable, CaseIterable {
    /// Next beat ("Right now").
    case nextBeat = "next_beat"
    /// Next downbeat (default).
    case nextBar = "next_bar"
    /// Next phrase start (smoothest).
    case phraseEnd = "phrase_end"

    public var displayName: String {
        switch self {
        case .nextBeat: "Right Now"
        case .nextBar: "On the Next Bar"
        case .phraseEnd: "At the End of This Phrase"
        }
    }
}

/// The plan for one live Emergency Skip, built from the manifest's skip data (B5).
public struct SkipPlan: Codable, Sendable, Equatable {
    public var fromTrackID: String
    public var toTrackID: String
    public var timing: SkipTiming
    public var technique: Technique
    /// Seconds into the outgoing track where the transition starts (on the grid).
    public var startTime: Double
    /// Length of the overlap / effect, in outgoing bars.
    public var lengthBars: Double
    /// Where the incoming track lands.
    public var landing: EntryCue
    /// Playback rate applied to the incoming track during the transition (1 = natural tempo).
    public var incomingRate: Double
    /// Bars after the outgoing is gone over which the incoming ramps back to its natural tempo.
    public var rampBackBars: Int
    /// Switch the outgoing track to its instrumental stem before the overlap.
    public var outgoingToInstrumental: Bool
    /// Echo delay, in beats, for echo outs.
    public var echoBeats: Double?
    public var echoFeedback: Double?
    /// Human-readable reason, shown in the skip sheet.
    public var reason: String

    enum CodingKeys: String, CodingKey {
        case timing, technique, landing, reason
        case fromTrackID = "from_track_id"
        case toTrackID = "to_track_id"
        case startTime = "start_time"
        case lengthBars = "length_bars"
        case incomingRate = "incoming_rate"
        case rampBackBars = "ramp_back_bars"
        case outgoingToInstrumental = "outgoing_to_instrumental"
        case echoBeats = "echo_beats"
        case echoFeedback = "echo_feedback"
    }
}

public enum SkipPlannerError: Error, Equatable, LocalizedError {
    case unknownTrack(String)
    case noBeatgrid(String)
    case noEntryCue(String)
    case pastEnd

    public var errorDescription: String? {
        switch self {
        case .unknownTrack(let id): "Unknown track \(id)."
        case .noBeatgrid(let id): "Track \(id) has no beat grid."
        case .noEntryCue(let id): "Track \(id) has no entry cues."
        case .pastEnd: "The current song is ending; the planned transition will play."
        }
    }
}

/// The one rule table that chooses how an Emergency Skip sounds. Unit-tested.
public struct SkipPlanner: Sendable {
    public static let maxTempoMatchPercent = 6.0

    public var style: Style

    public enum Style: String, Codable, Sendable { case standard, backspin, brake }

    public init(style: Style = .standard) {
        self.style = style
    }

    public func plan(manifest: Manifest, from fromID: String, at position: Double, to toID: String,
                     timing: SkipTiming, landing: EntryCue? = nil) throws -> SkipPlan {
        guard let from = manifest.tracks[fromID] else { throw SkipPlannerError.unknownTrack(fromID) }
        guard let to = manifest.tracks[toID] else { throw SkipPlannerError.unknownTrack(toID) }
        let targetMoment = manifest.moments.first { $0.audio.contains { $0.trackID == toID } && $0.kind == .performance }
        let sourceMoment = manifest.moments.first { $0.audio.contains { $0.trackID == fromID } && $0.kind == .performance }
        return try plan(from: from, at: position, to: to, timing: timing,
                        intoPerformance: targetMoment != nil, outOfPerformance: sourceMoment != nil, landing: landing)
    }

    // swiftlint:disable:next function_body_length
    public func plan(from: Track, at position: Double, to: Track, timing: SkipTiming,
                     intoPerformance: Bool = false, outOfPerformance: Bool = false,
                     landing planned: EntryCue? = nil) throws -> SkipPlan {
        /// Where the song comes in: its planned start in the set when there is one, else its best entry cue.
        func cue(_ preferVocalFree: Bool) -> EntryCue? { planned ?? bestCue(in: to, preferVocalFree: preferVocalFree) }
        guard !from.beatgrid.beats.isEmpty else { throw SkipPlannerError.noBeatgrid(from.id) }
        guard !to.beatgrid.downbeats.isEmpty else { throw SkipPlannerError.noBeatgrid(to.id) }

        let start = try startTime(in: from, after: position, timing: timing)
        let tempoGap = abs(to.bpm - from.bpm) / from.bpm * 100
        let halfDoubleGap = min(abs(to.bpm * 2 - from.bpm), abs(to.bpm / 2 - from.bpm)) / from.bpm * 100
        let tempoClose = tempoGap <= Self.maxTempoMatchPercent
        let keysCompatible = Camelot(from.camelot).flatMap { a in Camelot(to.camelot).map { a.isCompatible(with: $0) } } ?? false
        let startBar = from.beatgrid.bar(at: start + 0.001)
        let outgoingVocals = vocals(in: from, bars: startBar..<(startBar + 4))

        // Performances: clean fade out, then the performance plays from its start exactly as cut.
        if intoPerformance || outOfPerformance {
            guard let landing = intoPerformance ? performanceStart(to) : cue(true) else {
                throw SkipPlannerError.noEntryCue(to.id)
            }
            let bars = 2 / barDuration(from)
            return SkipPlan(fromTrackID: from.id, toTrackID: to.id, timing: timing, technique: .fade,
                            startTime: start, lengthBars: bars, landing: landing, incomingRate: 1, rampBackBars: 0,
                            outgoingToInstrumental: false, echoBeats: nil, echoFeedback: nil,
                            reason: intoPerformance ? "Fades out, then the performance plays exactly as cut."
                                : "Fades the performance out over 2 s, then starts the song.")
        }

        // "Right now": a 1-beat fade/cut on the beat, unless the tracks are close enough to blend fast.
        if timing == .nextBeat && !(tempoClose && keysCompatible) {
            guard let landing = cue(false) else { throw SkipPlannerError.noEntryCue(to.id) }
            // Never a hard cut: a quick one-bar fade, then the new song comes in on its downbeat.
            let technique: Technique = style == .backspin ? .backspin : style == .brake ? .brake : .fade
            return SkipPlan(fromTrackID: from.id, toTrackID: to.id, timing: timing, technique: technique,
                            startTime: start, lengthBars: 1, landing: landing,
                            incomingRate: 1, rampBackBars: 0, outgoingToInstrumental: false, echoBeats: nil,
                            echoFeedback: nil, reason: "A quick one-bar fade on the next beat, then the new song on its downbeat.")
        }

        if tempoClose && keysCompatible {
            guard let landing = cue(outgoingVocals) else { throw SkipPlannerError.noEntryCue(to.id) }
            let bars: Double = timing == .phraseEnd ? 4 : 2
            return SkipPlan(fromTrackID: from.id, toTrackID: to.id, timing: timing, technique: .quickBlend,
                            startTime: start, lengthBars: bars, landing: landing, incomingRate: from.bpm / to.bpm,
                            rampBackBars: tempoGap < 0.5 ? 0 : (tempoGap > 3 ? 16 : 8),
                            outgoingToInstrumental: outgoingVocals && from.stems?.instrumental != nil,
                            echoBeats: nil, echoFeedback: nil,
                            reason: "Tempos and keys match: a \(Int(bars))-bar quick blend with a bass swap on the downbeat.")
        }

        if tempoClose {
            guard let landing = cue(true) else { throw SkipPlannerError.noEntryCue(to.id) }
            let bars: Double = timing == .phraseEnd ? 2 : 1
            return SkipPlan(fromTrackID: from.id, toTrackID: to.id, timing: timing, technique: .filterSweep,
                            startTime: start, lengthBars: bars, landing: landing, incomingRate: 1, rampBackBars: 0,
                            outgoingToInstrumental: false, echoBeats: nil, echoFeedback: nil,
                            reason: "Keys clash: a short filter sweep, then the new song drops in on the downbeat.")
        }

        // Big tempo gap or genre jump: BPM-synced echo out, incoming enters cleanly after the tail.
        guard let landing = cue(true) else { throw SkipPlannerError.noEntryCue(to.id) }
        let technique: Technique = style == .backspin ? .backspin : style == .brake ? .brake : .echoOut
        let halfDouble = halfDoubleGap <= Self.maxTempoMatchPercent
        return SkipPlan(fromTrackID: from.id, toTrackID: to.id, timing: timing, technique: technique,
                        startTime: start, lengthBars: timing == .phraseEnd ? 2 : 1, landing: landing,
                        incomingRate: 1, rampBackBars: 0, outgoingToInstrumental: false,
                        echoBeats: from.bpm >= 115 ? 0.5 : 1, echoFeedback: 0.45,
                        reason: halfDouble
                            ? "Half/double-time jump: a synced echo out, then a clean entry on the downbeat."
                            : "Big tempo gap: a synced echo out, then a clean entry on the downbeat.")
    }

    // MARK: Rules

    /// Quantised start in the outgoing track. Never mid-beat.
    public func startTime(in track: Track, after position: Double, timing: SkipTiming) throws -> Double {
        let grid = track.beatgrid
        let candidate: Double?
        switch timing {
        case .nextBeat: candidate = grid.nextBeat(after: position + 0.05)
        case .nextBar: candidate = grid.nextDownbeat(after: position + 0.05)
        case .phraseEnd:
            let starts = track.phrases.map(\.startBar).sorted()
            candidate = starts.compactMap { track.time(ofBar: $0) }.first { $0 >= position + 0.05 }
                ?? grid.nextDownbeat(after: position + 0.05)
        }
        guard let candidate else { throw SkipPlannerError.pastEnd }
        return candidate
    }

    /// Best entry cue: rank order, optionally preferring vocal-free cues.
    public func bestCue(in track: Track, preferVocalFree: Bool) -> EntryCue? {
        let ranked = track.entryCues.sorted { $0.rank < $1.rank }
        if preferVocalFree, let free = ranked.first(where: \.vocalFree) { return free }
        return ranked.first
    }

    private func performanceStart(_ track: Track) -> EntryCue? {
        guard let first = track.beatgrid.downbeats.first else { return nil }
        return EntryCue(rank: 0, bar: 1, time: first, label: "Performance start", vocalFree: true)
    }

    private func vocals(in track: Track, bars: Range<Int>) -> Bool {
        bars.contains { bar in track.vocalActivity.indices.contains(bar - 1) && track.vocalActivity[bar - 1] > 0.3 }
    }

    private func barDuration(_ track: Track) -> Double { 60 / track.bpm * Double(track.beatgrid.beatsPerBar) }
}
