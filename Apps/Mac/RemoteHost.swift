import EncoreKit
import Foundation
import Network
import Observation

/// The Mac side of the iPhone remote (C4). The Mac is the source of truth: it advertises `_encore._tcp`,
/// applies the phone's commands to the engine, and broadcasts state ~5 times a second (and at once on changes).
/// If the network drops, nothing here affects playback.
@MainActor @Observable
final class RemoteHost {
    private(set) var isRunning = false
    private(set) var connectedDevices: [String] = []
    private(set) var port: UInt16?
    private(set) var lastError: String?
    /// Shown on the Mac; the phone enters it once. Stored so reconnects are instant.
    let pairingCode: String

    @ObservationIgnored private var server: RemoteServer?
    @ObservationIgnored private var commandsTask: Task<Void, Never>?
    @ObservationIgnored private var broadcastTask: Task<Void, Never>?
    @ObservationIgnored private weak var engine: PlaybackEngine?
    @ObservationIgnored private var lastMic: MicState?
    @ObservationIgnored private var lastSkip: SkipPlan?
    @ObservationIgnored private var lastSetState: SetState?
    @ObservationIgnored private var lastSetPlan: [SetSummary]?
    @ObservationIgnored private var lastManifest: Manifest?
    @ObservationIgnored private var lastTransitionBar: (id: String, bar: Int)?

    init() {
        KeychainStore.migrate(defaultsKey: "remote.pairingCode", to: "mac-pairing-code")
        if let saved = KeychainStore.string(for: "mac-pairing-code") {
            pairingCode = saved
        } else {
            let code = String(format: "%06d", Int.random(in: 0...999_999))
            KeychainStore.set(code, for: "mac-pairing-code")
            pairingCode = code
        }
    }

    static let preferredPort: NWEndpoint.Port = 52_100

    func start(engine: PlaybackEngine) {
        guard server == nil else { return }
        self.engine = engine
        // A fixed port so "Connect by IP" on the phone works without Bonjour; any free port if it's taken.
        let name = Host.current().localizedName ?? "Encore Mac"
        var server = RemoteServer(serviceName: name, pairingCode: pairingCode, port: Self.preferredPort)
        do {
            try server.start(advertiseBonjour: true)
        } catch {
            server = RemoteServer(serviceName: name, pairingCode: pairingCode)
            do { try server.start(advertiseBonjour: true) } catch {
                lastError = "Couldn’t start the remote connection: \(error.localizedDescription)"
                return
            }
        }
        self.server = server
        server.setSyncSource(packageURL: engine.package?.url)
        isRunning = true
        Task { port = try? await server.waitUntilReady() }
        commandsTask = Task { [weak self] in
            for await incoming in server.incomingCommands {
                self?.handle(incoming)
            }
        }
        broadcastTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.broadcastState()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    /// The party offered to "Sync with Mac Now" on the phone.
    func setSyncSource(_ url: URL?) { server?.setSyncSource(packageURL: url) }

    func stop() {
        commandsTask?.cancel()
        broadcastTask?.cancel()
        server?.stop()
        server = nil
        isRunning = false
    }

    private func handle(_ incoming: RemoteServer.IncomingCommand) {
        guard let engine else { return }
        switch incoming.command {
        case .hello(let deviceName, _):
            if !connectedDevices.contains(deviceName) { connectedDevices.append(deviceName) }
            if let name = engine.manifest?.event.name { server?.broadcast(.manifestChanged(partyName: name)) }
            broadcastManifest(force: true)
            server?.broadcast(.mic(engine.mic))
            broadcastSets(force: true) // a phone that just connected needs the plan and where the night is
        case .play: engine.play()
        case .pause: engine.pause()
        case .mic(let on): engine.setMic(on: on) // desired state, never "toggle"
        case .skip(let trackID, let timing):
            if let plan = engine.planSkip(to: trackID, timing: timing) {
                engine.confirmSkip(plan)
                server?.broadcast(.skipPlan(plan))
            }
        case .cancelSkip: engine.cancelSkip()
        case .goToSet(let id, let timing): engine.goToSet(id, timing: timing)
        case .cancelSetChange:
            // A queued change, else a timed set's countdown. Never a plain skip.
            if engine.pendingSetID != nil { engine.cancelSetChange() } else { engine.cancelScheduledSetChange() }
        case .setVolume(let volume): engine.volume = Float(min(max(volume, 0), 1))
        case .seek(let seconds): engine.seek(toTrackPosition: seconds)
        case .previous: engine.previousTrack()
        case .changeTransition(let technique): engine.changeUpcomingTransition(to: technique)
        case .ping, .requestSync, .requestChunk: break // answered by the server itself (pong, file sync)
        }
        broadcastState()
    }

    /// The set plan (when the manifest changes) and where the night is (when it changes), same cadence as the rest.
    /// The party's manifest for remotes (when it changes): no audio, just what the phone needs to show.
    private func broadcastManifest(force: Bool = false) {
        guard let engine, let server, let manifest = engine.manifest else { return }
        guard force || manifest != lastManifest else { return }
        lastManifest = manifest
        // The phone fetches art and lyrics from the open party's folder.
        server.setSyncSource(packageURL: engine.package?.url)
        guard var data = try? EncoreCoding.encoder().encode(manifest) else { return }
        if data.count > RemoteProtocolConstants.maxFrameSize * 3 / 4 {
            // Very large night: drop the per-beat detail the phone never draws.
            var light = manifest
            light.tracks = light.tracks.mapValues { track in
                var t = track
                t.beatgrid = Beatgrid(beats: [], downbeats: track.beatgrid.downbeats)
                t.vocalActivity = []
                return t
            }
            data = (try? EncoreCoding.encoder().encode(light)) ?? data
        }
        server.broadcast(.partyManifest(partyName: manifest.event.name, json: data))
        server.broadcast(.manifestChanged(partyName: manifest.event.name))
    }

    private func broadcastSets(force: Bool = false) {
        guard let engine, let server else { return }
        broadcastManifest()
        let plan = engine.manifest.map { SetSummary.plan(for: $0) } ?? []
        if force || plan != lastSetPlan {
            lastSetPlan = plan
            server.broadcast(.setPlan(plan))
        }
        let state = SetState(engine: engine)
        if force || state != lastSetState {
            lastSetState = state
            server.broadcast(.setState(state))
        }
    }

    private func broadcastState() {
        guard let engine, let server else { return }
        let track = engine.currentTrack
        let bar = track.map { $0.beatgrid.bar(at: engine.trackPosition) } ?? 0
        server.broadcast(.state(nowTrackID: engine.currentItem.map { $0.momentID ?? $0.trackID }, nextTrackID: engine.nextItem.map { $0.momentID ?? $0.trackID },
                                position: engine.trackPosition, bpm: track?.bpm ?? 0, bar: bar,
                                isPlaying: engine.isPlaying, volume: Double(engine.volume), sentAt: .now))
        if engine.mic != lastMic {
            lastMic = engine.mic
            server.broadcast(.mic(engine.mic))
        }
        broadcastSets()
        // A skip queued here or on a phone, and when it's done or cancelled (so no remote keeps saying "Skipping…").
        let skip = engine.pendingSetID == nil ? engine.pendingSkip : nil
        if skip != lastSkip {
            if let skip { server.broadcast(.skipPlan(skip)) } else if let lastSkip { server.broadcast(.skipFinished(targetTrackID: lastSkip.toTrackID)) }
            lastSkip = skip
        }
        // A mix finished, or was cut short (skip, hold point): tell the phone so it leaves the mixing display.
        if let last = lastTransitionBar,
           engine.transitionStatus == nil || engine.transitionStatus?.transition.id != last.id || (engine.transitionStatus?.progress ?? 0) >= 1 {
            server.broadcast(.transitionFinished(transitionID: last.id, bar: max(last.bar, 0), totalBars: engine.transitionStatus?.totalBars ?? 0))
            lastTransitionBar = nil
        }
        if let status = engine.transitionStatus, status.progress < 1 {
            let id = status.transition.id
            let currentBar = Int(status.barPosition)
            if status.progress <= 0, status.secondsUntil < 20, lastTransitionBar?.id != id {
                server.broadcast(.transitionUpcoming(transitionID: id, bar: 0, totalBars: status.totalBars))
                lastTransitionBar = (id, -1)
            } else if status.progress > 0, status.progress < 1, lastTransitionBar?.bar != currentBar {
                server.broadcast(currentBar == 0 && lastTransitionBar?.bar == -1
                                 ? .transitionStarted(transitionID: id, bar: 0, totalBars: status.totalBars)
                                 : .transitionBar(transitionID: id, bar: currentBar, totalBars: status.totalBars))
                lastTransitionBar = (id, currentBar)
            }
        }
    }
}
