import Foundation

// The iPhone ↔ Apple Watch protocol (WatchConnectivity). Plain Codable values with no audio or EncoreKit types, so
// the Watch app compiles this file on its own. The Watch never talks to the Mac: the iPhone relays everything.

/// What the Watch asks the iPhone to do. The iPhone runs it through the same functions as its own buttons.
public enum WatchCommand: Codable, Sendable, Equatable {
    public enum Timing: String, Codable, Sendable, CaseIterable { case nextBar, phraseEnd, now }

    case play
    case pause
    case setVolume(Double)
    /// The desired state, never a toggle.
    case mic(on: Bool)
    /// Starts the waiting moment or set (hold point).
    case startHold
    case skip(to: String, timing: Timing)
    case cancelSkip
    case goToSet(id: String, timing: Timing)
    case cancelSetChange
    /// "Send me the latest state" (on launch, Try Again).
    case refresh

    public static let messageKey = "cmd"

    public var message: [String: Any] {
        [Self.messageKey: (try? JSONEncoder().encode(self)) ?? Data()]
    }

    public init?(message: [String: Any]) {
        guard let data = message[Self.messageKey] as? Data,
              let command = try? JSONDecoder().decode(WatchCommand.self, from: data) else { return nil }
        self = command
    }
}

/// The iPhone's answer to a command.
public struct WatchReply: Codable, Sendable, Equatable {
    public var ok: Bool
    /// Why it failed ("Mac not connected", "No song playing").
    public var error: String?

    public init(ok: Bool, error: String? = nil) {
        self.ok = ok
        self.error = error
    }

    public static let messageKey = "reply"
    public var message: [String: Any] { [Self.messageKey: (try? JSONEncoder().encode(self)) ?? Data()] }
    public init?(message: [String: Any]) {
        guard let data = message[Self.messageKey] as? Data,
              let reply = try? JSONDecoder().decode(WatchReply.self, from: data) else { return nil }
        self = reply
    }
}

/// Everything the Watch shows, compact. Times are absolute dates so the Watch runs bars and countdowns itself.
public struct WatchState: Codable, Sendable, Equatable {
    public struct Song: Codable, Sendable, Equatable, Identifiable {
        public var id: String
        public var title: String
        public var artist: String
        /// Small JPEG: larger for the playing song and the next one, tiny for the queue.
        public var art: Data?
        public init(id: String, title: String, artist: String, art: Data? = nil) {
            self.id = id; self.title = title; self.artist = artist; self.art = art
        }
    }

    public struct Transition: Codable, Sendable, Equatable {
        /// "Echo Out", "Blend", "Next Song" (playlist sets).
        public var technique: String
        public var startsAt: Date
        public var lengthBars: Int
        /// Seconds the transition lasts.
        public var length: Double
        public var next: Song?
        public init(technique: String, startsAt: Date, lengthBars: Int, length: Double, next: Song?) {
            self.technique = technique; self.startsAt = startsAt; self.lengthBars = lengthBars; self.length = length; self.next = next
        }
    }

    public struct SetRow: Codable, Sendable, Equatable, Identifiable {
        public enum Status: String, Codable, Sendable { case done, playing, starting, upNext, later }
        public var id: String
        public var name: String
        public var kind: String
        /// "Loops · quiet", "Until 9:30", "After Dance Floor", "Tap to start".
        public var rule: String
        public var status: Status
        /// Tiny JPEG.
        public var art: Data?
        public init(id: String, name: String, kind: String, rule: String, status: Status, art: Data? = nil) {
            self.id = id; self.name = name; self.kind = kind; self.rule = rule; self.status = status; self.art = art
        }
    }

    public struct QueueRow: Codable, Sendable, Equatable, Identifiable {
        public var id: String { song.id + (setID ?? "") }
        public var song: Song
        /// "Echo Out · 8 bars" for the transition into this song (nil for the first).
        public var transitionLabel: String?
        public var setID: String?
        public var setName: String?
        public init(song: Song, transitionLabel: String?, setID: String?, setName: String?) {
            self.song = song; self.transitionLabel = transitionLabel; self.setID = setID; self.setName = setName
        }
    }

    public struct Pending: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case skip, set }
        public var kind: Kind
        /// The song or set it goes to.
        public var name: String
        public var at: Date?
        public init(kind: Kind, name: String, at: Date?) { self.kind = kind; self.name = name; self.at = at }
    }

    /// When the iPhone made this state (progress is worked out from it).
    public var sentAt: Date
    public var partyName: String?
    public var now: Song?
    /// Elapsed seconds in the song at `sentAt`, and its length.
    public var elapsed: Double
    public var duration: Double
    public var isPlaying: Bool
    public var volume: Double
    public var transition: Transition?
    public var micOn: Bool
    public var micSince: Date?
    /// A hold point is waiting: the moment's or set's name.
    public var holdName: String?
    public var holdArt: Data?
    public var currentSetID: String?
    public var currentSetName: String?
    public var sets: [SetRow]
    public var queue: [QueueRow]
    public var pending: Pending?
    /// "iPhone · Mac" or "iPhone".
    public var route: String
    /// The iPhone is a remote but the Mac isn't connected.
    public var macMissing: Bool

    public init(sentAt: Date = .now, partyName: String? = nil, now: Song? = nil, elapsed: Double = 0, duration: Double = 0,
                isPlaying: Bool = false, volume: Double = 1, transition: Transition? = nil, micOn: Bool = false,
                micSince: Date? = nil, holdName: String? = nil, holdArt: Data? = nil, currentSetID: String? = nil,
                currentSetName: String? = nil, sets: [SetRow] = [], queue: [QueueRow] = [], pending: Pending? = nil,
                route: String = "iPhone", macMissing: Bool = false) {
        self.sentAt = sentAt; self.partyName = partyName; self.now = now; self.elapsed = elapsed; self.duration = duration
        self.isPlaying = isPlaying; self.volume = volume; self.transition = transition; self.micOn = micOn
        self.micSince = micSince; self.holdName = holdName; self.holdArt = holdArt; self.currentSetID = currentSetID
        self.currentSetName = currentSetName; self.sets = sets; self.queue = queue; self.pending = pending
        self.route = route; self.macMissing = macMissing
    }

    // MARK: Worked out on the Watch from timestamps

    /// Elapsed seconds in the song at `date` (runs on while playing, stops at the end).
    public func elapsed(at date: Date) -> Double {
        guard isPlaying, !micOn else { return elapsed }
        return min(duration, max(0, elapsed + date.timeIntervalSince(sentAt)))
    }

    public func progress(at date: Date) -> Double { duration > 0 ? min(1, elapsed(at: date) / duration) : 0 }

    /// Seconds until the next transition starts (nil when there is none or it already started).
    public func secondsUntilTransition(at date: Date) -> Double? {
        guard let t = transition else { return nil }
        let s = t.startsAt.timeIntervalSince(date)
        return s > 0 ? s : nil
    }

    /// 0…1 through the transition while it plays (nil before or after).
    public func transitionProgress(at date: Date) -> Double? {
        guard let t = transition, t.length > 0 else { return nil }
        let p = date.timeIntervalSince(t.startsAt) / t.length
        return p >= 0 && p < 1 ? p : nil
    }

    // MARK: Wire

    public static let messageKey = "state"

    /// Binary property list: pictures travel as raw bytes (JSON would grow them by a third).
    public func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(self)
    }
    public static func decode(_ data: Data) throws -> WatchState { try PropertyListDecoder().decode(WatchState.self, from: data) }

    /// WatchConnectivity refuses payloads over 64 KB: stay under 60 KB by dropping the less important pictures.
    public static let maxMessageBytes = 60_000

    public func encodedForWire() -> Data {
        var copy = self
        for step in 0..<6 {
            if let data = try? copy.encoded(), data.count <= Self.maxMessageBytes { return data }
            switch step {
            case 0: for i in copy.queue.indices.dropFirst(5) { copy.queue[i].song.art = nil }
            case 1: copy.holdArt = nil
            case 2:
                for i in copy.queue.indices { copy.queue[i].song.art = nil }
                for i in copy.sets.indices { copy.sets[i].art = nil }
            case 3: copy.transition?.next?.art = nil
            default: copy = copy.withoutArt
            }
        }
        return (try? copy.encoded()) ?? Data()
    }

    public var message: [String: Any] { [Self.messageKey: encodedForWire()] }
    public init?(message: [String: Any]) {
        guard let data = message[Self.messageKey] as? Data, let state = try? Self.decode(data) else { return nil }
        self = state
    }

    /// A copy without the pictures, for the frequent instant updates (pictures ride on application context).
    public var withoutArt: WatchState {
        var copy = self
        copy.now?.art = nil
        copy.transition?.next?.art = nil
        copy.holdArt = nil
        copy.queue = copy.queue.map { var r = $0; r.song.art = nil; return r }
        copy.sets = copy.sets.map { var r = $0; r.art = nil; return r }
        return copy
    }

    /// Fills missing pictures from an earlier state, wherever the same song or set was shown.
    public func keepingArt(from old: WatchState?) -> WatchState {
        guard let old else { return self }
        var copy = self
        var small: [String: Data] = [:], large: [String: Data] = [:]
        for row in old.queue { small[row.song.id] = row.song.art }
        for song in [old.transition?.next, old.now].compactMap({ $0 }) { if let art = song.art { large[song.id] = art } }
        func art(_ id: String) -> Data? { large[id] ?? small[id] }
        if let now = copy.now, now.art == nil { copy.now?.art = art(now.id) }
        if let next = copy.transition?.next, next.art == nil { copy.transition?.next?.art = art(next.id) }
        for i in copy.queue.indices where copy.queue[i].song.art == nil {
            copy.queue[i].song.art = small[copy.queue[i].song.id] ?? large[copy.queue[i].song.id]
        }
        let sets = Dictionary(old.sets.map { ($0.id, $0.art) }, uniquingKeysWith: { a, _ in a })
        for i in copy.sets.indices where copy.sets[i].art == nil { copy.sets[i].art = sets[copy.sets[i].id] ?? nil }
        if copy.holdArt == nil, copy.holdName == old.holdName { copy.holdArt = old.holdArt }
        return copy
    }
}
