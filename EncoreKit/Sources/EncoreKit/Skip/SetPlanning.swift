import Foundation

// MARK: - Set changes

/// Plans a move to another set as an Emergency Skip shaped by the target set's `entry`:
/// its technique and length, quantised to `timing`, landing on entry cue `entry_cue_rank` of the set's first song.
public struct SetChangePlanner: Sendable {
    public var skipPlanner: SkipPlanner

    public init(skipPlanner: SkipPlanner = SkipPlanner()) {
        self.skipPlanner = skipPlanner
    }

    /// The first schedule item of a set (a track, or a moment).
    public static func firstItem(of setID: String, in manifest: Manifest) -> MixSchedule.Item? {
        MixSchedule(manifest: manifest, setID: setID, chain: false).items.first
    }

    public func plan(manifest: Manifest, from fromID: String, at position: Double, toSet setID: String,
                     timing: SkipTiming? = nil) throws -> SkipPlan {
        guard let set = manifest.set(id: setID), let first = Self.firstItem(of: setID, in: manifest) else {
            throw SkipPlannerError.unknownTrack(setID)
        }
        let timing = timing ?? set.entry.timing.skipTiming
        guard let from = manifest.tracks[fromID] else { throw SkipPlannerError.unknownTrack(fromID) }

        // A set that opens with a pre-cut moment (no track): fade out on the grid, then play it from the top.
        guard let target = manifest.tracks[first.trackID] else {
            let start = try skipPlanner.startTime(in: from, after: position, timing: timing)
            return SkipPlan(fromTrackID: fromID, toTrackID: first.trackID, timing: timing, technique: .fade, startTime: start,
                            lengthBars: 2 / (60 / from.bpm * Double(from.beatgrid.beatsPerBar)),
                            landing: EntryCue(rank: 0, bar: 1, time: first.trackFrom, label: "Start", vocalFree: true),
                            incomingRate: 1, rampBackBars: 0, outgoingToInstrumental: false, echoBeats: nil, echoFeedback: nil,
                            reason: "Fades out, then \(set.name) starts.")
        }
        var plan = try skipPlanner.plan(manifest: manifest, from: fromID, at: position, to: target.id, timing: timing)
        // Performances keep the planner's clean fade and start from the top, exactly as cut.
        if first.momentID != nil || manifest.moments.contains(where: { $0.kind == .performance && $0.audio.contains { $0.trackID == target.id } }) {
            plan.reason = "Fades out, then \(set.name) plays exactly as cut."
            return plan
        }
        let entry = set.entry
        let technique = MixSet.Entry.allowedTechniques.contains(entry.technique) ? entry.technique : .quickBlend
        plan.technique = technique
        plan.lengthBars = technique == .cut ? 1 / Double(from.beatgrid.beatsPerBar) : Double(max(1, entry.lengthBars))
        if let cue = Self.cue(rank: entry.entryCueRank, in: target) { plan.landing = cue }
        if technique != .quickBlend {
            plan.incomingRate = 1
            plan.rampBackBars = 0
            plan.outgoingToInstrumental = false
        }
        plan.echoBeats = technique == .echoOut ? (from.bpm >= 115 ? 0.5 : 1) : nil
        plan.echoFeedback = technique == .echoOut ? 0.45 : nil
        let length = technique == .cut ? "a cut" : "a \(Int(plan.lengthBars))-bar \(technique.displayName.lowercased())"
        plan.reason = "Moves to \(set.name): \(length) \(timing == .phraseEnd ? "at the end of the phrase" : timing == .nextBar ? "on the next bar" : "on the next beat"), landing on \(plan.landing.label)."
        return plan
    }

    /// Entry cue by rank (1 = best); the nearest lower rank if that one doesn't exist.
    public static func cue(rank: Int, in track: Track) -> EntryCue? {
        let ranked = track.entryCues.sorted { $0.rank < $1.rank }
        return ranked.first { $0.rank == rank } ?? ranked.last { $0.rank < rank } ?? ranked.first
    }
}

// MARK: - Timed starts

/// When `at_time` sets are due, on the event's clock.
public struct SetScheduler: Sendable {
    /// Seconds before a timed set change when the countdown appears.
    public static let countdownSeconds: Double = 60
    /// A timed start missed by more than this (the app wasn't playing) doesn't fire late.
    public static let lateLimit: Double = 15 * 60

    public struct Upcoming: Sendable, Equatable {
        public var setID: String
        public var fireDate: Date
        public init(setID: String, fireDate: Date) {
            self.setID = setID
            self.fireDate = fireDate
        }
    }

    public var postponed: [String: Date] = [:]
    public var cancelled: Set<String> = []
    public var fired: Set<String> = []

    public init() {}

    /// How long after `event.start_time` a timed set may start.
    public static let eventWindow: Double = 12 * 3600

    /// `event.date` + `HH:mm` in `event.timezone`. A time earlier than `event.start_time` is after midnight,
    /// so it falls on the next day (a 00:30 set at a party starting 18:00).
    public static func date(of time: String, event: Event) -> Date? {
        guard let minutes = minutes(time), let day = Optional(event.date.split(separator: "-").compactMap { Int($0) }),
              day.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: event.timezone) ?? .current
        let nextDay = event.startTime.flatMap(Self.minutes).map { minutes < $0 } ?? false
        guard let base = calendar.date(from: DateComponents(year: day[0], month: day[1], day: day[2],
                                                            hour: minutes / 60, minute: minutes % 60)) else { return nil }
        return nextDay ? calendar.date(byAdding: .day, value: 1, to: base) : base
    }

    /// "20:15" → 1215.
    static func minutes(_ time: String) -> Int? {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }

    /// The planned start of an `at_time` set (after any postponing).
    public func fireDate(of set: MixSet, event: Event) -> Date? {
        guard set.start.mode == .atTime, let time = set.start.time else { return nil }
        return postponed[set.id] ?? Self.date(of: time, event: event)
    }

    /// The next timed set inside the countdown window, and a set that is due now (if any).
    public func check(manifest: Manifest, now: Date, currentSetID: String?) -> (upcoming: Upcoming?, due: String?) {
        var upcoming: Upcoming?
        var due: String?
        for set in manifest.orderedSets where set.id != currentSetID && !cancelled.contains(set.id) && !fired.contains(set.id) {
            guard let date = fireDate(of: set, event: manifest.event) else { continue }
            let until = date.timeIntervalSince(now)
            if until <= 0, -until < Self.lateLimit, due == nil { due = set.id }
            if until > 0, until <= Self.countdownSeconds, upcoming.map({ date < $0.fireDate }) ?? true {
                upcoming = Upcoming(setID: set.id, fireDate: date)
            }
        }
        return (upcoming, due)
    }

    public mutating func postpone(_ setID: String, event: Event, set: MixSet?, by seconds: Double = 300, now: Date = .now) {
        let base = set.flatMap { fireDate(of: $0, event: event) } ?? now
        postponed[setID] = max(base, now).addingTimeInterval(seconds)
    }
}

// MARK: - Set level

/// The whole-set gain (`level_db`), derived from the timeline so set changes ramp instead of jumping.
public enum SetGain {
    /// Fastest allowed level change.
    public static let maxDBPerSecond: Double = 12

    /// The level the mix should be at `time`: inside an overlap between two sets' items it moves across the
    /// overlap from the outgoing set's level to the incoming one; otherwise it is the sounding set's level.
    public static func targetDB(at time: Double, items: [MixSchedule.Item], levels: [String: Double]) -> Double {
        func level(_ item: MixSchedule.Item) -> Double { levels[item.setID] ?? 0 }
        let sounding = items.filter { $0.start <= time && $0.end > time }.sorted { $0.start < $1.start }
        guard let newest = sounding.last else {
            return items.last { $0.start <= time }.map(level) ?? items.first.map(level) ?? 0
        }
        guard let oldest = sounding.first, oldest.setID != newest.setID else { return level(newest) }
        let span = max(oldest.end - newest.start, 0.001)
        let progress = min(max((time - newest.start) / span, 0), 1)
        return level(oldest) + (level(newest) - level(oldest)) * progress
    }

    /// One slew-limited step from `current` towards `target` over `dt` seconds.
    public static func step(from current: Double, to target: Double, dt: Double) -> Double {
        let maxStep = maxDBPerSecond * max(dt, 0)
        return current + min(max(target - current, -maxStep), maxStep)
    }

    public static func linear(_ db: Double) -> Float { Float(pow(10, db / 20)) }
}
