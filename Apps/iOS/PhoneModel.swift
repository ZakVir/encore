import AVFoundation
import EncoreKit
import Foundation
import Network
import Observation
import UIKit

/// The iPhone's state, in one of two modes (C1):
/// - **Remote for Mac** (party night): mirrors the Mac's state and sends commands; the Mac is the source of truth.
/// - **Play on iPhone**: plays a `.encore` with the same engine.
/// Every screen reads from here, so they behave the same in both modes.
@MainActor @Observable
final class PhoneModel {
    enum Mode: Equatable { case local, remote }

    let library = LibraryStore()
    let engine = PlaybackEngine()
    let remote = RemoteClient()

    private(set) var mode: Mode = .local
    /// The person chose Remote for Mac; connect to the first Mac found (or the last one, by IP).
    private(set) var wantsRemote = false
    /// Set by screens that want Now Playing opened (e.g. tapping a moment).
    var nowPlayingRequested = false
    private(set) var connection: RemoteConnectionState = .disconnected
    private(set) var discoveredMacs: [DiscoveredMac] = []
    private(set) var connectedMacName: String?
    var lastMacHost: String {
        get { UserDefaults.standard.string(forKey: "remote.lastHost") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "remote.lastHost") }
    }
    /// The Mac's 6-digit code, kept in the Keychain.
    var pairingCode: String = KeychainStore.string(for: "phone-pairing-code") ?? "" {
        didSet { KeychainStore.set(pairingCode, for: "phone-pairing-code") }
    }

    // Remote mirror (from the Mac's `state` messages).
    private var remoteNowID: String?
    private var remoteNextID: String?
    private var remotePosition: Double = 0
    private var remotePositionAt = Date.now
    private var remotePlaying = false
    private var remoteMic = MicState()
    private var remotePartyName: String?
    private var remoteTransition: (id: String, bar: Int, total: Int, started: Bool)?
    private(set) var remoteSkipPlan: SkipPlan?

    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    @ObservationIgnored private var system: PhoneSystemIntegration?

    init() {
        KeychainStore.migrate(defaultsKey: "remote.pairingCode", to: "phone-pairing-code")
        pairingCode = KeychainStore.string(for: "phone-pairing-code") ?? ""
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        system = PhoneSystemIntegration(model: self)
        listeners.append(Task { [weak self] in
            guard let self else { return }
            for await macs in remote.discoveredMacs {
                self.discoveredMacs = macs
                if self.wantsRemote, self.connection != .connected, self.connectedMacName == nil, let mac = macs.first {
                    self.connect(to: mac)
                }
            }
        })
        listeners.append(Task { [weak self] in
            guard let self else { return }
            for await message in remote.serverMessages { self.handle(message) }
        })
        listeners.append(Task { [weak self] in
            while !Task.isCancelled {
                if let self { self.connection = self.remote.connectionState
                    if self.connection == .connected { self.remote.sendPing() } }
                try? await Task.sleep(for: .seconds(1))
            }
        })
    }

    // MARK: Party

    /// The party on screen: the Mac's party in remote mode (matched by name), else the loaded or first local party.
    var party: PartyItem? {
        if mode == .remote, let name = remotePartyName, let match = library.parties.first(where: { $0.name == name }) { return match }
        if let path = engine.package?.url.standardizedFileURL.path, let loaded = library.parties.first(where: { $0.url.standardizedFileURL.path == path }) { return loaded }
        return library.parties.first
    }

    var manifest: Manifest? { party?.manifest }

    func ensureLoaded() {
        guard mode == .local, engine.package == nil, let party, let package = try? EncorePackage.load(from: party.url) else { return }
        engine.load(package)
    }

    // MARK: Now playing

    var nowTrack: Track? {
        if mode == .remote { return remoteNowID.flatMap { manifest?.displayTrack(for: $0) } }
        ensureLoaded()
        return engine.currentTrack ?? manifest?.playOrder.first.flatMap { manifest?.tracks[$0] }
    }

    var nextTrack: Track? {
        if mode == .remote { return remoteNextID.flatMap { manifest?.displayTrack(for: $0) } }
        return engine.nextTrack
    }

    var position: Double {
        if mode == .remote { return remotePosition + (remotePlaying ? Date.now.timeIntervalSince(remotePositionAt) : 0) }
        return engine.trackPosition
    }

    var isPlaying: Bool { mode == .remote ? remotePlaying : engine.isPlaying }
    var mic: MicState { mode == .remote ? remoteMic : engine.mic }
    var micSeconds: Double { mic.since.map { Date.now.timeIntervalSince($0) } ?? 0 }

    /// "Echo Out" and seconds until the next planned mix.
    var upcomingTransition: (style: String, secondsUntil: Double)? {
        guard let manifest, let now = nowTrack, let next = nextTrack,
              let transition = manifest.transitions.first(where: { $0.from == now.id && $0.to == next.id }) else { return nil }
        if mode == .local, let status = engine.transitionStatus { return (transition.technique.displayName, status.secondsUntil) }
        guard let outTime = now.time(ofBar: transition.outBar) else { return (transition.technique.displayName, 0) }
        return (transition.technique.displayName, max(0, outTime - position))
    }

    /// Bars done (fractional) and total during a mix, for the signature animation; nil outside a transition.
    var mixProgress: (barPosition: Double, totalBars: Int)? {
        if mode == .local, let status = engine.transitionStatus, status.progress > 0, status.progress < 1 {
            return (status.barPosition, status.totalBars)
        }
        if mode == .remote, let t = remoteTransition, t.started { return (Double(t.bar), t.total) }
        return nil
    }

    /// Which mini-player phase applies now (iT1–iT4): countdown under a minute out, unfold ~15 s out, mixing during.
    var miniPlayerPhase: MiniPlayerTransitionView.Phase? {
        if mixProgress != nil { return .mixing }
        guard let seconds = upcomingTransition?.secondsUntil, isPlaying else { return nil }
        if seconds <= 15 { return .unfolding }
        if seconds <= 60 { return .countdown }
        return nil
    }

    /// Seconds left in the current mix (during a transition).
    var mixSecondsRemaining: Int {
        if mode == .local, let status = engine.transitionStatus { return Int(((1 - status.progress) * status.length).rounded()) }
        guard let progress = mixProgress, let bpm = nowTrack?.bpm else { return 0 }
        return Int((Double(progress.totalBars) - progress.barPosition) * 4 * 60 / bpm)
    }

    /// Position in the incoming track during a mix (the scrubber switches to the new song, C3 step 3).
    var incomingPosition: Double {
        if mode == .local, let next = engine.nextItem { return max(0, next.trackPosition(atMixTime: engine.mixTime)) }
        guard let progress = mixProgress, let bpm = nowTrack?.bpm else { return 0 }
        return progress.barPosition * 4 * 60 / bpm
    }

    /// Fraction of the current beat, for pulsing the current bar on the beat.
    var beatFraction: Double {
        guard let track = nowTrack, track.bpm > 0 else { return 0 }
        let beats = position * track.bpm / 60
        return beats - beats.rounded(.down)
    }

    func artURL(for track: Track?) -> URL? {
        guard let art = track?.art, let party else { return nil }
        return party.url.appending(path: art)
    }

    var upcomingQueue: [Track] {
        guard let manifest else { return [] }
        if mode == .local {
            ensureLoaded()
            guard let current = engine.currentItem else { return manifest.playOrder.dropFirst().compactMap { manifest.tracks[$0] } }
            return engine.timeline.filter { $0.start > current.start && $0.momentID == nil && !engine.skippedItemIDs.contains($0.id) }
                .compactMap { manifest.tracks[$0.trackID] }
        }
        // Remote: follow the schedule (moments included), as the Mac does.
        let items = MixSchedule(manifest: manifest).items
        guard let id = remoteNowID, let index = items.firstIndex(where: { ($0.momentID ?? $0.trackID) == id || $0.trackID == id }) else {
            return items.compactMap { manifest.displayTrack(for: $0.momentID ?? $0.trackID) }
        }
        return items[(index + 1)...].compactMap { manifest.displayTrack(for: $0.momentID ?? $0.trackID) }
    }

    /// Opens Now Playing, even if a request is already pending (the flag is reset first so the change always fires).
    func requestNowPlaying() {
        nowPlayingRequested = false
        nowPlayingRequested = true
    }

    // MARK: Controls (same in both modes)

    func togglePlayPause() {
        if mode == .remote { remote.send(isPlaying ? .pause : .play); remotePlaying.toggle() } else { ensureLoaded(); engine.togglePlayPause() }
    }

    /// The Mic button: sends the desired state, never "toggle".
    func setMic(on: Bool) {
        if mode == .remote {
            remote.send(.mic(on: on))
            remoteMic = on ? MicState(isOn: true, since: .now, reason: .button) : MicState()
        } else {
            ensureLoaded()
            if !engine.isPlaying, !engine.mic.isOn, !on { return }
            engine.setMic(on: on)
        }
    }

    func toggleMic() { setMic(on: !mic.isOn) }

    func skipPlans(to target: Track) -> [SkipTiming: SkipPlan] {
        guard let manifest, let now = nowTrack else { return [:] }
        let planner = SkipPlanner()
        let nowIsMoment = manifest.tracks[now.id] == nil
        return Dictionary(uniqueKeysWithValues: SkipTiming.allCases.compactMap { timing in
            var plan = try? planner.plan(manifest: manifest, from: now.id, at: position, to: target.id, timing: timing)
            // A moment is current: it isn't a manifest track, so plan from its stand-in track (same beat grid as its source).
            if plan == nil, nowIsMoment { plan = try? planner.plan(from: now, at: position, to: target, timing: timing, outOfPerformance: manifest.moment(id: now.id)?.kind == .performance) }
            return plan.map { (timing, $0) }
        })
    }

    func skip(to target: Track, timing: SkipTiming) {
        if mode == .remote {
            remote.send(.skip(to: target.id, timing: timing))
        } else if let plan = engine.planSkip(to: target.id, timing: timing) {
            engine.confirmSkip(plan)
        }
    }

    func cancelSkip() { mode == .remote ? remote.send(.cancelSkip) : engine.cancelSkip() }

    func setVolume(_ volume: Double) {
        if mode == .remote { remote.send(.setVolume(volume)) } else { engine.volume = Float(volume) }
    }

    // MARK: Connecting to the Mac (C4)

    func startBrowsing() { remote.startBrowsing() }

    func connect(to mac: DiscoveredMac) {
        engine.pause()
        mode = .remote
        connectedMacName = mac.name
        remote.connect(to: mac.endpoint, deviceName: UIDevice.current.name, pairingCode: pairingCode.isEmpty ? nil : pairingCode)
    }

    /// The manual fallback: "Connect by IP".
    func connect(host: String, port: UInt16 = 52_100) {
        engine.pause()
        mode = .remote
        connectedMacName = host
        lastMacHost = host
        let parts = host.split(separator: ":")
        let address = String(parts.first ?? "")
        let explicitPort = parts.count > 1 ? UInt16(parts[1]) ?? port : port
        remote.connect(host: address, port: explicitPort, deviceName: UIDevice.current.name, pairingCode: pairingCode.isEmpty ? nil : pairingCode)
    }

    private(set) var syncProgress: Double?
    private(set) var syncError: String?

    /// "Sync with Mac Now": copies the Mac's party over the same connection (resumable, skips unchanged files).
    func syncWithMac() async {
        syncProgress = 0
        syncError = nil
        do {
            _ = try await remote.syncParty(into: library.mixesFolder) { fraction in
                Task { @MainActor in self.syncProgress = fraction }
            }
            await library.rescan()
        } catch {
            syncError = error.localizedDescription
        }
        syncProgress = nil
    }

    /// "Remote for Mac" chosen: switch right away, then connect to a found Mac or the last address.
    func chooseRemote() {
        wantsRemote = true
        mode = .remote
        startBrowsing()
        if let mac = discoveredMacs.first { connect(to: mac) }
        else if !lastMacHost.isEmpty { connect(host: lastMacHost) }
    }

    func disconnect() {
        wantsRemote = false
        remote.disconnect()
        mode = .local
        connectedMacName = nil
    }

    private func handle(_ message: ServerMessage) {
        switch message {
        case let .state(nowTrackID, nextTrackID, position, _, _, isPlaying, _, _):
            // A new song is playing: any mix display from before is over.
            if nowTrackID != remoteNowID { remoteTransition = nil }
            remoteNowID = nowTrackID
            remoteNextID = nextTrackID
            remotePosition = position
            remotePositionAt = .now
            remotePlaying = isPlaying
        case .mic(let state):
            remoteMic = state
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .manifestChanged(let name):
            remotePartyName = name
        case let .transitionUpcoming(id, bar, total):
            remoteTransition = (id, bar, total, false)
        case let .transitionStarted(id, bar, total), let .transitionBar(id, bar, total):
            remoteTransition = (id, bar, total, true)
        case .transitionFinished:
            remoteTransition = nil
        case .skipPlan(let plan):
            remoteSkipPlan = plan
        case .skipFinished:
            remoteSkipPlan = nil
        case .pairingResult(let accepted, let reason):
            if !accepted { connection = .failed(reason ?? "The Mac didn’t accept the pairing code.") }
        default:
            break
        }
    }
}
