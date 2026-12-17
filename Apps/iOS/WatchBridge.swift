import EncoreKit
import Foundation
import UIKit
import WatchConnectivity

/// The iPhone's side of the Apple Watch companion. The Watch talks only to the iPhone (watchOS apps can't open their
/// own sockets to the Mac, TN3135): commands run through the same PhoneModel functions as the iPhone's buttons, so
/// they reach the Mac in remote mode or the local engine otherwise. State goes back as a compact `WatchState`.
@MainActor
final class WatchBridge: NSObject {
    private weak var model: PhoneModel?
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }
    private var timer: Timer?
    private var lastSent: WatchState?
    private var lastSentAt = Date.distantPast
    private var lastContextAt = Date.distantPast
    private var artCache: [String: Data] = [:]

    init(model: PhoneModel) {
        self.model = model
        super.init()
        guard let session else { return }
        session.delegate = self
        session.activate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // MARK: State → Watch

    /// Sends instantly when something the Watch shows changed in kind (Mic, hold, playing, mix start/end, song,
    /// pending change), at most twice a second; keeps the application context fresh every few seconds otherwise.
    private func tick() {
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
              let state = makeState() else { return }
        let changed = lastSent.map { !Self.sameShape($0, state) } ?? true
        let now = Date.now
        if changed, now.timeIntervalSince(lastSentAt) >= 0.5, session.isReachable {
            session.sendMessage(state.withoutArt.message, replyHandler: nil, errorHandler: nil)
            lastSentAt = now
        }
        // The context always holds the latest (with pictures); refresh it on change or every 5 s.
        if changed || now.timeIntervalSince(lastContextAt) >= 5 {
            try? session.updateApplicationContext(state.message)
            lastContextAt = now
        }
        if changed { lastSent = state }
    }

    /// Two states differ in a way worth an instant message (not just the clock moving on).
    static func sameShape(_ a: WatchState, _ b: WatchState) -> Bool {
        var x = a.withoutArt, y = b.withoutArt
        x.sentAt = .distantPast; y.sentAt = .distantPast
        // Elapsed drifts every tick; only a jump (seek, new song) matters.
        let jumped = abs(a.elapsed(at: .now) - b.elapsed(at: .now)) > 2
        x.elapsed = 0; y.elapsed = 0
        // Countdown dates wobble by a few ms between ticks.
        if let s1 = x.transition?.startsAt, let s2 = y.transition?.startsAt, abs(s1.timeIntervalSince(s2)) < 1 { y.transition?.startsAt = s1 }
        if let p1 = x.pending?.at, let p2 = y.pending?.at, abs(p1.timeIntervalSince(p2)) < 1 { y.pending?.at = p1 }
        return x == y && !jumped
    }

    func makeState() -> WatchState? {
        guard let model else { return nil }
        let manifest = model.manifest
        let now = Date.now
        var state = WatchState(sentAt: now)
        state.partyName = model.party?.name
        state.route = model.mode == .remote ? "iPhone · Mac" : "iPhone"
        state.macMissing = model.mode == .remote && model.connection != .connected
        state.isPlaying = model.isPlaying
        state.volume = model.volume
        state.micOn = model.mic.isOn
        state.micSince = model.mic.since
        if let track = model.nowTrack {
            state.now = song(track)
            state.elapsed = model.nowElapsed
            state.duration = model.nowDuration
        }
        if let upcoming = model.upcomingTransition {
            let bpm = model.nowTrack?.bpm ?? 120
            let bar = 60 / max(bpm, 1) * 4
            var bars = 1
            if let manifest, let a = model.nowTrack, let b = model.nextTrack,
               let t = manifest.transitions.first(where: { $0.from == a.id && $0.to == b.id }) { bars = t.lengthBars }
            var startsAt = now.addingTimeInterval(upcoming.secondsUntil)
            if let mix = model.mixProgress {
                bars = mix.totalBars
                startsAt = now.addingTimeInterval(-mix.barPosition * bar)
            }
            state.transition = .init(technique: upcoming.style, startsAt: startsAt, lengthBars: bars,
                                     length: upcoming.style == "Next Song" ? 0 : Double(bars) * bar,
                                     next: model.nextTrack.map { song($0) })
        }
        // Hold points: a moment waiting behind the mic, or a set-end hold.
        if let held = model.holdingForSetID {
            state.holdName = model.setName(for: held)
            state.holdArt = model.setArtURL(for: held).flatMap { thumbnail($0, key: "holdset:" + held) }
        } else if model.mic.isOn, model.mic.reason == .holdPoint {
            state.holdName = model.mic.momentName ?? "the next moment"
            state.holdArt = model.nextTrack.flatMap { model.artURL(for: $0) }.flatMap { thumbnail($0, key: "hold") }
        }
        if model.hasSets {
            state.currentSetID = model.currentSetID
            state.currentSetName = model.currentSet?.name
            state.sets = model.sets.map { s in
                let status: WatchState.SetRow.Status = switch model.setStatus(for: s.id) {
                case .playing: .playing
                case .starting: .starting
                case .upNext: .upNext
                case .done: .done
                case .later: .later
                }
                return .init(id: s.id, name: s.name, kind: s.kind, rule: s.startDescription, status: status,
                             art: model.setArtURL(for: s.id).flatMap { thumbnail($0, key: "set:" + s.id, side: Self.rowSide) })
            }
        }
        // Up Next: the next ~10 songs with the transition into each.
        var previous = model.nowTrack
        state.queue = model.upcomingQueueEntries.prefix(10).map { entry in
            var label: String?
            if let manifest, let p = previous,
               let t = manifest.transitions.first(where: { $0.from == p.id && $0.to == entry.track.id }) {
                label = "\(t.technique.displayName) · \(t.lengthBars) bars"
            }
            previous = entry.track
            return .init(song: song(entry.track, side: Self.rowSide), transitionLabel: label,
                         setID: entry.setID, setName: entry.setID.flatMap { model.setName(for: $0) })
        }
        if let pendingSkip = model.pendingSkipInfo {
            state.pending = .init(kind: .skip, name: pendingSkip.name, at: pendingSkip.seconds.map { now.addingTimeInterval($0) })
        } else if let id = model.pendingSetID, let name = model.setName(for: id) {
            state.pending = .init(kind: .set, name: name, at: model.pendingStartsIn.map { now.addingTimeInterval($0) })
        }
        return state
    }

    /// Cover sizes in pixels: Now Playing and mixing, and the small list rows.
    private static let coverSide: CGFloat = 128, rowSide: CGFloat = 64

    private func song(_ track: Track, side: CGFloat = coverSide) -> WatchState.Song {
        let art = model?.artURL(for: track).flatMap { thumbnail($0, key: track.id, side: side) }
        return .init(id: track.id, title: track.title, artist: track.artist, art: art)
    }

    /// A small square JPEG of a cover, cached per song and size.
    private func thumbnail(_ url: URL, key: String, side: CGFloat = coverSide) -> Data? {
        let key = "\(key)@\(Int(side))"
        if let cached = artCache[key] { return cached }
        guard let image = UIImage(contentsOfFile: url.path), image.size.width > 0, image.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1 // real pixels, not the iPhone's 3x
        format.opaque = true
        let fill = max(side / image.size.width, side / image.size.height)
        let size = CGSize(width: image.size.width * fill, height: image.size.height * fill)
        let small = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        let data = small.jpegData(compressionQuality: 0.7)
        artCache[key] = data
        return data
    }

    // MARK: Commands ← Watch

    func handle(_ command: WatchCommand) -> WatchReply {
        guard let model else { return WatchReply(ok: false, error: "Encore isn't ready") }
        if model.mode == .remote, model.connection != .connected, command != .refresh {
            return WatchReply(ok: false, error: "Mac not connected")
        }
        switch command {
        case .play:
            if !model.isPlaying { model.togglePlayPause() }
        case .pause:
            if model.isPlaying { model.togglePlayPause() }
        case .setVolume(let v):
            model.setVolume(min(1, max(0, v)))
        case .mic(let on):
            model.setMic(on: on)
        case .startHold:
            if let held = model.holdingForSetID {
                model.goToSet(held, timing: .nextBar)
            } else if model.mic.isOn {
                model.setMic(on: false)
            } else {
                return WatchReply(ok: false, error: "Nothing is waiting")
            }
        case .skip(let id, let timing):
            guard let track = model.manifest?.tracks[id] else { return WatchReply(ok: false, error: "Song not found") }
            model.skip(to: track, timing: Self.timing(timing))
        case .cancelSkip:
            model.cancelSkip()
        case .goToSet(let id, let timing):
            model.goToSet(id, timing: Self.timing(timing))
        case .cancelSetChange:
            model.cancelSetChange()
        case .refresh:
            lastSent = nil
        }
        // Answer with fresh state soon after the change lands.
        lastSent = nil
        return WatchReply(ok: true)
    }

    static func timing(_ t: WatchCommand.Timing) -> SkipTiming {
        switch t {
        case .nextBar: .nextBar
        case .phraseEnd: .phraseEnd
        case .now: .nextBeat
        }
    }
}

extension WatchBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.lastSent = nil }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.lastSent = nil }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        guard let command = WatchCommand(message: message) else { replyHandler(WatchReply(ok: false, error: "Unknown command").message); return }
        nonisolated(unsafe) let reply = replyHandler
        Task { @MainActor in reply(self.handle(command).message) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let command = WatchCommand(message: message) else { return }
        Task { @MainActor in _ = self.handle(command) }
    }

    /// Commands queued while the iPhone wasn't reachable.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let command = WatchCommand(message: userInfo) else { return }
        Task { @MainActor in _ = self.handle(command) }
    }
}
