import Foundation
import Observation
import WatchConnectivity
import WatchKit
import WidgetKit

/// The Watch's model: the last state from the iPhone, and commands back to it. Progress bars and countdowns run from
/// the state's timestamps. Nothing here talks to the Mac; the iPhone relays.
@MainActor @Observable
final class WatchStore: NSObject {
    static let shared = WatchStore()

    private(set) var state: WatchState?
    private(set) var lastReceived: Date?
    private(set) var reachable = false
    /// A short error from the last command ("Mac not connected").
    private(set) var problem: String?
    private(set) var busy = false

    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    override init() {
        super.init()
        #if DEBUG
        if let demo = WatchDemo.requested {
            state = WatchDemo.state(demo)
            lastReceived = demo == "connect" ? nil : .distantFuture
            reachable = demo != "connect"
            return
        }
        #endif
        if let data = UserDefaults.standard.data(forKey: "lastState"), let saved = try? WatchState.decode(data) { state = saved }
        session?.delegate = self
        session?.activate()
    }

    /// Nothing heard for 10 s while a song should be playing.
    func isStale(at date: Date = .now) -> Bool {
        guard let state, state.isPlaying, !state.micOn else { return false }
        return date.timeIntervalSince(lastReceived ?? state.sentAt) > 10
    }

    /// Not reachable and nothing recent: show "Open Encore on your iPhone".
    func showsConnect(at date: Date = .now) -> Bool {
        if state == nil { return !reachable }
        return !reachable && isStale(at: date) || (!reachable && date.timeIntervalSince(lastReceived ?? .distantPast) > 30)
    }

    // MARK: Commands

    func send(_ command: WatchCommand) {
        problem = nil
        applyOptimistically(command)
        haptic(for: command)
        guard let session else { return }
        guard session.isReachable else {
            // Not reachable right now: queue it; the iPhone runs it when it wakes.
            session.transferUserInfo(command.message)
            return
        }
        busy = true
        // WatchConnectivity answers on its own background queue. Without @Sendable these closures count as main-actor
        // code and Swift 6 stops the app the moment the iPhone answers.
        session.sendMessage(command.message, replyHandler: { @Sendable [weak self] reply in
            let decoded = WatchReply(message: reply)
            Task { @MainActor in
                self?.busy = false
                if let decoded, !decoded.ok { self?.problem = decoded.error ?? "Didn't work"; WKInterfaceDevice.current().play(.failure) }
            }
        }, errorHandler: { @Sendable [weak self] _ in
            Task { @MainActor in
                self?.busy = false
                self?.problem = "iPhone didn't answer"
                self?.session?.transferUserInfo(command.message)
            }
        })
    }

    /// Show the change at once; the iPhone's next state confirms (or corrects) it.
    private func applyOptimistically(_ command: WatchCommand) {
        guard var s = state else { return }
        switch command {
        case .play: s.elapsed = s.elapsed(at: .now); s.sentAt = .now; s.isPlaying = true
        case .pause: s.elapsed = s.elapsed(at: .now); s.sentAt = .now; s.isPlaying = false
        case .mic(let on): s.micOn = on; s.micSince = on ? .now : nil; if !on { s.holdName = nil }
        case .setVolume(let v): s.volume = v
        case .startHold: s.holdName = nil; s.micOn = false
        default: return
        }
        state = s
    }

    private func haptic(for command: WatchCommand) {
        switch command {
        case .mic, .startHold: WKInterfaceDevice.current().play(.start)          // strong
        case .skip, .goToSet, .cancelSkip, .cancelSetChange: WKInterfaceDevice.current().play(.click) // light
        default: break
        }
    }

    func refresh() {
        #if DEBUG
        if WatchDemo.requested != nil { return }
        #endif
        problem = nil
        session?.activate()
        send(.refresh)
    }

    fileprivate func receive(_ incoming: WatchState, keepArtFrom old: WatchState?) {
        // Instant messages come without pictures: keep the ones we have for the same songs and sets.
        let merged = incoming.keepingArt(from: old)
        state = merged
        lastReceived = .now
        if let data = try? merged.encoded() { UserDefaults.standard.set(data, forKey: "lastState") }
        updateSnapshot(merged)
    }

    // MARK: Widgets, complications, Mic control

    private var lastSnapshot: WatchSnapshot?

    /// Shares what the complications and Smart Stack show; reloads them only when it changes in kind.
    private func updateSnapshot(_ s: WatchState) {
        let next = s.holdName.map { ($0, nil as Date?) }
            ?? s.pending.map { ($0.name, $0.at) }
            ?? s.sets.first(where: { $0.status == .upNext || $0.status == .starting }).map { ($0.name, nil as Date?) }
        var cycleStart = lastSnapshot?.cycleStart
        let transitionAt = s.transition?.startsAt
        if let old = lastSnapshot?.transitionAt, let new = transitionAt, abs(old.timeIntervalSince(new)) < 2 {} else { cycleStart = .now }
        let snap = WatchSnapshot(songTitle: s.now?.title, technique: s.transition?.technique, transitionAt: transitionAt,
                                 cycleStart: cycleStart, setName: s.currentSetName, micOn: s.micOn,
                                 nextMomentName: next?.0, nextMomentAt: next?.1)
        guard snap != lastSnapshot else { return }
        let reload = lastSnapshot.map { old in
            old.songTitle != snap.songTitle || old.micOn != snap.micOn || old.technique != snap.technique
                || old.setName != snap.setName || old.nextMomentName != snap.nextMomentName || old.cycleStart != snap.cycleStart
        } ?? true
        snap.save()
        lastSnapshot = snap
        if reload {
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
    }

    /// The Mic control (Control Center, Action button) opened the app: send what it asked for.
    func handlePendingMic() {
        guard let defaults = WatchSnapshot.defaults, defaults.object(forKey: WatchSnapshot.pendingMicKey) != nil else { return }
        let on = defaults.bool(forKey: WatchSnapshot.pendingMicKey)
        defaults.removeObject(forKey: WatchSnapshot.pendingMicKey)
        send(.mic(on: on))
    }

    fileprivate func setReachable(_ value: Bool) { reachable = value }
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let reachable = session.isReachable
        let saved = WatchState(message: session.receivedApplicationContext)
        Task { @MainActor in
            self.setReachable(reachable)
            if let saved { self.receive(saved, keepArtFrom: self.state) }
            if reachable { self.send(.refresh) }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.setReachable(reachable)
            if reachable { self.send(.refresh) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let state = WatchState(message: applicationContext) else { return }
        Task { @MainActor in self.receive(state, keepArtFrom: self.state) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let state = WatchState(message: message) else { return }
        Task { @MainActor in self.receive(state, keepArtFrom: self.state) }
    }
}
