import AVFoundation
import EncoreKit
import Foundation
import Network
import Observation
import UIKit

/// One upcoming song and, for events with sets, the set it plays in.
struct QueueEntry {
    let track: Track
    let setID: String?
}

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
    /// Codes are kept per Mac (each Mac has its own); this one is the code saved by earlier versions or a launch argument.
    var pairingCode: String = KeychainStore.string(for: "phone-pairing-code") ?? "" {
        didSet { KeychainStore.set(pairingCode, for: "phone-pairing-code") }
    }

    /// Asks for a Mac's pairing code (first time, or when the saved one is refused).
    struct PairingRequest: Identifiable, Equatable { var id: String { macName }; let macName: String; let wrongCode: Bool }
    var pairingRequest: PairingRequest?

    /// Codes to try for a Mac, best first: the one that worked for it, then ones that worked elsewhere (it may be the
    /// same Mac under another name or address).
    private func codes(for mac: String) -> [String] {
        var seen = Set<String>()
        return [KeychainStore.string(for: "phone-pairing-code." + mac), pairingCode, KeychainStore.string(for: "phone-pairing-code." + lastMacHost)]
            .compactMap { $0 }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private struct Attempt { let macName: String; let endpoint: NWEndpoint?; let host: String?; var codes: [String]; let typed: Bool }
    @ObservationIgnored private var attempt: Attempt?

    /// The code typed in the pairing sheet. It's saved only once the Mac accepts it.
    func pair(with macName: String, code: String) {
        pairingRequest = nil
        if let mac = discoveredMacs.first(where: { $0.name == macName }) {
            begin(Attempt(macName: macName, endpoint: mac.endpoint, host: nil, codes: [code], typed: true))
        } else {
            begin(Attempt(macName: macName, endpoint: nil, host: macName, codes: [code], typed: true))
        }
    }

    private func begin(_ new: Attempt) {
        engine.pause()
        mode = .remote
        wantsRemote = true
        if new.codes.first != nil { pairingRequest = nil }
        UserDefaults.standard.set(true, forKey: "remote.wanted")
        guard let code = new.codes.first else {
            wantsRemote = false // ask once, not every time the list of Macs refreshes
            pairingRequest = PairingRequest(macName: new.macName, wrongCode: new.typed)
            return
        }
        attempt = new
        connectedMacName = new.macName
        if let endpoint = new.endpoint {
            lastMacName = new.macName
            remote.connect(to: endpoint, deviceName: UIDevice.current.name, pairingCode: code)
        } else if let host = new.host {
            lastMacName = nil // joined by IP: go back to this address
            lastMacHost = host
            let parts = host.split(separator: ":")
            remote.connect(host: String(parts.first ?? ""), port: parts.count > 1 ? UInt16(parts[1]) ?? 52_100 : 52_100,
                           deviceName: UIDevice.current.name, pairingCode: code)
        }
    }

    /// Once a second: keep a code that worked; move on from one that didn't; ask when none is left.
    private func followAttempt() {
        guard var current = attempt else { return }
        if connection == .connected {
            KeychainStore.set(current.codes[0], for: "phone-pairing-code." + current.macName)
            if pairingCode != current.codes[0] { pairingCode = current.codes[0] }
            attempt = nil
            pairingRequest = nil
            return
        }
        // A lone, proven code gets longer: the Mac may just be asleep or restarting.
        let proven = KeychainStore.string(for: "phone-pairing-code." + current.macName) == current.codes[0] && current.codes.count == 1
        guard remote.pairingRejected || remote.unansweredAttempts >= (proven ? 4 : 1) else { return }
        current.codes.removeFirst()
        if current.codes.isEmpty {
            attempt = nil
            remote.disconnect()
            connectedMacName = nil
            wantsRemote = false
            pairingRequest = PairingRequest(macName: current.macName, wrongCode: true)
        } else {
            begin(current)
        }
    }

    /// The Mac used last, so Remote goes back to it and not just to the first one found.
    private var lastMacName: String? {
        get { UserDefaults.standard.string(forKey: "remote.lastMacName") }
        set { UserDefaults.standard.set(newValue, forKey: "remote.lastMacName") }
    }
    private func preferredMac(in macs: [DiscoveredMac]) -> DiscoveredMac? {
        if let lastMacName { return macs.first { $0.name == lastMacName } }
        return macs.count == 1 ? macs[0] : nil
    }

    // Remote mirror (from the Mac's `state` messages).
    private var remoteNowID: String?
    private var remoteNextID: String?
    private var remotePosition: Double = 0
    private var remotePositionAt = Date.now
    private var remotePlaying = false
    private var remoteMic = MicState()
    private var remotePartyName: String?
    /// The Mac's party as it streams it (manifest only, no audio), written to a cache folder so views can read it.
    private var remoteParty: PartyItem?
    private var remoteTransition: (id: String, bar: Int, total: Int, started: Bool)?
    private(set) var remoteSkipPlan: SkipPlan?
    // Sets, from the Mac's `setPlan` / `setState` messages (format v2).
    private var remoteSetPlan: [SetSummary] = []
    private var remoteSetState = SetState()

    /// A short confirmation shown at the top of the screen ("Added “Song” — plays next"); clears itself.
    private(set) var notice: String?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    @ObservationIgnored private var system: PhoneSystemIntegration?
    @ObservationIgnored private var watch: WatchBridge?
    /// Master volume as last set (the slider, the Watch's Crown).
    private(set) var volume: Double = 1
    @ObservationIgnored private var volumeSetAt = Date.distantPast

    init() {
        KeychainStore.migrate(defaultsKey: "remote.pairingCode", to: "phone-pairing-code")
        pairingCode = KeychainStore.string(for: "phone-pairing-code") ?? ""
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        system = PhoneSystemIntegration(model: self)
        watch = WatchBridge(model: self)
        // Last used as a remote: go straight back to that Mac.
        if UserDefaults.standard.bool(forKey: "remote.wanted") { chooseRemote() }
        listeners.append(Task { [weak self] in
            guard let self else { return }
            for await macs in remote.discoveredMacs {
                self.discoveredMacs = macs
                if self.wantsRemote, self.connection != .connected, self.connectedMacName == nil, let mac = self.preferredMac(in: macs) {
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
                    self.followAttempt()
                    if self.connection == .connected { self.remote.sendPing() } }
                try? await Task.sleep(for: .seconds(1))
            }
        })
    }

    // MARK: Party

    /// The party on screen: the Mac's party in remote mode (matched by name), else the loaded or first local party.
    var party: PartyItem? {
        if mode == .remote {
            if let remoteParty { return remoteParty }
            if let name = remotePartyName, let match = library.parties.first(where: { $0.name == name }) { return match }
            return nil
        }
        if let path = engine.package?.url.standardizedFileURL.path, let loaded = library.parties.first(where: { $0.url.standardizedFileURL.path == path }) { return loaded }
        return library.parties.first
    }

    var manifest: Manifest? { party?.manifest }

    func ensureLoaded() {
        guard mode == .local, engine.package == nil, let party, let package = try? EncorePackage.loadWorking(from: party.url) else { return }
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

    /// The playing song's entry when it plays in a playlist set (its trims and cuts shape the time shown).
    private var nowPlaylistEntry: BlockEntry? {
        guard let manifest, let now = nowTrack, let setID = manifest.setID(forTrack: now.id),
              let set = manifest.set(id: setID), set.isPlaylist else { return nil }
        return set.timeline.lazy.flatMap(\.entries).first { $0.trackID == now.id }
    }

    var nowIsPlaylist: Bool { nowPlaylistEntry != nil }

    /// Length as it plays: a playlist song's trimmed length minus its cuts; the whole song otherwise.
    var nowDuration: Double {
        guard let now = nowTrack else { return 0 }
        guard let entry = nowPlaylistEntry else { return now.duration }
        let from = entry.playFrom ?? 0, to = min(entry.playTo ?? now.duration, now.duration)
        return max(0, to - from - entry.keptCuts(from: from, to: to).reduce(0) { $0 + $1.length })
    }

    /// Time into the song as it plays (skipping trimmed and cut parts).
    var nowElapsed: Double {
        guard let now = nowTrack, let entry = nowPlaylistEntry else { return position }
        let from = entry.playFrom ?? 0, to = min(entry.playTo ?? now.duration, now.duration)
        let p = min(max(position, from), to)
        let removed = entry.keptCuts(from: from, to: to).reduce(0) { $0 + max(0, min(p, $1.to) - $1.from) }
        return min(max(0, p - from - removed), nowDuration)
    }

    /// Styles the next transition can switch to right now (none in a playlist set or once the mix has started).
    var transitionOptions: [Technique] {
        guard !nowIsPlaylist, mixProgress == nil, upcomingTransition != nil else { return [] }
        if mode == .local, engine.changeableTransition == nil { return [] }
        return PlaybackEngine.liveTechniques
    }

    func changeTransition(_ technique: Technique) {
        if mode == .remote { remote.send(.changeTransition(technique)) } else { engine.changeUpcomingTransition(to: technique) }
        showNotice("Next transition: \(technique.displayName)")
    }

    func previousTrack() {
        if mode == .remote { remote.send(.previous) } else { engine.previousTrack() }
    }

    /// Scrubbing: `elapsed` is the time shown (playlist songs skip trims and cuts); sent as a file position.
    /// A spot in the song's own file (a lyric line).
    func seek(toTrack time: Double) {
        if mode == .remote { remote.send(.seek(time)); remotePosition = time; remotePositionAt = .now } else { engine.seek(toTrackPosition: time) }
    }

    func seek(toElapsed elapsed: Double) {
        guard let now = nowTrack else { return }
        var position = elapsed
        if let entry = nowPlaylistEntry {
            let from = entry.playFrom ?? 0, to = min(entry.playTo ?? now.duration, now.duration)
            position = from + elapsed
            for cut in entry.keptCuts(from: from, to: to) where position >= cut.from { position += cut.length }
        }
        if mode == .remote {
            remote.send(.seek(position))
            remotePosition = position
            remotePositionAt = .now
        } else {
            engine.seek(toTrackPosition: position)
        }
    }

    /// "Echo Out" and seconds until the next planned mix (none in a playlist set: songs don't blend there).
    var upcomingTransition: (style: String, secondsUntil: Double)? {
        if nowPlaylistEntry != nil {
            // Playlist: no blend, but the switch still gets its countdown and next-song animation.
            guard nextTrack != nil else { return nil }
            return ("Next Song", max(0, nowDuration - nowElapsed))
        }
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

    var upcomingQueue: [Track] { upcomingQueueEntries.map(\.track) }

    /// What's coming, each song with the set it plays in (nil unless the event has sets).
    @ObservationIgnored private var nightCache: (manifest: Manifest, items: [MixSchedule.Item])?
    private func nightOrder(_ manifest: Manifest) -> [MixSchedule.Item] {
        if let nightCache, nightCache.manifest == manifest { return nightCache.items }
        let items = MixSchedule.nightOrder(manifest)
        nightCache = (manifest, items)
        return items
    }

    /// The playing entry: in the set that's on, when a song is planned in more than one.
    private func nowIndex(in items: [MixSchedule.Item], id: String) -> Int? {
        func matches(_ i: MixSchedule.Item) -> Bool { (i.momentID ?? i.trackID) == id || i.trackID == id }
        return items.firstIndex { matches($0) && $0.setID == currentSetID } ?? items.firstIndex(where: matches)
    }

    /// Songs and moments before the one playing, in the night's order.
    var playedQueueEntries: [QueueEntry] {
        guard let manifest, let now = nowTrack else { return [] }
        let items = nightOrder(manifest)
        guard let index = nowIndex(in: items, id: now.id) else { return [] }
        return items[..<index].compactMap { item in
            manifest.displayTrack(for: item.momentID ?? item.trackID).map { QueueEntry(track: $0, setID: manifest.hasSets ? item.setID : nil) }
        }
    }

    var upcomingQueueEntries: [QueueEntry] {
        guard let manifest else { return [] }
        let withSets = manifest.hasSets
        if mode == .local {
            ensureLoaded()
            guard let current = engine.currentItem else {
                return manifest.playOrder.dropFirst().compactMap { id in
                    manifest.tracks[id].map { QueueEntry(track: $0, setID: withSets ? manifest.setID(forTrack: id) : nil) }
                }
            }
            // The planned order (never the clock's: seeking moves start times around).
            let items = engine.queueItems
            let now = items.firstIndex { $0.queueID == current.queueID } ?? -1
            return items[(now + 1)...].compactMap { item in
                manifest.displayTrack(for: item.momentID ?? item.trackID).map { QueueEntry(track: $0, setID: withSets ? item.setID : nil) }
            }
        }
        // Remote: the night's planned order (moments included), the same list the Mac shows.
let items = nightOrder(manifest)
        func entry(_ item: MixSchedule.Item) -> QueueEntry? {
            manifest.displayTrack(for: item.momentID ?? item.trackID).map { QueueEntry(track: $0, setID: withSets ? item.setID : nil) }
        }
        guard let id = remoteNowID, let index = nowIndex(in: items, id: id) else {
            return items.compactMap(entry)
        }
        return items[(index + 1)...].compactMap(entry)
    }

    /// Opens Now Playing, even if a request is already pending (the flag is reset first so the change always fires).
    func requestNowPlaying() {
        nowPlayingRequested = false
        nowPlayingRequested = true
    }

    // MARK: Notices and added songs

    func showNotice(_ text: String) {
        notice = text
        UIAccessibility.post(notification: .announcement, argument: text)
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    /// After "Add Song" put a song into the party: confirm, and re-read the library so the queue shows it.
    func songAdded(_ message: String) {
        showNotice(message)
        Task { await library.rescan() }
    }

    // MARK: Controls (same in both modes)

    /// Play/Pause. Pause is the announcement fade (the music fades out over 1.5 s and waits); Play fades back in.
    func togglePlayPause() {
        if mic.isOn { setMic(on: false); return }
        if isPlaying { setMic(on: true); return }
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
        let landing = MixSchedule.plannedEntry(manifest, for: target.id, preferring: currentSetID) // where the Mac will bring it in
        return Dictionary(uniqueKeysWithValues: SkipTiming.allCases.compactMap { timing in
            var plan = try? planner.plan(manifest: manifest, from: now.id, at: position, to: target.id, timing: timing, landing: landing)
            // A moment is current: it isn't a manifest track, so plan from its stand-in track (same beat grid as its source).
            if plan == nil, nowIsMoment { plan = try? planner.plan(from: now, at: position, to: target, timing: timing, outOfPerformance: manifest.moment(id: now.id)?.kind == .performance) }
            return plan.map { (timing, $0) }
        })
    }

    /// Seconds until a spot in the playing song is reached (sections cut out of it don't count).
    func secondsUntil(_ time: Double) -> Double {
        guard let manifest, let now = nowTrack else { return max(0, time - position) }
        let items = nightOrder(manifest)
        guard let index = nowIndex(in: items, id: now.id) else { return max(0, time - position) }
        return items[index].playedSeconds(from: position, to: time)
    }

    func skip(to target: Track, timing: SkipTiming) {
        if mode == .remote {
            remote.send(.skip(to: target.id, timing: timing))
        } else if let plan = engine.planSkip(to: target.id, timing: timing) {
            engine.confirmSkip(plan)
        }
    }

    func cancelSkip() { mode == .remote ? remote.send(.cancelSkip) : engine.cancelSkip() }

    /// A queued skip: the song it goes to and seconds until it starts (when known).
    var pendingSkipInfo: (name: String, seconds: Double?)? {
        if mode == .remote {
            guard let plan = remoteSkipPlan else { return nil }
            return (manifest?.tracks[plan.toTrackID]?.title ?? plan.toTrackID, nil)
        }
        guard let plan = engine.pendingSkip else { return nil }
        return (manifest?.tracks[plan.toTrackID]?.title ?? plan.toTrackID, engine.secondsUntilSkip)
    }

    func setVolume(_ volume: Double) {
        guard abs(volume - self.volume) > 0.004 else { return } // only a change the person made
        self.volume = volume
        volumeSetAt = .now
        if mode == .remote { remote.send(.setVolume(volume)) } else { engine.volume = Float(volume) }
    }

    // MARK: Sets

    /// Where the night is among the sets: the Mac's in remote mode, the local engine's otherwise.
    var setState: SetState { mode == .remote ? remoteSetState : SetState(engine: engine) }

    /// The event's sets in running order (the Mac's plan in remote mode; from the file otherwise).
    var sets: [SetSummary] {
        if mode == .remote, !remoteSetPlan.isEmpty { return remoteSetPlan }
        return manifest.map { SetSummary.plan(for: $0) } ?? []
    }

    /// Set controls only appear for events with more than one set; v1 files look as before.
    var hasSets: Bool { sets.count > 1 }

    var currentSetID: String? {
        if let id = setState.currentSetID { return id }
        if mode == .remote, let nowID = remoteNowID, let id = manifest?.setID(forTrack: nowID) { return id }
        return manifest?.startSet?.id
    }
    var currentSet: SetSummary? { currentSetID.flatMap { id in sets.first { $0.id == id } } }
    var pendingSetID: String? { setState.pendingSetID }
    var pendingStartsIn: Double? { setState.pendingStartsIn }
    /// A set-end hold is waiting: the set "Start <set>" begins.
    var holdingForSetID: String? { setState.holdingForSetID }
    var scheduledSetID: String? { setState.scheduledSetID }
    var scheduledIn: Double? { setState.scheduledIn }

    /// The set "Next Set" goes to: the held set, else the next one in order.
    var nextSetID: String? {
        if let held = holdingForSetID { return held }
        guard let current = currentSetID else { return nil }
        if let next = manifest?.nextSet(after: current) { return next.id }
        guard manifest == nil, let index = sets.firstIndex(where: { $0.id == current }), index + 1 < sets.count else { return nil }
        return sets[index + 1].id
    }

    func setName(for id: String) -> String? { sets.first { $0.id == id }?.name }

    func setStatus(for id: String) -> SetStatus {
        if let held = holdingForSetID {
            if id == held { return .upNext }
            if id == currentSetID { return .done }
        }
        if id == pendingSetID { return .starting }
        if id == currentSetID { return .playing }
        if id == scheduledSetID || id == nextSetID { return .upNext }
        if let current = sets.firstIndex(where: { $0.id == currentSetID }), let index = sets.firstIndex(where: { $0.id == id }), index < current {
            return .done
        }
        return .later
    }

    /// The set's picture: its own art, else its first song's.
    func setArtURL(for id: String) -> URL? {
        guard let manifest, let party, let set = manifest.set(id: id) else { return nil }
        if let art = set.art { return party.url.appending(path: art) }
        return set.firstTrackID.flatMap { manifest.tracks[$0]?.art }.map { party.url.appending(path: $0) }
    }

    /// "Going to Dance Party in 0:12" / "Cake Cutting starts in 0:45", for Now Playing's status line.
    var setNotice: String? {
        guard hasSets else { return nil }
        if let id = pendingSetID, let name = setName(for: id) {
            if let seconds = pendingStartsIn, seconds >= 1 { return "Going to \(name) in \(ManifestSummary.clock(seconds))" }
            return "Going to \(name)…"
        }
        if let id = scheduledSetID, let name = setName(for: id), let seconds = scheduledIn, seconds > 0 {
            return "\(name) starts in \(ManifestSummary.clock(seconds))"
        }
        return nil
    }

    /// Moves the night to a set. In remote mode the Mac does it and reports back with `setState`.
    func goToSet(_ id: String, timing: SkipTiming = .nextBar) {
        if mode == .remote {
            remote.send(.goToSet(id: id, timing: timing))
            if id == holdingForSetID { remoteMic = MicState() } // "Start <set>" ends the hold, as the Mic button does
        } else {
            ensureLoaded()
            engine.goToSet(id, timing: timing)
        }
    }

    /// Cancels a queued set change, else a timed set's countdown.
    func cancelSetChange() {
        if mode == .remote {
            remote.send(.cancelSetChange)
        } else if engine.pendingSetID != nil {
            engine.cancelSetChange()
        } else {
            engine.cancelScheduledSetChange()
        }
    }

    /// Starts the held set, or goes to the next set on the next bar.
    func goToNextSet() {
        if mode == .remote {
            if let next = nextSetID { goToSet(next, timing: .nextBar) }
        } else {
            ensureLoaded()
            engine.goToNextSet()
        }
    }

    // MARK: Connecting to the Mac (C4)

    func startBrowsing() { remote.startBrowsing() }

    func connect(to mac: DiscoveredMac) {
        begin(Attempt(macName: mac.name, endpoint: mac.endpoint, host: nil, codes: codes(for: mac.name), typed: false))
    }

    /// The manual fallback: "Connect by IP".
    func connect(host: String) {
        begin(Attempt(macName: host, endpoint: nil, host: host, codes: codes(for: host), typed: false))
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
        UserDefaults.standard.set(true, forKey: "remote.wanted")
        if let mac = preferredMac(in: discoveredMacs) { connect(to: mac) }
        else if lastMacName == nil, !lastMacHost.isEmpty { connect(host: lastMacHost) }
    }

    /// Opening the app or coming back to it: rejoin the Mac used last, without a tap.
    func appBecameActive() {
        guard UserDefaults.standard.bool(forKey: "remote.wanted"), connection != .connected, pairingRequest == nil else { return }
        startBrowsing() // iOS stops browsing in the background
        if connectedMacName == nil { chooseRemote() } else { remote.retryNow() }
    }

    @ObservationIgnored private var extrasTask: Task<Void, Never>?

    /// Album art and lyrics from the Mac (small files only, never audio), so remote screens look like the Mac's.
    private func fetchRemoteExtras(_ manifest: Manifest, into folder: URL) {
        extrasTask?.cancel()
        let paths = Set(manifest.tracks.values.flatMap { [$0.art, $0.lyrics].compactMap { $0 } } + manifest.sets.compactMap(\.art))
        extrasTask = Task { [weak self] in
            var fetched = 0
            for path in paths.sorted() {
                guard !Task.isCancelled, let self, !path.contains("..") else { return }
                let destination = folder.appending(path: path)
                if FileManager.default.fileExists(atPath: destination.path) { continue }
                guard let data = try? await self.remote.fetchFile(path), !data.isEmpty else { continue }
                try? FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: destination, options: .atomic)
                fetched += 1
                // Refresh screens every few files so art appears as it arrives.
                if fetched % 4 == 0 { ArtRevision.shared.value += 1 }
            }
            ArtRevision.shared.value += 1
        }
    }

    func disconnect() {
        attempt = nil
        wantsRemote = false
        UserDefaults.standard.set(false, forKey: "remote.wanted")
        remote.disconnect()
        mode = .local
        volume = Double(engine.volume)
        remoteSkipPlan = nil
        connectedMacName = nil
        remoteParty = nil
        remoteSetPlan = []
        remoteSetState = SetState()
    }

    private func handle(_ message: ServerMessage) {
        switch message {
        case let .state(nowTrackID, nextTrackID, position, _, _, isPlaying, macVolume, _):
            // Follow the Mac's volume, but not an echo from before the finger moved the slider here.
            if Date.now.timeIntervalSince(volumeSetAt) > 1, abs(macVolume - volume) > 0.004 { volume = macVolume }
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
        case let .partyManifest(name, json):
            remotePartyName = name
            guard let manifest = try? EncoreCoding.decoder().decode(Manifest.self, from: json) else { break }
            let folder = URL.cachesDirectory.appending(path: "RemoteParty.encore")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? json.write(to: folder.appending(path: "manifest.json"), options: .atomic)
            remoteParty = PartyItem(url: folder, manifest: manifest, report: ValidationReport(issues: []), loadError: nil)
            fetchRemoteExtras(manifest, into: folder)
        case .setPlan(let plan):
            remoteSetPlan = plan
        case .setState(let state):
            remoteSetState = state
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
