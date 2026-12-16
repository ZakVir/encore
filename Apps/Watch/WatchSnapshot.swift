import Foundation

/// The little the Watch's widgets, complications and Mic control need, shared through the App Group.
struct WatchSnapshot: Codable, Equatable {
    static let appGroup = "group.com.zakirvirani.encore"
    static let key = "watchSnapshot"
    /// Set by the Mic control (Action button, Control Center): the app sends it to the iPhone when it opens.
    static let pendingMicKey = "pendingMic"

    var songTitle: String?
    var technique: String?
    var transitionAt: Date?
    /// When the current song started mixing towards the next (for the complication ring).
    var cycleStart: Date?
    var setName: String?
    var micOn: Bool
    /// The next moment or set ("Cake") and when it starts, if known.
    var nextMomentName: String?
    var nextMomentAt: Date?

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load() -> WatchSnapshot? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WatchSnapshot.self, from: data)
    }

    func save() { Self.defaults?.set(try? JSONEncoder().encode(self), forKey: Self.key) }

    /// 0…1 of the way to the next transition (for the ring).
    func ringProgress(at date: Date) -> Double {
        guard let at = transitionAt, let start = cycleStart, at > start else { return 0 }
        return min(1, max(0, date.timeIntervalSince(start) / at.timeIntervalSince(start)))
    }
}
