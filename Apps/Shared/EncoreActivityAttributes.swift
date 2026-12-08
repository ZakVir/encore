#if os(iOS)
import ActivityKit
import Foundation

public struct EncoreActivityAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var nowTitle: String
        public var nextTitle: String
        public var transitionStyle: String
        public var mixAt: Date
        public var micOn: Bool
        public var micSince: Date?

        public init(
            nowTitle: String,
            nextTitle: String,
            transitionStyle: String,
            mixAt: Date,
            micOn: Bool = false,
            micSince: Date? = nil
        ) {
            self.nowTitle = nowTitle
            self.nextTitle = nextTitle
            self.transitionStyle = transitionStyle
            self.mixAt = mixAt
            self.micOn = micOn
            self.micSince = micSince
        }
    }

    public var partyName: String

    public init(partyName: String) {
        self.partyName = partyName
    }
}
#endif
