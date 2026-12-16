import AppIntents
import Foundation

/// Mic on/off from Control Center or the Action button. Opens Encore, which sends it to the iPhone (only the app can
/// talk to the iPhone).
struct WatchMicIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Encore Mic"
    static let description = IntentDescription("Fades the party music out for an announcement, or brings it back.")
    static let openAppWhenRun = true

    @Parameter(title: "Mic on")
    var value: Bool

    init() {}

    func perform() async throws -> some IntentResult {
        WatchSnapshot.defaults?.set(value, forKey: WatchSnapshot.pendingMicKey)
        if var snap = WatchSnapshot.load() { snap.micOn = value; snap.save() }
        return .result()
    }
}
