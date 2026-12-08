import Foundation

/// The Mic button state machine (B4). Shared by the Mac (source of truth) and the iPhone.
/// Devices send the *desired* state (`mic(on:)`), never "toggle", so two quick taps can't fight.
public struct MicState: Codable, Sendable, Equatable {
    public enum Reason: String, Codable, Sendable { case button, holdPoint = "hold_point" }

    public var isOn: Bool
    public var since: Date?
    public var reason: Reason?
    /// For hold points: the moment the button will start ("Start Couple Dance").
    public var momentName: String?

    public init(isOn: Bool = false, since: Date? = nil, reason: Reason? = nil, momentName: String? = nil) {
        self.isOn = isOn
        self.since = since
        self.reason = reason
        self.momentName = momentName
    }

    public var buttonTitle: String {
        guard isOn else { return "Mic" }
        if reason == .holdPoint, let momentName { return "Start \(momentName)" }
        return "Resume Music"
    }
}

/// Sample-accurate equal-power fades for the Mic button, applied after the limiter.
public struct MicFader: Sendable {
    public var fadeOutSeconds: Double
    public var fadeInSeconds: Double

    public init(fadeOutSeconds: Double = 1.5, fadeInSeconds: Double = 2) {
        self.fadeOutSeconds = fadeOutSeconds
        self.fadeInSeconds = fadeInSeconds
    }

    /// Gain at `t` seconds into a fade-out (1 → 0), equal-power.
    public func fadeOutGain(at t: Double) -> Float {
        guard fadeOutSeconds > 0 else { return 0 }
        let x = min(max(t / fadeOutSeconds, 0), 1)
        return Float(cos(x * .pi / 2))
    }

    /// Gain at `t` seconds into a fade-in (0 → 1), equal-power. Always ends at exactly 1 (full planned volume).
    public func fadeInGain(at t: Double) -> Float {
        guard fadeInSeconds > 0, t < fadeInSeconds else { return 1 }
        let x = max(t / fadeInSeconds, 0)
        return Float(sin(x * .pi / 2))
    }

    /// Applies a fade-out to `buffer` starting at `startFrame`; samples after the fade are silenced.
    /// Returns the frame where playback pauses (the resume point).
    @discardableResult
    public func applyFadeOut(_ buffer: inout [Float], startFrame: Int, sampleRate: Double) -> Int {
        let length = Int(fadeOutSeconds * sampleRate)
        for i in startFrame..<buffer.count {
            let offset = i - startFrame
            buffer[i] *= offset < length ? fadeOutGain(at: Double(offset) / sampleRate) : 0
        }
        return min(startFrame + length, buffer.count)
    }

    public func applyFadeIn(_ buffer: inout [Float], sampleRate: Double) {
        let length = min(Int(fadeInSeconds * sampleRate), buffer.count)
        for i in 0..<length { buffer[i] *= fadeInGain(at: Double(i) / sampleRate) }
    }
}
