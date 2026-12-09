import AVFoundation
import Foundation
import Observation

/// The live party engine (B3), shared by the Mac app and "Play on iPhone".
///
/// How it works: the planned timeline is a list of schedule items. Each item is rendered (on a background task,
/// about a minute ahead) with its transitions baked in, then scheduled sample-accurately on one of four player
/// "decks". All decks share one mix clock, so overlapping pieces line up on the beat. The master chain is
/// trim → peak limiter (−1 dB) → mic fader → output volume.
///
/// Live controls: the Mic button (B4: equal-power fade, then pause at that spot; resume fades back in),
/// hold points (fade, wait, "Start <moment>"), and Emergency Skip (B5: a live transition from the skip plan).
@MainActor @Observable
public final class PlaybackEngine {
    // MARK: Published state

    public private(set) var package: EncorePackage?
    /// The live timeline (the plan, re-flowed after skips and pauses never change it: the clock just stops).
    public private(set) var timeline: [MixSchedule.Item] = []
    public private(set) var mixTime: Double = 0
    public private(set) var isPlaying = false
    public private(set) var mic = MicState()
    public private(set) var pendingSkip: SkipPlan?
    /// Mix time when the pending skip starts.
    public private(set) var pendingSkipAt: Double?
    public private(set) var skippedItemIDs: Set<String> = []
    public private(set) var lastError: String?
    public private(set) var isUsingBackup = false
    /// A set change waiting to start (Sets popover / iPhone "Go to"), with `pendingSkip` holding its plan.
    public private(set) var pendingSetID: String?
    /// A timed (`at_time`) set change inside its 60 s countdown; the host can cancel or postpone it.
    public private(set) var scheduledSetChange: SetScheduler.Upcoming?
    /// The set level in dB right now (ramps between sets' `level_db`).
    public private(set) var setLevelDB: Double = 0
    /// The set whose `stop` ended playback (Play then starts the next set).
    public private(set) var endedSetID: String?

    public var fader = MicFader()
    public var skipPlanner = SkipPlanner()
    public var setScheduler = SetScheduler()
    /// Wall clock for timed sets (tests inject one).
    @ObservationIgnored public var now: @Sendable () -> Date = { Date() }
    @ObservationIgnored private var lastScheduleCheck: Double = -1
    @ObservationIgnored private var lastLevelTick: Double?
    @ObservationIgnored private var pendingSkipSetID: String?
    public var volume: Float = 1 {
        didSet { engine.mainMixerNode.outputVolume = volume }
    }

    // MARK: Engine graph

    private let engine = AVAudioEngine()
    private let clock = AVAudioPlayerNode()
    private let micMixer = AVAudioMixerNode()
    private let deckSum = AVAudioMixerNode()
    private let limiter: AVAudioUnitEffect
    private var decks: [Deck] = []
    private let format: AVAudioFormat
    private let renderer = MixRenderer()
    private let cache = AudioCache(capacity: 8)
    private var tick: Timer?
    private var rendering: Set<String> = []
    private var scheduled: Set<String> = []
    private var handledHolds: Set<String> = []
    private var micRamp: Ramp?
    private var activity: NSObjectProtocol?
    private var backupPlayer: AVAudioPlayer?

    private static let lookahead: Double = 45
    private var sampleRate: Double { format.sampleRate }

    final class Deck {
        let player = AVAudioPlayerNode()
        let delay = AVAudioUnitDelay()
        let mixer = AVAudioMixerNode()
        /// Mix time at the deck's player sample time 0.
        var offset: Double = 0
        var itemID: String?
        var pieceStart: Double = 0
        var pieceEnd: Double = 0
        var ramp: Ramp?
    }

    struct Ramp {
        var startTime: Double
        var duration: Double
        var from: Float
        var to: Float
        var equalPower: Bool
        func value(at time: Double) -> Float {
            let x = Float(min(max((time - startTime) / max(duration, 0.001), 0), 1))
            guard equalPower else { return from + (to - from) * x }
            return from > to ? from * cos(x * .pi / 2) : from + (to - from) * sin(x * .pi / 2)
        }
        func isDone(at time: Double) -> Bool { time >= startTime + duration }
    }

    public init(sampleRate: Double = 44_100) {
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let description = AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        limiter = AVAudioUnitEffect(audioComponentDescription: description)
        engine.attach(clock)
        engine.attach(deckSum)
        engine.attach(micMixer)
        engine.attach(limiter)
        for (bus, _) in (0..<4).enumerated() {
            let deck = Deck()
            engine.attach(deck.player)
            engine.attach(deck.delay)
            engine.attach(deck.mixer)
            deck.delay.wetDryMix = 0
            deck.delay.feedback = 45
            engine.connect(deck.player, to: deck.delay, format: format)
            engine.connect(deck.delay, to: deck.mixer, format: format)
            engine.connect(deck.mixer, to: deckSum, fromBus: 0, toBus: bus, format: format)
            decks.append(deck)
        }
        // The clock plays no audio; it just keeps the shared mix time.
        engine.connect(clock, to: deckSum, fromBus: 0, toBus: 4, format: format)
        engine.connect(deckSum, to: limiter, format: format)
        engine.connect(limiter, to: micMixer, format: format)
        engine.connect(micMixer, to: engine.mainMixerNode, format: format)
        // −1 dB ceiling on the master.
        AudioUnitSetParameter(limiter.audioUnit, kLimiterParam_PreGain, kAudioUnitScope_Global, 0, 0, 0)
        engine.prepare()
        // Output unplugged or switched (speakers, headphones, USB interface): AVAudioEngine stops itself.
        // Restart at the same point in the mix so the party never goes silent (B3 Safety).
        configurationObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                                      object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recoverFromConfigurationChange() }
        }
    }

    @ObservationIgnored private var configurationObserver: NSObjectProtocol?
    /// How many times playback recovered from an output change (for tests and diagnostics).
    public private(set) var outputRecoveries = 0

    /// Rebuilds playback at the current mix time after the audio route or device changed.
    public func recoverFromConfigurationChange() {
        let wasPlaying = isPlaying
        let resumeAt = mixTime
        for deck in decks { deck.player.stop(); deck.itemID = nil; deck.ramp = nil; deck.mixer.outputVolume = 1; deck.delay.wetDryMix = 0 }
        clock.stop()
        scheduled = []
        rendering = []
        hasStarted = false
        mixTime = resumeAt
        outputRecoveries += 1
        guard wasPlaying else { return }
        do {
            if !engine.isRunning { try engine.start() }
            startClock(at: resumeAt)
            hasStarted = true
            fillSchedule()
        } catch {
            fail("The audio output changed and the engine couldn’t restart: \(error.localizedDescription)")
        }
    }

    // MARK: Loading

    public func load(_ package: EncorePackage) {
        stop()
        self.package = package
        timeline = MixSchedule(manifest: package.manifest).items
        mixTime = 0
        skippedItemIDs = []
        handledHolds = []
        mic = MicState()
        lastError = nil
        endedSetID = nil
        setScheduler = SetScheduler()
        scheduledSetChange = nil
        extendLoops()
        applyLevelImmediately()
    }

    /// Stops and forgets the loaded party (e.g. its file was deleted).
    public func unload() {
        stop()
        package = nil
        timeline = []
        mixTime = 0
        skippedItemIDs = []
        handledHolds = []
        mic = MicState()
        lastError = nil
        isUsingBackup = false
    }

    public var manifest: Manifest? { package?.manifest }

    /// Hot-swaps an edited manifest (Studio) without stopping playback. Pieces not yet scheduled
    /// render from the new plan; anything already sounding finishes as rendered.
    public func update(manifest: Manifest) {
        guard let current = package else { return }
        package = EncorePackage(url: current.url, manifest: manifest)
        // Rebuild the chain that is playing (the set it started from, at the time it started).
        let first = timeline.first
        let fresh = MixSchedule(manifest: manifest, setID: first?.setID, startAt: first?.start ?? 0).items
        guard skippedItemIDs.isEmpty, fresh.count == timeline.count else { return }
        let started = Set(timeline.filter { $0.start <= mixTime + Self.lookahead }.map(\.id))
        timeline = fresh.map { item in started.contains(item.id) ? (timeline.first { $0.id == item.id } ?? item) : item }
    }
    public var totalDuration: Double { timeline.map(\.end).max() ?? 0 }

    // MARK: Transport

    public func play() {
        guard package != nil else { return }
        if mic.isOn { setMic(on: false); return }
        // The night already played to the end (or was stopped there): start it again from the top,
        // rather than starting the clock past the last song and sitting silent.
        if !hasStarted, mixTime >= totalDuration - 0.25 {
            if let ended = endedSetID, let next = manifest?.nextSet(after: ended) {
                replaceChain(with: next.id, at: mixTime)
            } else {
                rewindToStart()
            }
        }
        do {
            if !engine.isRunning { try engine.start() }
            if hasStarted { resumeNodes() } else { startClock(at: mixTime); hasStarted = true }
            isPlaying = true
            beginActivity()
            startTicking()
            fillSchedule()
        } catch {
            fail("The audio engine couldn’t start: \(error.localizedDescription)")
        }
    }

    public func pause() {
        pauseNodes()
        isPlaying = false
        mixTime = currentMixTime()
    }

    /// Pauses every player together; their timelines (and so the mix clock) stop at the same sample.
    private func pauseNodes() {
        clock.pause()
        for deck in decks { deck.player.pause() }
    }

    /// Resumes every player at one shared host time so they stay in sync.
    private func resumeNodes() {
        let start = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.03))
        clock.play(at: start)
        for deck in decks { deck.player.play(at: start) }
    }

    public func togglePlayPause() { isPlaying ? pause() : play() }

    /// Sets where playback starts (before the first Play), e.g. to resume a night after a restart.
    public func cue(at time: Double) {
        guard !hasStarted else { return }
        mixTime = min(max(0, time), totalDuration)
        handledHolds = Set(timeline.filter { ($0.holdAt ?? .infinity) < mixTime }.map(\.id))
    }

    public func stop() {
        tick?.invalidate()
        tick = nil
        for deck in decks { deck.player.stop(); deck.itemID = nil; deck.ramp = nil; deck.mixer.outputVolume = 1; deck.delay.wetDryMix = 0 }
        clock.stop()
        engine.stop()
        hasStarted = false
        backupPlayer?.stop()
        isPlaying = false
        scheduled = []
        rendering = []
        pendingSkip = nil
        pendingSkipAt = nil
        pendingSetID = nil
        pendingSkipSetID = nil
        micRamp = nil
        micMixer.outputVolume = 1
        lastLevelTick = nil
        endActivity()
    }

    private func startClock(at time: Double) {
        let host = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.08)
        let start = AVAudioTime(hostTime: host)
        clock.play(at: start)
        for deck in decks {
            deck.player.play(at: start)
            deck.offset = time
        }
        clockOffset = time
    }

    private var clockOffset: Double = 0
    private var hasStarted = false

    /// Mix time now, from the clock node's render position.
    private func currentMixTime() -> Double {
        guard let nodeTime = clock.lastRenderTime, nodeTime.isSampleTimeValid,
              let playerTime = clock.playerTime(forNodeTime: nodeTime) else { return mixTime }
        return clockOffset + Double(playerTime.sampleTime) / playerTime.sampleRate
    }

    /// Mix time at a future host time, for restarting a deck in sync.
    private func mixTime(atHostTime host: UInt64) -> Double {
        guard let nodeTime = clock.lastRenderTime, nodeTime.isHostTimeValid,
              let playerTime = clock.playerTime(forNodeTime: nodeTime) else { return mixTime }
        let now = clockOffset + Double(playerTime.sampleTime) / playerTime.sampleRate
        return now + (AVAudioTime.seconds(forHostTime: host) - AVAudioTime.seconds(forHostTime: nodeTime.hostTime))
    }

    // MARK: The tick (≈120 Hz): clock, ramps, hold points, skips, scheduling

    private func startTicking() {
        guard tick == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        RunLoop.main.add(timer, forMode: .common)
        tick = timer
    }

    private func step() {
        guard isPlaying || micRamp != nil else { return }
        let now = currentMixTime()
        // The UI observes mixTime: publish ~30 times a second, not on every 120 Hz tick.
        if abs(now - mixTime) >= 1.0 / 30 || now < mixTime { mixTime = now }

        // Mic ramp (master).
        if let ramp = micRamp {
            micMixer.outputVolume = ramp.value(at: now)
            if ramp.isDone(at: now) {
                micMixer.outputVolume = ramp.to
                micRamp = nil
                if ramp.to == 0 { pauseNodes(); isPlaying = false; mixTime = now }
            }
        }
        // Deck ramps (skips).
        for deck in decks {
            if let ramp = deck.ramp {
                deck.mixer.outputVolume = ramp.value(at: now)
                if ramp.isDone(at: now), ramp.to == 0 { release(deck) }
            }
            if deck.itemID != nil, now > deck.pieceEnd + 2 { release(deck) }
        }
        // Hold points: the audio fades by itself; wait at the end of the fade.
        if let item = timeline.first(where: { $0.holdAt != nil && !handledHolds.contains($0.id) && now >= $0.holdAt! - 0.005 }) {
            handledHolds.insert(item.id)
            pauseNodes()
            isPlaying = false
            mixTime = max(now, item.holdAt!) // exact, so "now" is the waiting moment
            let hold = manifest?.holdPoints.first { $0.id == item.holdPointID }
            let nextSetName = item.holdNextSetID.flatMap { manifest?.set(id: $0)?.name }
            let momentName = nextSetName ?? hold?.momentID.flatMap { manifest?.moment(id: $0)?.name } ?? hold?.label
            mic = MicState(isOn: true, since: .now, reason: .holdPoint, momentName: momentName)
            return
        }
        // Pending skip: commit just before it starts.
        if let plan = pendingSkip, let at = pendingSkipAt, now >= at - 0.25 {
            commitSkip(plan, at: at)
        }
        extendLoops()
        updateLevel(at: now)
        checkTimedSets(at: now)
        fillSchedule()
        if now >= totalDuration + 1, isPlaying {
            let last = timeline.last
            stop()
            if let last, manifest?.hasSets == true, last.stopsAfter {
                // A set ended with `stop`: wait there; Play (or Go to) starts the next set.
                endedSetID = last.setID
                mixTime = now
            } else {
                rewindToStart()
            }
        }
    }

    /// Back to the first song with the original plan: skips, hold points and the mic reset.
    private func rewindToStart() {
        if let package { timeline = MixSchedule(manifest: package.manifest).items }
        mixTime = 0
        skippedItemIDs = []
        handledHolds = []
        mic = MicState()
        endedSetID = nil
        extendLoops()
        applyLevelImmediately()
    }

    // MARK: Scheduling

    private func fillSchedule() {
        guard let package else { return }
        let now = mixTime
        for (index, item) in timeline.enumerated() where item.start < now + Self.lookahead && item.end > now {
            guard !scheduled.contains(item.id), !rendering.contains(item.id), !skippedItemIDs.contains(item.id) else { continue }
            rendering.insert(item.id)
            let previous = index > 0 && isPlannedNeighbour(timeline[index - 1], item) ? timeline[index - 1] : nil
            let next = index + 1 < timeline.count ? timeline[index + 1] : nil
            let renderer = renderer, cache = cache
            Task.detached(priority: .userInitiated) {
                let result = Result { try renderer.renderPiece(item: item, previous: previous, next: next, index: index, package: package, cache: cache) }
                await MainActor.run { self.didRender(item: item, result: result) }
            }
        }
    }

    /// After a skip the target has no planned incoming transition (the skip shapes its entry).
    private func isPlannedNeighbour(_ previous: MixSchedule.Item, _ item: MixSchedule.Item) -> Bool {
        skipEntries[item.id] == nil && previous.end > item.start - 0.001
    }

    private var skipEntries: [String: SkipEntry] = [:]

    struct SkipEntry {
        var fadeInSeconds: Double
    }

    private func didRender(item: MixSchedule.Item, result: Result<MixRenderer.Piece, Error>) {
        rendering.remove(item.id)
        guard timeline.contains(where: { $0.id == item.id }) else { return } // re-flowed meanwhile
        switch result {
        case .success(var piece):
            if let entry = skipEntries[item.id] { shapeEntry(&piece.channels, fadeIn: entry.fadeInSeconds) }
            schedule(piece)
        case .failure(let error):
            // Never silence: skip a broken piece and keep going.
            lastError = "Skipped “\(item.trackID)”: \((error as? LocalizedError)?.errorDescription ?? "\(error)")"
            scheduled.insert(item.id)
        }
    }

    private func schedule(_ piece: MixRenderer.Piece) {
        guard isPlaying || mic.isOn, let deck = freeDeck() else { return }
        let item = piece.item
        guard let buffer = makeBuffer(piece.channels) else { return }
        let lateness = mixTime - item.start
        var startSample = AVAudioFramePosition((item.start - deck.offset) * sampleRate)
        if lateness > 0.01 {
            // Arrived late (e.g. right after a skip): drop the part that already passed.
            let drop = AVAudioFrameCount(lateness * sampleRate + 0.05 * sampleRate)
            guard drop < buffer.frameLength, let trimmed = trim(buffer, dropping: drop) else { return }
            startSample = AVAudioFramePosition((mixTime + 0.05 - deck.offset) * sampleRate)
            deck.player.scheduleBuffer(trimmed, at: AVAudioTime(sampleTime: startSample, atRate: sampleRate))
        } else {
            deck.player.scheduleBuffer(buffer, at: AVAudioTime(sampleTime: startSample, atRate: sampleRate))
        }
        deck.itemID = item.id
        deck.pieceStart = item.start
        deck.pieceEnd = item.start + Double(buffer.frameLength) / sampleRate
        deck.mixer.outputVolume = 1
        deck.delay.wetDryMix = 0
        deck.ramp = nil
        scheduled.insert(item.id)
    }

    private func freeDeck() -> Deck? { decks.first { $0.itemID == nil } }

    private func release(_ deck: Deck) {
        deck.ramp = nil
        deck.itemID = nil
        deck.player.stop()
        deck.mixer.outputVolume = 1
        deck.delay.wetDryMix = 0
        // Restart in sync so the deck is ready for the next piece.
        let host = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.05)
        deck.offset = mixTime(atHostTime: host)
        if engine.isRunning { deck.player.play(at: AVAudioTime(hostTime: host)) }
    }

    private func makeBuffer(_ channels: [[Float]]) -> AVAudioPCMBuffer? {
        let frames = channels.first?.count ?? 0
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        for c in 0..<2 {
            let source = channels[min(c, channels.count - 1)]
            source.withUnsafeBufferPointer { buffer.floatChannelData![c].update(from: $0.baseAddress!, count: frames) }
        }
        return buffer
    }

    private func trim(_ buffer: AVAudioPCMBuffer, dropping frames: AVAudioFrameCount) -> AVAudioPCMBuffer? {
        let remaining = buffer.frameLength - frames
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: remaining) else { return nil }
        out.frameLength = remaining
        let fade = min(Int(remaining), Int(0.01 * sampleRate))
        for c in 0..<2 {
            out.floatChannelData![c].update(from: buffer.floatChannelData![c] + Int(frames), count: Int(remaining))
            for i in 0..<fade { out.floatChannelData![c][i] *= Float(i) / Float(fade) } // no click
        }
        return out
    }

    private func shapeEntry(_ channels: inout [[Float]], fadeIn seconds: Double) {
        let frames = Int(max(seconds, 0.005) * sampleRate)
        for c in channels.indices {
            for i in 0..<min(frames, channels[c].count) {
                channels[c][i] *= Float(sin(Double(i) / Double(frames) * .pi / 2))
            }
        }
    }

    // MARK: Mic (B4)

    /// Sets the desired mic state. Devices send the desired state, so two taps on two devices can't fight.
    public func setMic(on: Bool) {
        guard on != mic.isOn else { return }
        let now = mixTime
        if on {
            mic = MicState(isOn: true, since: .now, reason: .button)
            micRamp = Ramp(startTime: now, duration: fader.fadeOutSeconds, from: micMixer.outputVolume, to: 0, equalPower: true)
        } else {
            mic = MicState()
            micMixer.outputVolume = 0
            do {
                if !engine.isRunning { try engine.start() }
            } catch {
                fail("The audio engine couldn’t restart: \(error.localizedDescription)")
                return
            }
            if hasStarted { resumeNodes() } else { startClock(at: mixTime); hasStarted = true }
            isPlaying = true
            micRamp = Ramp(startTime: now, duration: fader.fadeInSeconds, from: 0, to: 1, equalPower: true)
            startTicking()
            fillSchedule()
        }
    }

    // MARK: Emergency Skip (B5)

    /// Plans a skip to `trackID` (it doesn't start until `confirmSkip()`).
    public func planSkip(to trackID: String, timing: SkipTiming) -> SkipPlan? {
        guard let manifest, let current = currentItem else { return nil }
        // Inside a moment (e.g. a pre-cut performance with no beat grid): emergency stop, B5:
        // fade the moment out over 2 s, then start the target at its best vocal-free entry.
        if let momentID = current.momentID {
            guard let target = manifest.tracks[trackID] else { return nil }
            let landing = skipPlanner.bestCue(in: target, preferVocalFree: true)
                ?? EntryCue(rank: 0, bar: 1, time: target.beatgrid.downbeats.first ?? 0, label: "Start", vocalFree: true)
            return SkipPlan(fromTrackID: momentID, toTrackID: trackID, timing: timing, technique: .fade,
                            startTime: current.trackPosition(atMixTime: mixTime + 0.3), lengthBars: 1, landing: landing,
                            incomingRate: 1, rampBackBars: 0, outgoingToInstrumental: false, echoBeats: nil, echoFeedback: nil,
                            reason: "Fades the moment out over 2 s, then starts the song.")
        }
        return try? skipPlanner.plan(manifest: manifest, from: current.trackID, at: current.trackPosition(atMixTime: mixTime),
                                     to: trackID, timing: timing)
    }

    public func confirmSkip(_ plan: SkipPlan) {
        guard let current = currentItem else { return }
        pendingSkip = plan
        pendingSkipAt = current.start + (plan.startTime - current.trackFrom)
        pendingSetID = nil
        // Skipping into a song from another set moves the night into that set.
        pendingSkipSetID = manifest?.setID(forTrack: plan.toTrackID, preferring: current.setID)
        prefetchInstrumental(for: plan)
    }

    /// Warms the audio cache with the outgoing instrumental stem so the switch is ready in time.
    private func prefetchInstrumental(for plan: SkipPlan) {
        guard plan.outgoingToInstrumental, let package, let path = package.manifest.tracks[plan.fromTrackID]?.stems?.instrumental else { return }
        let url = package.resolve(path), cache = cache, rate = sampleRate
        Task.detached(priority: .utility) { _ = try? cache.audio(url, sampleRate: rate) }
    }

    public func cancelSkip() {
        pendingSkip = nil
        pendingSkipAt = nil
        pendingSetID = nil
        pendingSkipSetID = nil
    }

    // MARK: Sets

    /// The set playing now.
    public var currentSetID: String? { currentItem?.setID ?? manifest?.startSet?.id }
    public var currentSet: MixSet? { currentSetID.flatMap { manifest?.set(id: $0) } }

    /// While a set-end hold waits: the set that "Start <set>" begins.
    public var holdingForSetID: String? {
        guard mic.isOn, mic.reason == .holdPoint else { return nil }
        return timeline.last { $0.holdNextSetID != nil && ($0.holdAt ?? .infinity) <= mixTime + 0.01 }?.holdNextSetID
    }

    /// The set "Next Set" goes to: the held set, else the next one in order.
    public var nextSetID: String? {
        if let held = holdingForSetID { return held }
        guard let current = currentSetID else { return nil }
        return manifest?.nextSet(after: current)?.id
    }

    /// Plans a move to another set (doesn't start until `confirmSetChange`).
    public func planSetChange(to setID: String, timing: SkipTiming? = nil) -> SkipPlan? {
        guard let manifest, let current = currentItem else { return nil }
        if current.momentID != nil, let first = SetChangePlanner.firstItem(of: setID, in: manifest) {
            // Inside a moment: same emergency fade the skip uses, into the set's first song.
            guard var plan = planSkip(to: first.trackID, timing: timing ?? .nextBar) else { return nil }
            if let cue = manifest.tracks[first.trackID].flatMap({ SetChangePlanner.cue(rank: manifest.set(id: setID)?.entry.entryCueRank ?? 1, in: $0) }) {
                plan.landing = cue
            }
            return plan
        }
        return try? SetChangePlanner(skipPlanner: skipPlanner).plan(manifest: manifest, from: current.trackID,
                                                                    at: current.trackPosition(atMixTime: mixTime), toSet: setID, timing: timing)
    }

    /// Moves the night to `setID`. While playing it's a live, beat-matched change shaped by the set's `entry`
    /// (cancel with `cancelSetChange`). While holding, stopped or paused, the set starts from its first song.
    public func goToSet(_ setID: String, timing: SkipTiming? = nil) {
        guard let manifest, manifest.set(id: setID) != nil else { return }
        if holdingForSetID == setID { setMic(on: false); return }
        guard isPlaying, !mic.isOn, hasStarted, let plan = planSetChange(to: setID, timing: timing) else {
            replaceChain(with: setID, at: mixTime)
            play()
            return
        }
        confirmSkip(plan)
        pendingSetID = setID
        pendingSkipSetID = setID
    }

    public func cancelSetChange() { cancelSkip() }

    /// Starts the held set, or moves to the next set on the next bar.
    public func goToNextSet() {
        guard let next = nextSetID else { return }
        goToSet(next, timing: .nextBar)
    }

    public func cancelScheduledSetChange() {
        guard let upcoming = scheduledSetChange else { return }
        setScheduler.cancelled.insert(upcoming.setID)
        scheduledSetChange = nil
    }

    public func postponeScheduledSetChange(by seconds: Double = 300) {
        guard let upcoming = scheduledSetChange, let manifest else { return }
        setScheduler.postpone(upcoming.setID, event: manifest.event, set: manifest.set(id: upcoming.setID), by: seconds, now: now())
        scheduledSetChange = nil
    }

    /// Replaces the plan with `setID`'s chain starting at mix time `time` (not while playing).
    private func replaceChain(with setID: String, at time: Double) {
        guard let manifest else { return }
        if hasStarted { stop() }
        timeline = MixSchedule(manifest: manifest, setID: setID, startAt: time).items
        mixTime = time
        mic = MicState()
        endedSetID = nil
        extendLoops()
        applyLevelImmediately()
    }

    /// Keeps looping sets going: appends another pass before the last one is rendered.
    private func extendLoops() {
        guard let manifest else { return }
        var guardCount = 0
        while let index = timeline.indices.last, let setID = timeline[index].loopSetID,
              timeline[index].start < mixTime + Self.lookahead + 15, guardCount < 64 {
            guardCount += 1
            let last = timeline[index]
            // Already rendered without its outgoing side: start the pass after it instead of overlapping.
            let rendered = scheduled.contains(last.id) || rendering.contains(last.id)
            let result = MixSchedule.loopPass(manifest: manifest, setID: setID, after: last, overlap: !rendered)
            guard !result.pass.isEmpty else { timeline[index].loopSetID = nil; break }
            timeline[index] = result.last
            timeline += result.pass
        }
    }

    /// The set level now, ramped (never jumps), applied after the decks and before the limiter.
    private func updateLevel(at time: Double) {
        guard let manifest else { return }
        let levels = Dictionary(manifest.sets.map { ($0.id, $0.levelDB) }, uniquingKeysWith: { a, _ in a })
        let visible = timeline.filter { !skippedItemIDs.contains($0.id) || $0.start < time }
        let target = SetGain.targetDB(at: time, items: visible, levels: levels)
        let dt = lastLevelTick.map { max(0, time - $0) } ?? 0
        lastLevelTick = time
        let next = SetGain.step(from: setLevelDB, to: target, dt: dt)
        if abs(next - setLevelDB) > 0.0001 { setLevelDB = next }
        deckSum.outputVolume = SetGain.linear(setLevelDB)
    }

    private func applyLevelImmediately() {
        guard let manifest else { setLevelDB = 0; deckSum.outputVolume = 1; return }
        let levels = Dictionary(manifest.sets.map { ($0.id, $0.levelDB) }, uniquingKeysWith: { a, _ in a })
        setLevelDB = SetGain.targetDB(at: mixTime, items: timeline, levels: levels)
        deckSum.outputVolume = SetGain.linear(setLevelDB)
        lastLevelTick = nil
    }

    /// Timed sets: a 60 s countdown, then the change at the next phrase end.
    private func checkTimedSets(at time: Double) {
        guard let manifest, manifest.hasSets, time - lastScheduleCheck >= 1 || time < lastScheduleCheck else { return }
        lastScheduleCheck = time
        let result = setScheduler.check(manifest: manifest, now: now(), currentSetID: currentSetID)
        if scheduledSetChange != result.upcoming { scheduledSetChange = result.upcoming }
        if let due = result.due {
            setScheduler.fired.insert(due)
            scheduledSetChange = nil
            if pendingSetID == nil { goToSet(due, timing: .phraseEnd) }
        }
    }

    /// Seconds until the pending skip starts.
    public var secondsUntilSkip: Double? { pendingSkipAt.map { max(0, $0 - mixTime) } }

    /// Fades (and, for an echo out, echoes) whatever a deck is playing, from the skip start.
    private func fadeOut(_ deck: Deck, start: Double, fadeLength: Double, plan: SkipPlan, bpm: Double) {
        deck.ramp = Ramp(startTime: start, duration: fadeLength, from: deck.mixer.outputVolume, to: 0, equalPower: true)
        if plan.technique == .echoOut { applyEcho(to: deck, plan: plan, bpm: bpm) }
    }

    private func applyEcho(to deck: Deck, plan: SkipPlan, bpm: Double) {
        deck.delay.delayTime = 60 / bpm * (plan.echoBeats ?? 0.5)
        deck.delay.feedback = Float((plan.echoFeedback ?? 0.45) * 100)
        deck.delay.lowPassCutoff = 3_000
        deck.delay.wetDryMix = 50
    }

    /// Runs on the main actor once the outgoing instrumental tail is rendered. Plays it on a free deck from
    /// `start` and drops the full mix with a 30 ms ramp; if it's too late (or no deck is free), fades the full mix.
    private func finishInstrumentalSwitch(_ channels: [[Float]]?, itemID: String, start: Double, fadeLength: Double,
                                          plan: SkipPlan, bpm: Double) {
        guard let original = decks.first(where: { $0.itemID == itemID }) else { return } // already released
        guard let channels, currentMixTime() <= start - 0.05, let free = freeDeck(), let buffer = makeBuffer(channels) else {
            fadeOut(original, start: start, fadeLength: fadeLength, plan: plan, bpm: bpm)
            return
        }
        free.player.scheduleBuffer(buffer, at: AVAudioTime(sampleTime: AVAudioFramePosition((start - free.offset) * sampleRate),
                                                           atRate: sampleRate))
        free.itemID = itemID + "#instrumental"
        free.pieceStart = start
        free.pieceEnd = start + Double(buffer.frameLength) / sampleRate
        free.mixer.outputVolume = 1
        free.delay.wetDryMix = 0
        free.ramp = nil
        if plan.technique == .echoOut { applyEcho(to: free, plan: plan, bpm: bpm) }
        // Click-free hand-over: the full mix (with its vocal) is gone 30 ms after the stem starts.
        original.ramp = Ramp(startTime: start, duration: 0.03, from: original.mixer.outputVolume, to: 0, equalPower: true)
    }

    private func commitSkip(_ plan: SkipPlan, at start: Double) {
        pendingSkip = nil
        pendingSkipAt = nil
        guard let manifest else { return }
        // The outgoing may be a moment (no track): use a 120 BPM bar for timing then.
        let fromTrack = manifest.tracks[plan.fromTrackID]
        let fromBPM = fromTrack?.bpm ?? 120
        let targetSetID = pendingSkipSetID ?? manifest.setID(forTrack: plan.toTrackID, preferring: currentSetID)
        pendingSetID = nil
        pendingSkipSetID = nil
        let base = MixSchedule(manifest: manifest, setID: targetSetID).items
        guard let targetIndex = base.firstIndex(where: { $0.trackID == plan.toTrackID && $0.momentID == nil })
                ?? base.firstIndex(where: { $0.trackID == plan.toTrackID }) else { return }
        let bar = 60 / fromBPM * Double(fromTrack?.beatgrid.beatsPerBar ?? 4)
        let length = plan.lengthBars * bar

        // Outgoing: fade (and echo) whatever is sounding, from the skip start.
        let fadeLength: Double
        var incomingAt = start
        var fadeIn = 0.005
        switch plan.technique {
        case .quickBlend: fadeLength = length; fadeIn = length / 2
        case .filterSweep: fadeLength = length; incomingAt = start + length
        case .echoOut, .backspin, .brake: fadeLength = length + bar; incomingAt = start + length
        case .fade: fadeLength = length > 0 ? length : 2; incomingAt = start + fadeLength
        default: fadeLength = 60 / fromBPM // cut: one beat
        }
        // If the outgoing song stops sounding before the incoming would enter (it was already fading for a hold
        // point or a set end), bring the incoming in as it goes, so the change never leaves silence.
        if let soundingEnd = timeline.filter({ $0.start <= start + 0.01 && $0.end > start && !skippedItemIDs.contains($0.id) })
            .map(\.end).max(), incomingAt > soundingEnd {
            incomingAt = max(start, soundingEnd - 0.05)
        }
        // B5: when the plan says the outgoing vocals would clash, the outgoing song switches to its instrumental stem.
        var instrumentalSwitch: (itemID: String, item: MixSchedule.Item, stemPath: String)?
        for deck in decks where deck.itemID != nil {
            if deck.pieceStart <= start + 0.01 {
                if plan.outgoingToInstrumental, instrumentalSwitch == nil, let stemPath = fromTrack?.stems?.instrumental,
                   let itemID = deck.itemID, let item = timeline.first(where: { $0.id == itemID }),
                   item.momentID == nil, item.trackID == plan.fromTrackID {
                    // Faded below, once the stem is rendered (or the full mix fades if it's late).
                    instrumentalSwitch = (itemID, item, stemPath)
                    continue
                }
                fadeOut(deck, start: start, fadeLength: fadeLength, plan: plan, bpm: fromBPM)
            } else {
                release(deck) // not started yet: unschedule
            }
        }
        if let instrumentalSwitch, let package {
            let url = package.resolve(instrumentalSwitch.stemPath)
            let from = instrumentalSwitch.item.trackPosition(atMixTime: start)
            let itemID = instrumentalSwitch.itemID
            let bpm = fromBPM
            let rate = sampleRate
            let cache = cache
            Task { [weak self] in
                // Decode and shape off the main actor; only plain values cross back.
                let channels = await Task.detached(priority: .userInitiated) { () -> [[Float]]? in
                    guard let source = try? cache.audio(url, sampleRate: rate) else { return nil }
                    var out = AudioIO.slice(source, from: from, to: from + fadeLength + 0.5, sampleRate: rate)
                    guard let first = out.first, !first.isEmpty else { return nil }
                    // Same equal-power fade-out as the deck ramp, baked in sample-accurately; silent after it.
                    let fadeFrames = max(1, Int(fadeLength * rate))
                    // 30 ms equal-power fade-in, mirroring the original deck's 30 ms fade-out (no bump at the switch).
                    let inFrames = max(1, Int(0.03 * rate))
                    for c in out.indices {
                        for i in out[c].indices {
                            let fadeIn = i < inFrames ? Float(sin(Double(i) / Double(inFrames) * .pi / 2)) : 1
                            out[c][i] *= fadeIn * (i < fadeFrames ? Float(cos(Double(i) / Double(fadeFrames) * .pi / 2)) : 0)
                        }
                    }
                    return out
                }.value
                self?.finishInstrumentalSwitch(channels, itemID: itemID, start: start, fadeLength: fadeLength, plan: plan, bpm: bpm)
            }
        } else if let instrumentalSwitch, let deck = decks.first(where: { $0.itemID == instrumentalSwitch.itemID }) {
            fadeOut(deck, start: start, fadeLength: fadeLength, plan: plan, bpm: fromBPM)
        }

        // Re-flow: the target plays from its landing cue, then the planned order carries on.
        let target = base[targetIndex]
        let delta = incomingAt - (target.start + (plan.landing.time - target.trackFrom))
        var newItems: [MixSchedule.Item] = []
        for (index, item) in base.enumerated() where index >= targetIndex {
            var moved = item
            moved.start += delta
            moved.end += delta
            moved.holdAt = moved.holdAt.map { $0 + delta }
            if index == targetIndex {
                moved.start = incomingAt
                moved.trackFrom = plan.landing.time
            }
            newItems.append(moved)
        }
        let keep = timeline.filter { $0.start < start && $0.end > start - 1 }
        let passed = timeline.filter { $0.end <= start }
        let skippedNow = timeline.filter { $0.start >= start - 0.01 }.map(\.id)
        skippedItemIDs.formUnion(skippedNow)
        // Items that were sounding end at the fade.
        // Items that were sounding end at the fade, and lose their own hold, loop or stop: the change replaces them.
        let faded = keep.map { item -> MixSchedule.Item in
            var item = item
            item.end = min(item.end, start + fadeLength)
            item.holdAt = nil
            item.holdNextSetID = nil
            item.loopSetID = nil
            item.stopsAfter = false
            return item
        }
        timeline = passed + faded + newItems
        skipEntries[newItems[0].id] = SkipEntry(fadeInSeconds: fadeIn)
        scheduled = scheduled.filter { id in timeline.contains { $0.id == id } }
        endedSetID = nil
        extendLoops()
        fillSchedule()
    }

    // MARK: Derived state for the UI

    /// The main item now: the earliest sounding item (the outgoing one during a transition).
    public var currentItem: MixSchedule.Item? {
        timeline.filter { $0.start <= mixTime + 0.001 && $0.end > mixTime && !skippedItemIDs.contains($0.id) }.min { $0.start < $1.start }
            ?? timeline.last { $0.start <= mixTime }
    }

    public var nextItem: MixSchedule.Item? {
        guard let current = currentItem else { return timeline.first }
        return timeline.first { $0.start > current.start && !skippedItemIDs.contains($0.id) }
    }

    public var currentTrack: Track? { currentItem.flatMap { item in manifest?.displayTrack(for: item.momentID ?? item.trackID) } }
    public var nextTrack: Track? { nextItem.flatMap { item in manifest?.displayTrack(for: item.momentID ?? item.trackID) } }
    public var trackPosition: Double { currentItem?.trackPosition(atMixTime: mixTime) ?? 0 }

    /// The planned transition from the current item to the next, with timing.
    public struct TransitionStatus: Sendable, Equatable {
        public var transition: Transition
        public var startsAt: Double
        public var length: Double
        public var secondsUntil: Double
        /// 0 before it starts, 0…1 during, 1 after.
        public var progress: Double
        public var totalBars: Int
        /// Bars completed (fractional) during the transition.
        public var barPosition: Double
    }

    public var transitionStatus: TransitionStatus? {
        guard let manifest, let current = currentItem, let next = nextItem,
              let transition = manifest.transitions.first(where: { $0.from == current.trackID && $0.to == next.trackID }),
              let track = manifest.tracks[current.trackID] else { return nil }
        let bar = 60 / track.bpm * Double(track.beatgrid.beatsPerBar)
        let length = Double(transition.lengthBars) * bar
        let startsAt = next.start
        let progress = min(max((mixTime - startsAt) / max(length, 0.001), 0), 1)
        return TransitionStatus(transition: transition, startsAt: startsAt, length: length, secondsUntil: max(0, startsAt - mixTime),
                                progress: progress, totalBars: transition.lengthBars,
                                barPosition: progress * Double(transition.lengthBars))
    }

    /// Upcoming moments with seconds from now (planned times shift later after a pause).
    public var upcomingMoments: [(moment: Moment, secondsUntil: Double)] {
        guard let manifest else { return [] }
        return timeline.compactMap { item in
            guard let id = item.momentID, let moment = manifest.moment(id: id), item.start > mixTime else { return nil }
            return (moment, item.start - mixTime)
        }
    }

    public var micSeconds: Double { mic.since.map { Date.now.timeIntervalSince($0) } ?? 0 }

    // MARK: Safety

    /// Plays `backup/full_mix.m4a` from the current position if the engine fails. Never silence.
    public func playBackupMix() {
        guard let package else { return }
        stop()
        let url = package.resolve("backup/full_mix.m4a")
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.currentTime = mixTime
            player.play()
            backupPlayer = player
            isUsingBackup = true
            isPlaying = true
        } catch {
            lastError = "No backup mix in this file. Run `encore render` to make one."
        }
    }

    private func fail(_ message: String) {
        lastError = message
        playBackupMix()
    }

    private func beginActivity() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled, .idleDisplaySleepDisabled],
                                                         reason: "Encore is playing the party")
    }

    private func endActivity() {
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }
}
