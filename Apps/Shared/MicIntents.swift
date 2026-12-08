import AppIntents
import CoreFoundation
import Foundation

public enum EncoreDarwinNotifications {
    public static let mic = "app.encore.mic"
    public static let playback = "app.encore.playback"

    public static func post(_ name: String) {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(
            center,
            CFNotificationName(name as CFString),
            nil,
            nil,
            true
        )
    }
}

#if os(iOS)
import ActivityKit

public struct ToggleMicIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Toggle Mic"
    public static let description = IntentDescription("Fades the party music out for an announcement, or resumes it.")

    @Parameter(title: "Mic On")
    public var on: Bool

    public init() {
        self.on = true
    }

    public init(on: Bool) {
        self.on = on
    }

    public func perform() async throws -> some IntentResult {
        EncoreDarwinNotifications.post(EncoreDarwinNotifications.mic)
        return .result()
    }
}

public struct TogglePlaybackIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Play or Pause"
    public static let description = IntentDescription("Pauses or resumes the party mix.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        EncoreDarwinNotifications.post(EncoreDarwinNotifications.playback)
        return .result()
    }
}

public struct ControlMicIntent: SetValueIntent {
    public static let title: LocalizedStringResource = "Mic"
    public static let description = IntentDescription("Fades the party music out for an announcement, or resumes it.")

    @Parameter(title: "Mic On")
    public var value: Bool

    public init() {
        self.value = false
    }

    public func perform() async throws -> some IntentResult {
        EncoreDarwinNotifications.post(EncoreDarwinNotifications.mic)
        return .result()
    }
}
#endif
