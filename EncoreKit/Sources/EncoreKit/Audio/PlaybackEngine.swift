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

    public private(set) var package: EncorePackage? { didSet { queuePlan = nil } }
    /// The night's order, worked out once per plan (screens ask for it many times a second).
    @ObservationIgnored private var queuePlan: [MixSchedule.Item]?
    /// The live timeline (the plan, re-flowed after skips and pauses never change it: the clock just stops).
    public private(set) var timeline: [MixSchedule.Item] = []
    public private(set) var mixTime: Double = 0
    public private(set) var isPlaying = false
    public private(set) var mic = MicState() {
        // The mic always brings review speed back to 1x.
        didSet { if mic.isOn, reviewSpeed != 1 { setReviewSpeed(1) } }
    }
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
    /// Items re-rendered while sounding (a song added after them changed their ending): swap decks seamlessly.
    @ObservationIgnored private var handoverItemIDs: Set<String> = []
    /// Crossfade length for a handover (seconds); 30 ms when not set (seeks, live edits).
    @ObservationIgnored private var handoverFades: [String: Double] = [:]
    /// Master volume, 0…1 (no boost). Live only: not part of the mix, never exported, 1 at launch.
    public var volume: Float = 1 {
        didSet { if volume != oldValue { glideOutputVolume() } }
    }
    @ObservationIgnored private var volumeGlide: Task<Void, Never>?
    // Song-by-song backup (see `startSongBackup`).
    @ObservationIgnored private var backupTick: Timer?
    @ObservationIgnored private var backupAnchor: (date: Date, mix: Double)?
    @ObservationIgnored private var backupItemID: String?
    @ObservationIgnored private var backupMicPause: Task<Void, Never>?
    /// What the output is really at right now (for tests and diagnostics).
    var outputVolume: Float { engine.mainMixerNode.outputVolume }

    /// Moves the output to `volume` over about 80 ms, so a big change (a click on the slider, the iPhone) never jumps.
    /// A newer change takes over from wherever the output is.
    private func glideOutputVolume() {
        volumeGlide?.cancel()
        let target = min(max(volume, 0), 1)
        backupPlayer?.setVolume(target, fadeDuration: 0.08)
        guard engine.isRunning else { engine.mainMixerNode.outputVolume = target; return }
        let start = engine.mainMixerNode.outputVolume
        volumeGlide = Task { [weak self] in
            for step in 1...10 {
                try? await Task.sleep(for: .milliseconds(8))
                guard !Task.isCancelled, let self else { return }
                self.engine.mainMixerNode.outputVolume = step == 10 ? target : start + (target - start) * Float(step) / 10
            }
        }
    }

    // MARK: Engine graph

    private let engine = AVAudioEngine()
    private let clock = AVAudioPlayerNode()
    private let micMixer = AVAudioMixerNode()
    /// Review speed (1x, 2x, 4x) on the master, pitch kept. Everything upstream (decks and the clock) runs faster
    /// together, so transitions and scheduling stay in step.
    private let speedUnit = AVAudioUnitTimePitch()

    /// Listening speed for checking a mix quickly: 1, 2 or 4. Monitoring only (never saved, never exported) and
    /// always 1 at launch; turning the mic on resets it.
    public private(set) var reviewSpeed: Double = 1

    public static let reviewSpeeds: [Double] = [1, 2, 4]

    public func setReviewSpeed(_ speed: Double) {
        let s = Self.reviewSpeeds.min { abs($0 - speed) < abs($1 - speed) } ?? 1
        guard s != reviewSpeed else { return }
        reviewSpeed = s
        speedUnit.rate = Float(s)
        // Overlap shorter grains at high speed so it stays clean.
        speedUnit.overlap = s > 2 ? 16 : 8
        speedUnit.bypass = s == 1
    }

    /// Jumps to about `lead` seconds before the next mix starts (or the next song, in a playlist set).
    @discardableResult
    public func jumpToNextTransition(lead: Double = 10) -> Bool {
        guard let item = currentItem else { return false }
        let target: Double
        if !item.standalone, let status = transitionStatus {
            guard status.progress == 0 else { return false } // already mixing
            target = status.startsAt - lead
        } else {
            // Playlist songs and moments: about `lead` before the next item takes over.
            target = item.end - lead
        }
        guard target > mixTime + 1 else { return false }
        seek(toTrackPosition: item.trackPosition(atMixTime: target))
        return true
    }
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
        engine.attach(speedUnit)
        speedUnit.bypass = true
        engine.connect(micMixer, to: speedUnit, format: format)
        engine.connect(speedUnit, to: engine.mainMixerNode, format: format)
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
        invalidateRenders(rendering)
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
        guard let current = package, manifest != current.manifest else { return }
        package = EncorePackage(url: current.url, manifest: manifest)
        // Same as a reload from disk: keep what plays now, rebuild the rest (including looping passes).
        replan(manifest)
    }
    public var totalDuration: Double { timeline.map(\.end).max() ?? 0 }

    // MARK: Transport

    public func play() {
        guard package != nil else { return }
        if mic.isOn { setMic(on: false); return }
        if isUsingBackup {
            // The one-set recording just carries on; otherwise the song-by-song backup.
            if backupTick == nil, let recording = backupPlayer { recording.play(); isPlaying = true } else { resumeSongBackup() }
            return
        }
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
        if isUsingBackup { pauseSongBackup(); return }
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
        let start = sharedStartTime(after: 0.03)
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

    /// Jumps within the song playing now to a position in its audio file (seconds). A position inside a cut lands
    /// where the cut ends. Keeps playing if it was; the songs after it keep their plan. Not while the mic is on.
    public func seek(toTrackPosition position: Double) {
        guard var item = currentItem, item.momentID == nil, !mic.isOn else { return }
        // Before where the song is planned to come in: play it from there for this playback only (the item starts
        // earlier; nothing in the mix changes). The later items shift with it.
        if position < item.trackFrom - 0.05, let index = timeline.firstIndex(where: { $0.id == item.id }) {
            let from = max(0, position)
            item.start -= item.trackFrom - from
            item.trackFrom = from
            item.stretch = nil
            if isPlaying, hasStarted {
                // The item's id comes from its start: hand the changed item over, so the sounding deck is still found by the old id.
                seamlessRestart(from: index, at: item.start, head: item)
            } else {
                // Paused: the same shift, then wait there.
                let resumeAt = mixTime
                stop()
                let delta = resumeAt - item.start
                timeline = history(Array(timeline[..<index]), before: item.start + delta) + [item.shifted(by: delta)] + timeline[(index + 1)...].map { shiftedKeepingSkip($0, by: delta) }
                mixTime = resumeAt
                handledHolds = Set(timeline.filter { ($0.holdAt ?? .infinity) < resumeAt }.map(\.id))
            }
            return
        }
        var p = max(item.trackFrom, position)
        if let cut = item.cuts.first(where: { p > $0.from && p < $0.to }) { p = cut.to }
        guard let time = item.mixTime(ofTrackPosition: p) else { return }
        let target = min(max(item.start, time), item.end - 0.5)
        if isPlaying, hasStarted, let index = timeline.firstIndex(where: { $0.id == item.id }) {
            seamlessRestart(from: index, at: target)
            return
        }
        let wasPlaying = isPlaying
        stop()
        mixTime = target
        handledHolds = Set(timeline.filter { ($0.holdAt ?? .infinity) < mixTime }.map(\.id))
        if wasPlaying { play() }
    }

    /// Plays `trackID` from a position in its audio file (seconds), from the set it is in: Studio's play button and
    /// waveform click. Uses the planned item if the chain has it, else lays the set out fresh. Ignored while the mic is on.
    public func jump(to trackID: String, setID: String?, at position: Double, play shouldPlay: Bool = true) {
        guard let manifest, !mic.isOn else { return }
        if isPlaying, let current = currentItem, current.trackID == trackID, setID == nil || current.setID == setID {
            seek(toTrackPosition: position)
            return
        }
        var item = timeline.first { $0.trackID == trackID && (setID == nil || $0.setID == setID) && !skippedItemIDs.contains($0.id) }
        let wasPlaying = isPlaying
        stop()
        if item == nil {
            timeline = MixSchedule(manifest: manifest, setID: setID, startAt: 0).items
            skippedItemIDs = []
            extendLoops()
            item = timeline.first { $0.trackID == trackID }
        }
        guard let item else { return }
        var p = max(item.trackFrom, position)
        if let cut = item.cuts.first(where: { p > $0.from && p < $0.to }) { p = cut.to }
        mixTime = min(max(item.start, item.mixTime(ofTrackPosition: p) ?? item.start), item.end - 0.5)
        handledHolds = Set(timeline.filter { ($0.holdAt ?? .infinity) < mixTime }.map(\.id))
        applyLevelImmediately()
        if shouldPlay || wasPlaying { play() }
    }

    /// Moves `timeline[index]` and everything after it on the mix clock so mix time `target` (inside that item) plays
    /// now. The deck playing now keeps sounding until the new piece is rendered, then a 30 ms crossfade swaps it in:
    /// no stop, no gap. Used by seeking and Previous.
    private func seamlessRestart(from index: Int, at target: Double, crossfade: Double = 0.03, head changed: MixSchedule.Item? = nil) {
        let now = currentMixTime()
        let delta = now - target
        guard changed != nil || abs(delta) > 0.05 else { return }
        let current = currentItem
        var oldIDs = Set(timeline[index...].map(\.id))
        if let current { oldIDs.insert(current.id) }
        let playing = current.flatMap { item in decks.first { $0.itemID == item.id && $0.ramp == nil } }
        var moved = timeline[index...].map { shiftedKeepingSkip($0, by: delta) }
        if let changed { moved[0] = changed.shifted(by: delta) }
        let head = moved[0]
        for deck in decks where deck !== playing {
            guard let id = deck.itemID else { continue }
            // Besides what's being replaced, nothing else may keep sounding the same song (a 30 ms swap just ends early).
            if oldIDs.contains(id) || id.contains("/\(head.trackID)/") { release(deck) }
        }
        playing?.itemID = head.id
        scheduled.subtract(oldIDs)
        invalidateRenders(oldIDs.union([head.id]))
        handoverItemIDs.subtract(oldIDs)
        timeline = history(Array(timeline[..<index]), before: head.start) + moved
        handledHolds = Set(timeline.filter { ($0.holdAt ?? .infinity) < now }.map(\.id))
        if playing != nil {
            handoverItemIDs.insert(head.id)
            handoverFades[head.id] = crossfade
        }
        fillSchedule()
    }

    /// Songs heard before, moved back so they still end before the song that's on now starts (a seek moves its start
    /// back in time; without this an old song would look like the next one). Anything of theirs still fading stops.
    private func history(_ items: [MixSchedule.Item], before start: Double) -> [MixSchedule.Item] {
        guard let last = items.map(\.end).max(), last > start else { return items }
        let ids = Set(items.map(\.id)), now = currentMixTime()
        for deck in decks where deck.ramp == nil && deck.pieceStart <= now {
            if let id = deck.itemID, ids.contains(id) {
                deck.itemID = id + "#replaced"
                deck.ramp = Ramp(startTime: now, duration: 0.05, from: deck.mixer.outputVolume, to: 0, equalPower: false)
            }
        }
        return items.map { shiftedKeepingSkip($0, by: start - last) }
    }

    /// Shifted on the mix clock; a skipped item stays skipped (its id changes with its start).
    private func shiftedKeepingSkip(_ item: MixSchedule.Item, by delta: Double) -> MixSchedule.Item {
        let moved = item.shifted(by: delta)
        if skippedItemIDs.contains(item.id) { skippedItemIDs.insert(moved.id) }
        return moved
    }

    /// Renders still running for these items are out of date: their results get dropped and the items render again.
    private func invalidateRenders(_ ids: Set<String>) {
        rendering.subtract(ids)
        for id in ids { renderTokens[id] = nil; renderTasks.removeValue(forKey: id)?.cancel() }
    }

    /// Previous: back to the start of this song, or (in its first 3 s) to the song before it.
    public func previousTrack() {
        guard let item = currentItem, let index = timeline.firstIndex(where: { $0.id == item.id }), !mic.isOn else { return }
        let intoSong = mixTime - item.start
        var targetIndex = index
        if intoSong < 3 {
            // The song that started last before this one (by time, not list position: a skip can reorder the list).
            let earlier = timeline.indices.filter { i in
                let candidate = timeline[i]
                return i != index && candidate.momentID == nil && candidate.trackID != item.trackID
                    && candidate.start < item.start - 0.01 && !skippedItemIDs.contains(candidate.id)
            }
            targetIndex = earlier.max { timeline[$0].start < timeline[$1].start } ?? index
        }
        let target = timeline[targetIndex].start
        // If the list has the playing song before the one we go back to, it would not move with the rest: skip it.
        if targetIndex > index { skippedItemIDs.insert(item.id) }
        if isPlaying, hasStarted {
            // Another song crossfades in; the same song from its start just swaps.
            seamlessRestart(from: targetIndex, at: target, crossfade: targetIndex == index ? 0.03 : 1.5)
        } else {
            mixTime = target
            if hasStarted { stop(); mixTime = target }
            handledHolds = Set(timeline.filter { ($0.holdAt ?? .infinity) < mixTime }.map(\.id))
        }
    }

    /// Styles offered for a live change of the next transition (Now Playing's transition menu).
    public static let liveTechniques: [Technique] = [.blend, .quickBlend, .echoOut, .filterSweep, .acapellaTease, .vocalDrop,
                                                     .bridgeEdit, .fade, .cut, .backspin, .brake]

    /// The transition from the song playing now into the next one, if it can still be changed (not started yet,
    /// not locked, and the two songs blend in a mix set).
    public var changeableTransition: Transition? {
        guard let manifest, let now = currentItem, let next = nextItem, !now.standalone, now.momentID == nil,
              let transition = manifest.transitions.first(where: { $0.from == now.trackID && $0.to == next.trackID }),
              !transition.locked else { return nil }
        if let status = transitionStatus, status.transition.id == transition.id, status.progress > 0 { return nil }
        return transition
    }

    /// Live edits to the upcoming transition, newest last, each holding the transition as it was before. Undone with
    /// `undoTransitionEdit()` while that transition hasn't started mixing.
    public private(set) var transitionUndo: [(label: String, before: Transition?, sets: [MixSet]?)] = []

    /// Replaces one transition, saves the file and replans live, remembering the old version for undo.
    private func applyLiveEdit(_ edited: Transition, label: String) -> Bool {
        guard let package, let index = package.manifest.transitions.firstIndex(where: { $0.id == edited.id }) else { return false }
        let before = package.manifest.transitions[index]
        guard before != edited else { return true }
        var manifest = package.manifest
        manifest.transitions[index] = edited
        do { try EncorePackage(url: package.url, manifest: manifest).saveDraft() } catch { return false }
        transitionUndo.append((label, before, nil))
        if transitionUndo.count > 20 { transitionUndo.removeFirst() }
        update(manifest: manifest)
        return true
    }

    /// Puts back the transition as it was before the last live edit. False if it's already mixing or can't be saved.
    @discardableResult
    public func undoTransitionEdit() -> Bool {
        guard let package, let last = transitionUndo.last else { return false }
        var manifest = package.manifest
        if let before = last.before {
            if let status = transitionStatus, status.transition.id == before.id, status.progress > 0 { return false }
            guard let index = manifest.transitions.firstIndex(where: { $0.id == before.id }) else {
                transitionUndo.removeLast(); return false
            }
            manifest.transitions[index] = before
        }
        if let sets = last.sets { manifest.sets = sets }
        do { try EncorePackage(url: package.url, manifest: manifest).saveDraft() } catch { return false }
        transitionUndo.removeLast()
        update(manifest: manifest)
        return true
    }

    /// "Start Here": makes the playing song come in at the phrase nearest the playhead from now on (earlier or later
    /// than before): the in_bar of the transition into it, or its play_from as the first song of its set. An unsaved
    /// edit with undo. Returns the new start (seconds into the song), or nil.
    @discardableResult
    public func setPlayingSongStart() -> Double? {
        guard let manifest, let item = currentItem, item.momentID == nil,
              let track = manifest.tracks[item.trackID] else { return nil }
        let position = item.trackPosition(atMixTime: currentMixTime())
        if let t = transitionIntoPlayingSong(), let out = manifest.tracks[t.from] {
            guard let moved = TransitionMove.moved(t, .entry, toTrackTime: position, outgoing: out, incoming: track) else { return nil }
            return applyLiveEdit(moved.transition, label: "Start") ? moved.time : nil
        }
        // First song of its set (or a playlist song): play_from, snapped to the nearest phrase start.
        let phrases = Set(track.phrases.map(\.startBar)).compactMap { track.time(ofBar: $0) }
        let time = phrases.min { abs($0 - position) < abs($1 - position) } ?? position
        var edited = manifest
        var found = false
        for s in edited.sets.indices where s == edited.sets.firstIndex(where: { $0.id == item.setID }) {
            for b in edited.sets[s].timeline.indices {
                for e in edited.sets[s].timeline[b].entries.indices where edited.sets[s].timeline[b].entries[e].trackID == item.trackID {
                    edited.sets[s].timeline[b].entries[e].playFrom = time > 0.01 ? time : nil
                    found = true
                }
            }
        }
        guard found, edited != manifest, let package else { return found ? time : nil }
        do { try EncorePackage(url: package.url, manifest: edited).saveDraft() } catch { return nil }
        transitionUndo.append(("Start", nil, manifest.sets))
        if transitionUndo.count > 20 { transitionUndo.removeFirst() }
        update(manifest: edited)
        return time
    }

    /// The planned transition into the playing song from the song before it in its set, if there is one.
    public func transitionIntoPlayingSong() -> Transition? {
        guard let manifest, let item = currentItem, !item.standalone else { return nil }
        let base = MixSchedule(manifest: manifest, setID: item.setID, chain: false).items.filter { $0.momentID == nil }
        guard let i = base.firstIndex(where: { $0.trackID == item.trackID }), i > 0 else { return nil }
        return manifest.transitions.first { $0.from == base[i - 1].trackID && $0.to == item.trackID }
    }

    /// Swaps the style of the upcoming transition live: saves the file, re-renders the playing song's ending and
    /// hands it over with no gap. Returns false if it can't change any more (the mix started) or the save failed.
    @discardableResult
    public func changeUpcomingTransition(to technique: Technique) -> Bool {
        guard var transition = changeableTransition else { return false }
        guard transition.technique != technique else { return true }
        transition.technique = technique
        transition.automation = Curves.standard(for: technique)
        if technique == .cut { transition.lengthBars = 1 }
        else if transition.lengthBars < 2 { transition.lengthBars = 4 }
        transition.dirty = true
        transition.reason = "Changed live to \(technique.displayName)"
        return applyLiveEdit(transition, label: "Style")
    }

    /// Moves the upcoming mix to the phrase start nearest `trackTime` (seconds into the playing song's file) that
    /// is still ahead (at least 6 s from now). If the full length no longer fits before the song ends, the blend gets
    /// shorter (16, 8, 4, 2, 1 bars). Saves and replans live. Returns the new start time in the song, or nil.
    @discardableResult
    public func moveUpcomingTransition(toTrackTime trackTime: Double) -> Double? {
        moveUpcoming(.start, toTrackTime: trackTime)
    }

    /// Moves where the next song comes in (its `in_bar`) to the phrase start nearest `trackTime` (seconds into the
    /// next song's file). Shortens the blend if it no longer fits. Saves and replans live. Returns the new time, or nil.
    @discardableResult
    public func moveUpcomingEntry(toTrackTime trackTime: Double) -> Double? {
        moveUpcoming(.entry, toTrackTime: trackTime)
    }

    private func moveUpcoming(_ edge: TransitionMove.Edge, toTrackTime trackTime: Double) -> Double? {
        guard let package, let transition = changeableTransition, let item = currentItem,
              let outgoing = package.manifest.tracks[transition.from],
              let incoming = package.manifest.tracks[transition.to] else { return nil }
        let notBefore = edge == .start ? item.trackPosition(atMixTime: currentMixTime()) + 6 : nil
        guard let result = TransitionMove.moved(transition, edge, toTrackTime: trackTime, outgoing: outgoing,
                                                incoming: incoming, notBefore: notBefore) else { return nil }
        guard applyLiveEdit(result.transition, label: edge == .start ? "Mix Start" : "Comes In") else { return nil }
        return result.time
    }

    /// Where the next song comes in, in seconds into its file (nil if there's no planned transition to it).
    public var upcomingEntryTime: Double? {
        guard let manifest, currentItem?.standalone == false, let transition = changeableTransition ?? upcomingTransitionAny,
              let incoming = manifest.tracks[transition.to] else { return nil }
        return incoming.time(ofBar: transition.inBar)
    }

    private var upcomingTransitionAny: Transition? {
        guard let manifest, let now = currentItem, let next = nextItem else { return nil }
        return manifest.transitions.first { $0.from == now.trackID && $0.to == next.trackID }
    }

    public func stop() {
        tick?.invalidate()
        tick = nil
        for deck in decks { deck.player.stop(); deck.itemID = nil; deck.ramp = nil; deck.mixer.outputVolume = 1; deck.delay.wetDryMix = 0 }
        clock.stop()
        engine.stop()
        hasStarted = false
        backupPlayer?.stop()
        backupPlayer = nil
        backupTick?.invalidate()
        backupTick = nil
        backupAnchor = nil
        backupItemID = nil
        backupMicPause?.cancel()
        isPlaying = false
        scheduled = []
        invalidateRenders(rendering)
        pendingSkip = nil
        pendingSkipAt = nil
        pendingSetID = nil
        pendingSkipSetID = nil
        micRamp = nil
        micMixer.outputVolume = 1
        lastLevelTick = nil
        endActivity()
    }

    /// A start time every player hits at the same sample: a point on the deck mixer's render timeline (all players
    /// and the clock feed it, so they're pulled with the same timestamps). Exact at any review speed, unlike host
    /// time, which the speed unit stretches. Falls back to host time before the first render.
    private func sharedStartTime(after seconds: Double) -> AVAudioTime {
        if let node = deckSum.lastRenderTime, node.isSampleTimeValid, engine.isRunning {
            // Upstream of the speed unit, audio is pulled `reviewSpeed` times faster than real time.
            let lead = AVAudioFramePosition((seconds * reviewSpeed * node.sampleRate).rounded()) + 1024
            return AVAudioTime(sampleTime: node.sampleTime + lead, atRate: node.sampleRate)
        }
        return AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: seconds))
    }

    private func startClock(at time: Double) {
        let start = sharedStartTime(after: 0.08)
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

    /// Largest gap (seconds) between any running deck's own timeline and the mix clock (tests: decks stay in sync).
    /// How many decks are sounding `trackID` now, not counting ones fading out (tests: a song never plays over itself).
    func soundingDecks(for trackID: String) -> Int {
        let now = currentMixTime()
        return decks.filter { $0.itemID?.contains("/\(trackID)/") == true && $0.ramp == nil && $0.pieceStart <= now && $0.pieceEnd > now }.count
    }

    func deckSyncError() -> Double? {
        // Read every node at the same render instant, or the result is off by up to a buffer.
        guard let nodeTime = clock.lastRenderTime, nodeTime.isSampleTimeValid,
              let c = clock.playerTime(forNodeTime: nodeTime) else { return nil }
        let clockNow = clockOffset + Double(c.sampleTime) / c.sampleRate
        var worst: Double?
        for deck in decks where deck.player.isPlaying {
            guard let t = deck.player.playerTime(forNodeTime: nodeTime) else { continue }
            let deckNow = deck.offset + Double(t.sampleTime) / t.sampleRate
            worst = max(worst ?? 0, abs(deckNow - clockNow))
        }
        return worst
    }

    /// A sample-accurate start for one deck joining the running clock, and the mix time it starts at.
    private func deckStart(after seconds: Double) -> (time: AVAudioTime, mix: Double)? {
        guard let node = deckSum.lastRenderTime, node.isSampleTimeValid, clock.isPlaying,
              let now = clock.playerTime(forNodeTime: node) else { return nil }
        let lead = AVAudioFramePosition((seconds * reviewSpeed * node.sampleRate).rounded()) + 1024
        let time = AVAudioTime(sampleTime: node.sampleTime + lead, atRate: node.sampleRate)
        return (time, clockOffset + Double(now.sampleTime + lead) / now.sampleRate)
    }

    /// Mix time at a future host time, for restarting a deck in sync.
    private func mixTime(atHostTime host: UInt64) -> Double {
        guard let nodeTime = clock.lastRenderTime, nodeTime.isHostTimeValid,
              let playerTime = clock.playerTime(forNodeTime: nodeTime) else { return mixTime }
        let now = clockOffset + Double(playerTime.sampleTime) / playerTime.sampleRate
        // At review speed the mix runs `reviewSpeed` times faster than the wall clock.
        return now + (AVAudioTime.seconds(forHostTime: host) - AVAudioTime.seconds(forHostTime: nodeTime.hostTime)) * reviewSpeed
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
            renderCounter += 1
            let token = renderCounter
            renderTokens[item.id] = token
            let previous = index > 0 && isPlannedNeighbour(timeline[index - 1], item) ? timeline[index - 1] : nil
            let next = index + 1 < timeline.count ? timeline[index + 1] : nil
            let renderer = renderer, cache = cache
            renderTasks[item.id] = Task.detached(priority: .userInitiated) {
                guard !Task.isCancelled else { return } // replaced by a newer seek or edit before it began
                let result = Result { try renderer.renderPiece(item: item, previous: previous, next: next, index: index, package: package, cache: cache) }
                await MainActor.run { self.didRender(item: item, token: token, result: result) }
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

    /// The latest render asked for per item; older ones that finish late are ignored (they would double the song).
    @ObservationIgnored private var renderTokens: [String: Int] = [:]
    @ObservationIgnored private var renderCounter = 0
    @ObservationIgnored private var renderTasks: [String: Task<Void, Never>] = [:]

    private func didRender(item: MixSchedule.Item, token: Int, result: Result<MixRenderer.Piece, Error>) {
        guard renderTokens[item.id] == token else { return }
        renderTokens[item.id] = nil
        renderTasks[item.id] = nil
        rendering.remove(item.id)
        guard timeline.contains(where: { $0.id == item.id }) else { return } // re-flowed meanwhile
        switch result {
        case .success(var piece):
            if let entry = skipEntries[item.id] { shapeEntry(&piece.channels, fadeIn: entry.fadeInSeconds) }
            if handoverItemIDs.contains(item.id) { scheduleHandover(piece) } else { schedule(piece) }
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
        if engine.isRunning, let start = deckStart(after: 0.05) {
            deck.offset = start.mix
            deck.player.play(at: start.time)
        } else {
            let host = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.05)
            deck.offset = mixTime(atHostTime: host)
            if engine.isRunning { deck.player.play(at: AVAudioTime(hostTime: host)) }
        }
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

    // MARK: Adding songs live

    /// Seconds a live transition into an added song needs before it starts (render + hand-over time).
    static let liveLead: Double = 8

    /// The song "Play Next" goes after: the one playing now, or the next one if the playing song is too close to its
    /// end (or is a moment) to mix out of.
    private var liveAnchor: MixSchedule.Item? {
        guard let manifest else { return nil }
        let live = timeline.filter { !skippedItemIDs.contains($0.id) && $0.end > mixTime }
        let started = live.filter { $0.start <= mixTime + 0.001 }.max { $0.start < $1.start }
        let candidates = (started.map { [$0] } ?? []) + live.filter { $0.start > mixTime + 0.001 }.sorted { $0.start < $1.start }
        return candidates.first { item in
            guard item.momentID == nil, let track = manifest.tracks[item.trackID] else { return false }
            let notBefore = item.trackPosition(atMixTime: max(mixTime + Self.liveLead, item.start))
            return AutoTransition.outBar(in: track, lengthBars: 1, notBefore: notBefore) != nil
        }
    }

    /// Where "Play Next" puts a song: after the song playing now, in its set.
    public var playNextPlacement: SongInsertion.Placement? {
        liveAnchor.map { .after(trackID: $0.trackID, setID: $0.setID) }
    }

    /// The earliest bar of the playing song a "Play Next" transition may start on.
    public var liveNotBeforeBar: Int? {
        guard let anchor = liveAnchor, let track = manifest?.tracks[anchor.trackID] else { return nil }
        return track.beatgrid.bar(at: notBefore(for: anchor)) + 1
    }

    private func notBefore(for anchor: MixSchedule.Item) -> Double {
        guard hasStarted else { return 0 }
        return anchor.trackPosition(atMixTime: max(mixTime + Self.liveLead, anchor.start))
    }

    private func notBefore(for placement: SongInsertion.Placement) -> Double {
        if case .after(let trackID, let setID) = placement, let anchor = liveAnchor, anchor.trackID == trackID, anchor.setID == setID {
            return notBefore(for: anchor)
        }
        return 0
    }

    /// The plan for adding `analyzed` at `placement` (nothing is saved or changed).
    public func previewInsertion(_ analyzed: AnalyzedTrack, placement: SongInsertion.Placement,
                                 incomingChoice: TransitionChoice? = nil, outgoingChoice: TransitionChoice? = nil) throws -> SongInsertion.Result {
        guard let manifest else { throw EncoreError.invalidManifest("no party is open") }
        return try SongInsertion.insert(analyzed, into: manifest, placement: placement, notBefore: notBefore(for: placement),
                                        incomingChoice: incomingChoice, outgoingChoice: outgoingChoice)
    }

    /// Adds a song the host dropped in: copies `source` into the package, plans its transitions, saves the file and,
    /// if the night is playing that part of the set, re-plans live (the playing song's ending is re-rendered and
    /// swapped in seamlessly, so "Play Next" really plays next).
    @discardableResult
    public func addSong(from source: URL, analyzed: AnalyzedTrack, placement: SongInsertion.Placement,
                        incomingChoice: TransitionChoice? = nil, outgoingChoice: TransitionChoice? = nil) throws -> SongInsertion.Result {
        guard let package else { throw EncoreError.invalidManifest("no party is open") }
        let planned = try previewInsertion(analyzed, placement: placement, incomingChoice: incomingChoice, outgoingChoice: outgoingChoice)
        var copied = analyzed
        copied.track = try package.addAudio(from: source, analyzed: analyzed, id: planned.trackID)
        let result = try SongInsertion.insert(copied, into: package.manifest, placement: placement, notBefore: notBefore(for: placement),
                                              incomingChoice: incomingChoice, outgoingChoice: outgoingChoice)
        let updated = EncorePackage(url: package.url, manifest: result.manifest)
        try updated.saveDraft()
        // Switch to the new plan first: re-rendering and loop passes read it.
        self.package = updated
        applyLiveInsertion(result, placement: placement, manifest: updated.manifest)
        return result
    }

    /// A spot "Best spot" picked: where, when it would start, and why.
    public struct BestSpot: Sendable, Equatable {
        public var placement: SongInsertion.Placement
        /// Seconds from now until the song would start (about).
        public var startsIn: Double
        public var afterTitle: String
        public var cost: Double
    }

    /// The best place for `track` in the next `window` seconds of the live plan: at least `skip` songs past the one
    /// playing, never in a performance set, never after a moment or a hold, and never where the planned transition
    /// is locked. Lowest key/tempo/energy/genre cost wins (earlier on a tie). Nil when nothing qualifies.
    public func bestSpot(for track: Track, window: Double = 20 * 60, skip: Int = 2) -> BestSpot? {
        guard let manifest else { return nil }
        let upcoming = timeline.filter { !skippedItemIDs.contains($0.id) && $0.end > mixTime }.sorted { $0.start < $1.start }
        guard upcoming.count > skip + 1 else { return nil }
        var best: BestSpot?
        for index in (skip + 1)..<upcoming.count {
            let anchor = upcoming[index - 1]
            guard anchor.start - mixTime < window else { break }
            guard anchor.momentID == nil, anchor.holdAt == nil, let before = manifest.tracks[anchor.trackID],
                  let set = manifest.set(id: anchor.setID), set.kind != .performance else { continue }
            let next = upcoming[index]
            let after = next.momentID == nil ? manifest.tracks[next.trackID] : nil
            if let planned = manifest.transitions.first(where: { $0.from == anchor.trackID && $0.to == next.trackID }), planned.locked { continue }
            let cost = SongInsertion.fitCost(track, between: before, and: after, maxStretchPercent: manifest.rules.maxStretchPercent)
            if best == nil || cost < best!.cost - 0.01 {
                best = BestSpot(placement: .after(trackID: anchor.trackID, setID: anchor.setID),
                                startsIn: max(0, (after == nil ? anchor.end : next.start) - mixTime),
                                afterTitle: before.title, cost: cost)
            }
        }
        return best
    }

    /// Songs in the open file that no set plays: the bench prepared before the party.
    public var benchTracks: [Track] { manifest.map(SongInsertion.bench(in:)) ?? [] }

    /// Places a bench song (already analysed and in the file) live, like `addSong` but with nothing to copy.
    @discardableResult
    public func addBenchSong(_ trackID: String, placement: SongInsertion.Placement,
                             incomingChoice: TransitionChoice? = nil, outgoingChoice: TransitionChoice? = nil) throws -> SongInsertion.Result {
        guard let package, let track = package.manifest.tracks[trackID] else { throw SongInsertionError.unknownTrack(trackID) }
        let result = try SongInsertion.insert(AnalyzedTrack(track: track), into: package.manifest, placement: placement,
                                              notBefore: notBefore(for: placement), incomingChoice: incomingChoice,
                                              outgoingChoice: outgoingChoice)
        let updated = EncorePackage(url: package.url, manifest: result.manifest)
        try updated.saveDraft()
        self.package = updated
        applyLiveInsertion(result, placement: placement, manifest: updated.manifest)
        return result
    }

    /// The open file changed on disk (another tool rewrote it): keep the song playing now and its position, and
    /// rebuild everything after it from the new plan. The playing song's ending is re-rendered and swapped in
    /// seamlessly if its way into the next song changed.
    public func reloadFromDisk(_ manifest: Manifest) {
        guard let package, manifest != package.manifest else { return }
        self.package = EncorePackage(url: package.url, manifest: manifest)
        replan(manifest)
    }

    /// Rebuilds the plan after the playing song from `manifest` (already the open package's), keeping what plays now.
    private func replan(_ manifest: Manifest) {
        guard hasStarted else {
            let first = timeline.first
            let setID = first.flatMap { manifest.set(id: $0.setID) != nil ? $0.setID : nil }
            timeline = MixSchedule(manifest: manifest, setID: setID, startAt: first?.start ?? 0).items
            extendLoops()
            applyLevelImmediately()
            return
        }
        let wasPlaying = isPlaying
        if !wasPlaying {
            let resumeAt = mixTime
            stop()
            mixTime = resumeAt
        }
        let live = timeline.indices.filter { !skippedItemIDs.contains(timeline[$0].id) && timeline[$0].end > mixTime }
        guard let anchorIndex = live.last(where: { timeline[$0].start <= mixTime + 0.001 }) ?? live.first else { return }
        let anchor = timeline[anchorIndex]
        // The new plan for the anchor's set, from the anchor's song on.
        let fresh = MixSchedule(manifest: manifest, setID: manifest.set(id: anchor.setID) != nil ? anchor.setID : manifest.startSet?.id).items
        guard let match = fresh.firstIndex(where: { $0.trackID == anchor.trackID && $0.momentID == anchor.momentID }) else {
            // The playing song is gone from the plan: let it finish, then carry on with the new plan's next song.
            var rest = fresh.filter { $0.setID == anchor.setID }
            if let first = rest.first { rest = rest.map { $0.shifted(by: anchor.end - first.start) } }
            timeline = Array(timeline.prefix(anchorIndex + 1)) + rest
            rescheduleAfterEdit(anchor: anchor, oldIDs: [], wasPlaying: wasPlaying)
            return
        }
        var head = anchor
        let planned = fresh[match]
        head.end = planned.end - (planned.start - planned.trackFrom) + (anchor.start - anchor.trackFrom)
        head.holdAt = planned.holdAt.map { $0 - (planned.start - planned.trackFrom) + (anchor.start - anchor.trackFrom) }
        head.holdPointID = planned.holdPointID
        head.endFadeSeconds = planned.endFadeSeconds
        head.holdNextSetID = planned.holdNextSetID
        head.stopsAfter = planned.stopsAfter
        head.loopSetID = planned.loopSetID
        head.standalone = planned.standalone
        if planned.trackFrom == anchor.trackFrom { head.cuts = planned.cuts }
        let delta = (anchor.start - anchor.trackFrom) - (planned.start - planned.trackFrom)
        let tail = fresh.suffix(from: match + 1).map { $0.shifted(by: delta) }
        let oldIDs = Set(timeline.suffix(from: anchorIndex).map(\.id))
        timeline = Array(timeline.prefix(anchorIndex)) + [head] + tail
        rescheduleAfterEdit(anchor: head, oldIDs: oldIDs, wasPlaying: wasPlaying)
    }

    /// After the plan after `anchor` changed: drop queued audio that moved, re-render the anchor (hand-over while it
    /// sounds), keep loops going and refill.
    private func rescheduleAfterEdit(anchor: MixSchedule.Item, oldIDs: Set<String>, wasPlaying: Bool) {
        let newIDs = Set(timeline.map(\.id))
        for deck in decks where deck.itemID != nil {
            guard let id = deck.itemID, oldIDs.contains(id) || !newIDs.contains(id) else { continue }
            if id == anchor.id, deck.pieceStart <= mixTime + 0.01 { continue }
            if deck.pieceStart > mixTime + 0.01 { release(deck) }
        }
        scheduled = scheduled.filter { newIDs.contains($0) && !oldIDs.contains($0) }
        invalidateRenders(oldIDs)
        if wasPlaying, anchor.start <= mixTime + 0.01, decks.contains(where: { $0.itemID == anchor.id }) {
            handoverItemIDs.insert(anchor.id)
        }
        extendLoops()
        if wasPlaying { fillSchedule() }
    }

    /// Puts the added song into the live timeline after its anchor, shifting what follows.
    private func applyLiveInsertion(_ result: SongInsertion.Result, placement: SongInsertion.Placement, manifest: Manifest) {
        if manifest.set(id: placement.setID)?.isPlaylist == true {
            // Playlist set: no transitions to fit, just the new order.
            replan(manifest)
            return
        }
        guard hasStarted else {
            // Not playing yet: rebuild the plan from where it starts.
            let first = timeline.first
            timeline = MixSchedule(manifest: manifest, setID: first?.setID, startAt: first?.start ?? 0).items
            extendLoops()
            return
        }
        let wasPlaying = isPlaying
        if !wasPlaying {
            // Paused or holding: drop what's queued; Play renders again from here.
            let resumeAt = mixTime
            stop()
            mixTime = resumeAt
        }
        guard let anchorIndex = anchorIndex(for: placement), let newTrack = manifest.tracks[result.trackID] else { return }
        let anchor = timeline[anchorIndex]
        let blockID = manifest.set(id: anchor.setID)?.timeline.first { $0.entries.contains { $0.trackID == result.trackID } }?.id ?? anchor.blockID
        var head = anchor
        // A set-end hold/stop/loop on the anchor moves to the added song (it is the set's last song now).
        let setEnd = (holdAt: anchor.holdPointID == nil ? anchor.holdAt : nil, fade: anchor.holdPointID == nil ? anchor.endFadeSeconds : nil,
                      next: anchor.holdNextSetID, stops: anchor.stopsAfter, loop: anchor.loopSetID)
        if setEnd.fade != nil || setEnd.next != nil || setEnd.stops || setEnd.loop != nil {
            head.endFadeSeconds = nil
            head.holdNextSetID = nil
            head.stopsAfter = false
            head.loopSetID = nil
            if anchor.holdPointID == nil { head.holdAt = nil }
            if let track = manifest.tracks[anchor.trackID] { head.end = head.start + (track.duration - head.trackFrom) }
        }
        let canOverlap = head.momentID == nil && head.holdAt == nil
        var added = MixSchedule.Item(trackID: newTrack.id, blockID: blockID, start: head.end, end: head.end + newTrack.duration,
                                     trackFrom: 0, setID: anchor.setID)
        if canOverlap, let entered = MixSchedule.entry(manifest: manifest, after: (head.trackID, head.start, head.trackFrom),
                                                       trackID: newTrack.id, trackTo: newTrack.duration) {
            added.start = entered.start
            added.trackFrom = entered.trackFrom
            added.stretch = entered.stretch
            added.end = entered.start + (newTrack.duration - entered.trackFrom)
            head.end = entered.start + entered.overlap
        }
        // The set-end markers, now on the added song.
        if let fade = setEnd.fade { added.endFadeSeconds = min(fade, added.duration) }
        if setEnd.holdAt != nil { added.holdAt = added.end }
        added.holdNextSetID = setEnd.next
        added.stopsAfter = setEnd.stops
        added.loopSetID = setEnd.loop

        // What followed the anchor re-enters from the added song, and everything after it moves by the same amount.
        var tail = Array(timeline.suffix(from: anchorIndex + 1))
        if let first = tail.first {
            var moved = first
            if added.holdAt == nil, added.endFadeSeconds == nil, first.momentID == nil, let track = manifest.tracks[first.trackID],
               let entered = MixSchedule.entry(manifest: manifest, after: (added.trackID, added.start, added.trackFrom),
                                               trackID: first.trackID, trackTo: track.duration) {
                let oldZero = first.start - first.trackFrom
                let endPosition = first.end - oldZero
                moved.start = entered.start
                moved.trackFrom = entered.trackFrom
                moved.stretch = entered.stretch
                let newZero = moved.start - moved.trackFrom
                moved.end = newZero + endPosition
                moved.holdAt = first.holdAt.map { $0 - oldZero + newZero }
                added.end = entered.start + entered.overlap
                let delta = newZero - oldZero
                tail = [moved] + tail.dropFirst().map { $0.shifted(by: delta) }
            } else {
                let delta = added.end - first.start
                tail = tail.map { $0.shifted(by: delta) }
            }
        }
        let oldIDs = Set(timeline.suffix(from: anchorIndex).map(\.id))
        timeline = Array(timeline.prefix(anchorIndex)) + [head, added] + tail
        let newIDs = Set(timeline.map(\.id))

        // Re-render the anchor (its ending changed) and drop queued audio for anything that moved.
        for deck in decks where deck.itemID != nil {
            guard let id = deck.itemID, oldIDs.contains(id) || !newIDs.contains(id) else { continue }
            if id == head.id, deck.pieceStart <= mixTime + 0.01 { continue } // sounding: handed over below
            if deck.pieceStart > mixTime + 0.01 { release(deck) }
        }
        scheduled = scheduled.filter { newIDs.contains($0) && !oldIDs.contains($0) }
        if wasPlaying, head.start <= mixTime + 0.01, decks.contains(where: { $0.itemID == head.id }) {
            handoverItemIDs.insert(head.id)
        }
        extendLoops()
        if wasPlaying { fillSchedule() }
    }

    /// The live item a placement goes after (nil if that part of the night isn't in the live plan).
    private func anchorIndex(for placement: SongInsertion.Placement) -> Int? {
        let live = timeline.indices.filter { !skippedItemIDs.contains(timeline[$0].id) && timeline[$0].end > mixTime }
        switch placement {
        case .after(let trackID, let setID):
            let matching = live.filter { timeline[$0].trackID == trackID && timeline[$0].setID == setID }
            return matching.last { timeline[$0].start <= mixTime + 0.001 } ?? matching.first
        case .endOfSet(let setID):
            return live.first { index in
                guard timeline[index].setID == setID else { return false }
                let next = index + 1 < timeline.count ? timeline[index + 1] : nil
                return next == nil || next?.setID != setID || timeline[index].loopSetID != nil
            }
        }
    }

    /// Swaps a sounding item for its re-render: the new audio starts a moment from now on a free deck, sample-aligned
    /// with the old, and the old deck fades out over 30 ms (identical audio, so no audible seam).
    private func scheduleHandover(_ piece: MixRenderer.Piece) {
        let item = piece.item
        guard isPlaying, let old = decks.first(where: { $0.itemID == item.id && $0.ramp == nil }) else {
            handoverItemIDs.remove(item.id)
            if !decks.contains(where: { $0.itemID == item.id }) { schedule(piece) }
            return
        }
        // Every deck busy (quick seeks still crossfading): stay a handover; the next tick renders it again.
        guard let deck = freeDeck(), let full = makeBuffer(piece.channels) else { return }
        handoverItemIDs.remove(item.id)
        let at = currentMixTime() + 0.2 * reviewSpeed
        let dropFrames = AVAudioFrameCount(max(0, ((at - item.start) * sampleRate).rounded()))
        guard dropFrames + 1 < full.frameLength else { return }
        let remaining = full.frameLength - dropFrames
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: remaining) else { return }
        buffer.frameLength = remaining
        let fadeSeconds = handoverFades.removeValue(forKey: item.id) ?? 0.03
        let fade = min(Int(remaining), Int(fadeSeconds * sampleRate))
        for c in 0..<2 {
            buffer.floatChannelData![c].update(from: full.floatChannelData![c] + Int(dropFrames), count: Int(remaining))
            for i in 0..<fade { buffer.floatChannelData![c][i] *= Float(i) / Float(fade) } // linear: sums to 1 with the old
        }
        let startTime = item.start + Double(dropFrames) / sampleRate
        deck.player.scheduleBuffer(buffer, at: AVAudioTime(sampleTime: AVAudioFramePosition(((startTime - deck.offset) * sampleRate).rounded()),
                                                           atRate: sampleRate))
        deck.itemID = item.id
        deck.pieceStart = item.start
        deck.pieceEnd = startTime + Double(remaining) / sampleRate
        deck.mixer.outputVolume = 1
        deck.delay.wetDryMix = 0
        deck.ramp = nil
        old.itemID = item.id + "#replaced"
        old.ramp = Ramp(startTime: startTime, duration: fadeSeconds, from: old.mixer.outputVolume, to: 0, equalPower: false)
        scheduled.insert(item.id)
    }

    // MARK: Mic (B4)

    /// Sets the desired mic state. Devices send the desired state, so two taps on two devices can't fight.
    public func setMic(on: Bool) {
        guard on != mic.isOn else { return }
        if isUsingBackup { setBackupMic(on: on); return }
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
    /// `inSet`: which set's entry of the song, when it's planned in more than one (nil: the current set's, else the first).
    public func planSkip(to trackID: String, timing: SkipTiming, inSet setID: String? = nil) -> SkipPlan? {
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
                                     to: trackID, timing: timing, landing: plannedEntry(for: trackID, preferring: setID ?? current.setID))
    }

    /// Where `trackID` is planned to come in, in its set (the transition's in_bar, or play_from for a set's first
    /// song; unsaved edits included), as an entry cue. Nil if the song isn't in a set.
    public func plannedEntry(for trackID: String, preferring setID: String?) -> EntryCue? {
        manifest.flatMap { MixSchedule.plannedEntry($0, for: trackID, preferring: setID) }
    }

    /// When a skip planned at a spot in the playing song happens on the mix clock: sections cut out of the song don't
    /// count, and it's never after the song is over.
    private func skipMixTime(_ plan: SkipPlan, in current: MixSchedule.Item) -> Double {
        var position = plan.startTime
        if let cut = current.cuts.first(where: { position > $0.from && position < $0.to }) { position = cut.to }
        let time = current.mixTime(ofTrackPosition: position) ?? current.start + (plan.startTime - current.trackFrom)
        return max(mixTime, min(time, current.end - 0.3))
    }

    public func confirmSkip(_ plan: SkipPlan, inSet setID: String? = nil) {
        guard let current = currentItem else { return }
        pendingSkip = plan
        pendingSkipAt = skipMixTime(plan, in: current)
        pendingSetID = nil
        // Skipping into a song from another set moves the night into that set.
        pendingSkipSetID = manifest?.setID(forTrack: plan.toTrackID, preferring: setID ?? current.setID)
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
        // Never one that's over: a seek moves the playing song's start back past songs heard before it.
        return timeline.filter { $0.start > current.start && $0.end > mixTime && $0.id != current.id && !skippedItemIDs.contains($0.id) }
            .min { $0.start < $1.start }
    }

    /// The queue as planned: every song and moment of the night in order, set after set. The order and numbers never
    /// change while it plays (skips, seeks, loops and set changes only move which one is current).
    public var queueItems: [MixSchedule.Item] {
        guard let manifest, let current = currentItem else { return [] }
        let planned = queuePlan ?? MixSchedule.nightOrder(manifest)
        queuePlan = planned
        var items = planned
        // Playing something that was just taken out of the plan: show it before what comes next.
        if !items.contains(where: { $0.queueID == current.queueID }) {
            let next = nextItem.flatMap { n in items.firstIndex { $0.queueID == n.queueID } }
            items.insert(current, at: next ?? 0)
        }
        return items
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

    /// Playback › Play Backup Mix, and what a failure falls back to. With several sets the night moves on whenever the
    /// host changes set (Welcome and Dinner end by tap), so no fixed recording can match it: each song plays from its own
    /// file instead (`startSongBackup`). A one-set party uses `backup/full_mix.m4a` when it has one.
    public func playBackupMix() {
        guard let package else { return }
        let recording = package.resolve("backup/full_mix.m4a")
        let useRecording = package.manifest.sets.count <= 1 && FileManager.default.fileExists(atPath: recording.path(percentEncoded: false))
        stop()
        if useRecording, playRecording(recording) { return }
        if !startSongBackup() { lastError = "The backup couldn’t start: no song files to play here." }
    }

    private func playRecording(_ url: URL) -> Bool {
        guard let package, let player = try? AVAudioPlayer(contentsOf: url) else { return false }
        player.volume = min(max(volume, 0), 1)
        player.currentTime = Self.backupStart(mixTime: mixTime, backupLength: player.duration, setCount: package.manifest.sets.count)
        player.play()
        backupPlayer = player
        isUsingBackup = true
        isPlaying = true
        return true
    }

    /// Where the backup recording starts: with one set the recording follows the night; never past its end.
    nonisolated static func backupStart(mixTime: Double, backupLength: Double, setCount: Int) -> Double {
        guard setCount <= 1, mixTime >= 0, mixTime < backupLength - 1 else { return 0 }
        return mixTime
    }

    private func fail(_ message: String) {
        lastError = message + " Playing the backup."
        playBackupMix()
    }

    // MARK: Song-by-song backup

    /// Plays the night from where it is, one song file at a time, on a plain AVAudioPlayer (no engine): the playing
    /// song from its spot, then the next ones with plain cuts, keeping cuts, explicit-word mutes, set levels, the
    /// volume, holds, loops and set ends. The UI and remotes follow (it moves `mixTime`). False when nothing can play.
    @discardableResult
    func startSongBackup() -> Bool {
        guard package != nil, !timeline.isEmpty, mixTime < totalDuration else { return false }
        isUsingBackup = true
        resumeSongBackup()
        return true
    }

    private func resumeSongBackup() {
        backupMicPause?.cancel()
        if mic.isOn { mic = MicState() }
        if !isUsingBackup { isUsingBackup = true }
        backupAnchor = (.now, mixTime)
        backupItemID = nil // re-opens and re-seeks the song at the right spot
        isPlaying = true
        beginActivity()
        if backupTick == nil {
            let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.songBackupStep() }
            }
            RunLoop.main.add(timer, forMode: .common)
            backupTick = timer
        }
        songBackupStep()
    }

    /// What the backup plays now: the file and the position in it (tests and diagnostics).
    var backupNowPlaying: (file: URL, position: Double, playing: Bool)? {
        backupPlayer.flatMap { p in p.url.map { ($0, p.currentTime, p.isPlaying) } }
    }

    private func pauseSongBackup() {
        if let anchor = backupAnchor { mixTime = anchor.mix + Date.now.timeIntervalSince(anchor.date) }
        backupAnchor = nil
        backupPlayer?.pause()
        isPlaying = false
    }

    private func setBackupMic(on: Bool) {
        if on {
            mic = MicState(isOn: true, since: .now, reason: .button)
            backupPlayer?.setVolume(0, fadeDuration: fader.fadeOutSeconds)
            let fade = fader.fadeOutSeconds
            backupMicPause = Task { [weak self] in
                try? await Task.sleep(for: .seconds(fade))
                guard !Task.isCancelled else { return }
                self?.pauseSongBackup()
            }
        } else {
            resumeSongBackup()
        }
    }

    /// The song file an item plays (a moment's own file when it has no track).
    private func backupFile(for item: MixSchedule.Item) -> URL? {
        guard let package else { return nil }
        if let file = package.manifest.tracks[item.trackID]?.file { return package.resolve(file) }
        if let id = item.momentID, let file = package.manifest.moment(id: id)?.audio.first?.file { return package.resolve(file) }
        return nil
    }

    /// Where in its file an item is at mix time `t` (inside a tempo-matched overlap it runs at the stretch rate).
    nonisolated static func backupPosition(_ item: MixSchedule.Item, at t: Double) -> (position: Double, rate: Double) {
        if let s = item.stretch, t < item.start + s.outputLength {
            return (s.sourceFrom + (t - item.start) * s.rate, s.rate)
        }
        return (item.trackPosition(atMixTime: t), 1)
    }

    /// The item the backup plays at `t`: the newest one sounding (a planned blend becomes a cut where the next song
    /// comes in).
    nonisolated static func backupItem(at t: Double, in timeline: [MixSchedule.Item], skipped: Set<String>) -> MixSchedule.Item? {
        timeline.filter { $0.start <= t + 0.001 && $0.end > t && !skipped.contains($0.id) }.max { $0.start < $1.start }
    }

    private func songBackupStep() {
        guard isUsingBackup, let anchor = backupAnchor, let manifest else { return }
        let t = anchor.mix + Date.now.timeIntervalSince(anchor.date)
        mixTime = t
        extendLoops()
        // Hold points and set-end holds: wait there, like the engine ("Start <set>" / Resume Music carries on).
        if let item = timeline.first(where: { $0.holdAt != nil && !handledHolds.contains($0.id) && t >= $0.holdAt! - 0.005 }) {
            handledHolds.insert(item.id)
            pauseSongBackup()
            mixTime = max(t, item.holdAt!)
            let hold = manifest.holdPoints.first { $0.id == item.holdPointID }
            let nextSetName = item.holdNextSetID.flatMap { manifest.set(id: $0)?.name }
            let momentName = nextSetName ?? hold?.momentID.flatMap { manifest.moment(id: $0)?.name } ?? hold?.label
            mic = MicState(isOn: true, since: .now, reason: .holdPoint, momentName: momentName)
            return
        }
        if t >= totalDuration {
            let last = timeline.last
            stop()
            isUsingBackup = true // Play goes on in the backup (a following set, or the night again)
            mixTime = t
            if let last, manifest.hasSets, last.stopsAfter { endedSetID = last.setID }
            return
        }
        guard let item = Self.backupItem(at: t, in: timeline, skipped: skippedItemIDs) else {
            backupPlayer?.pause() // a gap in the plan: silence until the next item
            return
        }
        let (position, rate) = Self.backupPosition(item, at: t)
        if backupItemID != item.id || backupPlayer == nil {
            backupPlayer?.stop()
            backupPlayer = nil
            backupItemID = item.id
            guard let url = backupFile(for: item), let player = try? AVAudioPlayer(contentsOf: url) else {
                lastError = "Backup: couldn’t open “\(manifest.tracks[item.trackID]?.title ?? item.trackID)”; carrying on with the next song."
                return
            }
            player.enableRate = true
            player.prepareToPlay()
            player.currentTime = min(max(position, 0), player.duration)
            backupPlayer = player
            player.play()
        }
        guard let player = backupPlayer else { return }
        if !player.isPlaying, position < player.duration { player.play() }
        if abs(player.currentTime - position) > 0.3 { player.currentTime = min(max(position, 0), player.duration) } // cuts
        if abs(Double(player.rate) - rate) > 0.001 { player.rate = Float(rate) }
        let muted = item.mutes.contains { position >= $0.from && position < $0.to }
        let level = muted ? 0 : min(max(volume, 0), 1) * SetGain.linear(manifest.set(id: item.setID)?.levelDB ?? 0)
        if backupMicPause == nil || mic.isOn == false, abs(player.volume - level) > 0.001 { player.volume = level }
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
