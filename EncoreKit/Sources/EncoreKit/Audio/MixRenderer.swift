import Foundation

/// Offline renderer (M2, first version): builds the main path of a mix from tracks + manifest curves.
///
/// Implemented: sample-accurate placement on downbeats, volume automation, the bass swap
/// (low-band split with a one-pole crossover), high-pass on the incoming track, echo out
/// (BPM-synced feedback delay with a low-pass), moments played exactly as cut, a −1 dBFS peak limiter.
/// Tempo plans: the incoming track is time-stretched (AVAudioUnitTimePitch) for the transition overlap, then plays
/// at natural tempo (instant return; `ramp_back_bars` is not applied yet) — see docs/apple/DEVIATIONS.md.
public struct MixRenderer: Sendable {
    public var sampleRate: Double = 44_100
    public var ceiling: Float = 0.891 // −1 dBFS

    public init() {}

    public struct Output: Sendable {
        public var channels: [[Float]]
        public var sampleRate: Double
        public var duration: Double { Double(channels.first?.count ?? 0) / sampleRate }
        public var peak: Float { channels.flatMap { $0 }.reduce(0) { max($0, abs($1)) } }
    }

    /// One schedule item rendered with its transitions baked in, ready to play at `mixStart`.
    public struct Piece: Sendable {
        public var index: Int
        public var item: MixSchedule.Item
        public var channels: [[Float]]
        public var mixStart: Double { item.start }
    }

    /// Renders the whole main path (blocks in order, moments exactly as cut).
    public func renderMix(package: EncorePackage) throws -> Output {
        let schedule = MixSchedule(manifest: package.manifest)
        let total = Int((schedule.totalDuration + 2) * sampleRate)
        var out = [[Float]](repeating: [Float](repeating: 0, count: total), count: 2)
        let cache = AudioCache(capacity: 8)
        for index in schedule.items.indices {
            let piece = try renderPiece(index, schedule: schedule, package: package, cache: cache)
            mix(piece.channels, into: &out, at: Int(piece.mixStart * sampleRate), gain: { _ in 1 })
        }
        limit(&out)
        return Output(channels: out, sampleRate: sampleRate)
    }

    /// Renders one set on its own (one pass if it loops), with its transitions, cuts, mutes and fades, starting at 0.
    public func renderSet(package: EncorePackage, setID: String, progress: (@Sendable (Double) -> Void)? = nil) throws -> Output {
        let schedule = MixSchedule(manifest: package.manifest, setID: setID, chain: false)
        let origin = schedule.items.map(\.start).min() ?? 0
        let total = Int((schedule.totalDuration - origin + 2) * sampleRate)
        var out = [[Float]](repeating: [Float](repeating: 0, count: max(0, total)), count: 2)
        let cache = AudioCache(capacity: 8)
        for index in schedule.items.indices {
            let piece = try renderPiece(index, schedule: schedule, package: package, cache: cache)
            mix(piece.channels, into: &out, at: Int((piece.mixStart - origin) * sampleRate), gain: { _ in 1 })
            progress?(Double(index + 1) / Double(schedule.items.count))
        }
        // Trim trailing silence past the last item.
        let end = min(out[0].count, Int((schedule.totalDuration - origin) * sampleRate) + Int(0.5 * sampleRate))
        if end > 0 { out = out.map { Array($0.prefix(end)) } }
        limit(&out)
        return Output(channels: out, sampleRate: sampleRate)
    }

    /// Silences each mute range (with 8 ms ramps so it never clicks). Ranges are track seconds.
    static func applyMutes(_ region: inout [[Float]], item: MixSchedule.Item, sampleRate: Double) {
        let ramp = max(1, Int(0.008 * sampleRate))
        for mute in item.mutes where mute.to > mute.from {
            guard let a = item.mixTime(ofTrackPosition: max(mute.from, item.trackFrom)),
                  let b = item.mixTime(ofTrackPosition: min(mute.to, item.trackFrom + item.trackSpan)) else { continue }
            let from = Int((a - item.start) * sampleRate), to = Int((b - item.start) * sampleRate)
            for c in region.indices {
                let n = region[c].count
                guard from < n, to > 0, to > from else { continue }
                for i in max(0, from - ramp)..<min(n, to + ramp) {
                    let gain: Float
                    if i < from { gain = Float(from - i) / Float(ramp) }
                    else if i >= to { gain = Float(i - to + 1) / Float(ramp) }
                    else { gain = 0 }
                    region[c][i] *= min(1, gain)
                }
            }
        }
    }

    /// One playlist song exactly as its entry plays it (trims, cuts, fade), for previews.
    public static func renderEdited(_ entry: BlockEntry, track: Track, source: [[Float]], sampleRate: Double) -> [[Float]] {
        let from = max(0, entry.playFrom ?? 0), to = min(entry.playTo ?? track.duration, track.duration)
        guard to > from else { return source.map { _ in [] } }
        let cuts = entry.keptCuts(from: from, to: to)
        let length = (to - from) - cuts.reduce(0) { $0 + $1.length }
        var item = MixSchedule.Item(trackID: track.id, blockID: "", start: 0, end: max(0, length), trackFrom: from)
        item.cuts = cuts
        item.mutes = entry.mutes ?? []
        var out = fit(splice(source, item: item, sampleRate: sampleRate), to: Int((item.duration * sampleRate).rounded()))
        applyMutes(&out, item: item, sampleRate: sampleRate)
        if let fade = entry.fadeOutSeconds, fade > 0 {
            let fader = MicFader(fadeOutSeconds: min(fade, item.duration))
            let begin = max(0, Int((item.duration - fade) * sampleRate))
            for c in out.indices where begin < out[c].count { fader.applyFadeOut(&out[c], startFrame: begin, sampleRate: sampleRate) }
        }
        return out
    }

    /// The kept sections of an item with cuts, joined end to end. Each join gets a 10 ms equal-power crossfade so
    /// the jump never clicks.
    static func splice(_ source: [[Float]], item: MixSchedule.Item, sampleRate: Double) -> [[Float]] {
        var ranges: [(Double, Double)] = []
        var from = item.trackFrom
        for cut in item.cuts {
            if cut.from > from { ranges.append((from, cut.from)) }
            from = max(from, cut.to)
        }
        let end = item.trackFrom + item.trackSpan
        if end > from { ranges.append((from, end)) }
        let xfade = Int(0.01 * sampleRate)
        var out = [[Float]](repeating: [], count: source.count)
        for (index, range) in ranges.enumerated() {
            // Each later section starts `xfade` early so the crossfade keeps the total length.
            let lead = index == 0 ? 0 : Double(xfade) / sampleRate
            let piece = AudioIO.slice(source, from: max(0, range.0 - lead), to: range.1, sampleRate: sampleRate)
            for c in out.indices {
                let add = c < piece.count ? piece[c] : []
                let overlap = index == 0 ? 0 : min(xfade, out[c].count, add.count)
                let base = out[c].count - overlap
                for i in 0..<overlap {
                    let t = Float(i) / Float(max(1, overlap))
                    out[c][base + i] = out[c][base + i] * cos(t * .pi / 2) + add[i] * sin(t * .pi / 2)
                }
                out[c].append(contentsOf: add.dropFirst(overlap))
            }
        }
        return out
    }

    /// Renders one schedule item: a track body with its incoming/outgoing transition halves and any hold fade,
    /// or a moment exactly as cut (pre-roll silence, then each piece verbatim). Overlapping pieces sum to the mix.
    public func renderPiece(_ index: Int, schedule: MixSchedule, package: EncorePackage, cache: AudioCache) throws -> Piece {
        let items = schedule.items
        return try renderPiece(item: items[index], previous: index > 0 ? items[index - 1] : nil,
                               next: index + 1 < items.count ? items[index + 1] : nil,
                               index: index, package: package, cache: cache)
    }

    /// Renders one item given its neighbours. `previous == nil` means no planned incoming transition
    /// (e.g. the target of an emergency skip, whose entry the engine shapes itself).
    public func renderPiece(item: MixSchedule.Item, previous: MixSchedule.Item?, next: MixSchedule.Item?, index: Int,
                            package: EncorePackage, cache: AudioCache) throws -> Piece {
        let manifest = package.manifest
        func audio(_ path: String) throws -> [[Float]] { try cache.audio(package.resolve(path), sampleRate: sampleRate) }

        if let moment = item.momentID.flatMap(manifest.moment(id:)) {
            let length = Int(item.duration * sampleRate)
            var out = [[Float]](repeating: [Float](repeating: 0, count: length), count: 2)
            var cursor = Int(moment.rules.preRollSeconds * sampleRate)
            for piece in moment.audio {
                let source: [[Float]]
                if let file = piece.file { source = try audio(file) }
                else if let id = piece.trackID, let track = manifest.tracks[id] { source = try audio(track.file) }
                else { continue }
                let sliced = AudioIO.slice(source, from: piece.inTime, to: piece.outTime, sampleRate: sampleRate)
                mix(sliced, into: &out, at: cursor, gain: { _ in 1 })
                cursor += sliced[0].count
            }
            return Piece(index: index, item: item, channels: out)
        }

        guard let track = manifest.tracks[item.trackID] else { throw EncoreError.invalidManifest("unknown track \(item.trackID)") }
        let source = try audio(track.file)
        let trackFrom = item.trackFrom
        var region: [[Float]]
        let totalFrames = Int((item.duration * sampleRate).rounded())
        if let stretch = item.stretch, stretch.sourceLength > 0, stretch.outputLength > 0 {
            // Tempo-matched overlap, then the rest of the item at natural tempo.
            let head = AudioIO.slice(source, from: stretch.sourceFrom, to: stretch.sourceFrom + stretch.sourceLength, sampleRate: sampleRate)
            if let moved = try? TimeStretch.stretch(head, rate: stretch.rate, sampleRate: sampleRate) {
                let stretched = Self.fit(moved, to: Int((stretch.outputLength * sampleRate).rounded()))
                var tailItem = item
                tailItem.trackFrom = stretch.sourceFrom + stretch.sourceLength
                tailItem.start = item.start + stretch.outputLength
                tailItem.stretch = nil
                let tail = item.cuts.isEmpty
                    ? AudioIO.slice(source, from: stretch.sourceFrom + stretch.sourceLength, to: trackFrom + item.duration, sampleRate: sampleRate)
                    : Self.splice(source, item: tailItem, sampleRate: sampleRate)
                region = Self.fit(zip(stretched, tail).map { (front: [Float], rest: [Float]) -> [Float] in front + rest }, to: totalFrames)
            } else {
                // Stretching failed: play from the entry point at natural tempo.
                region = AudioIO.slice(source, from: stretch.sourceFrom, to: stretch.sourceFrom + item.duration, sampleRate: sampleRate)
            }
        } else if !item.cuts.isEmpty {
            region = Self.fit(Self.splice(source, item: item, sampleRate: sampleRate), to: totalFrames)
        } else {
            region = AudioIO.slice(source, from: trackFrom, to: trackFrom + item.duration, sampleRate: sampleRate)
        }

        Self.applyMutes(&region, item: item, sampleRate: sampleRate)

        // Incoming side of the transition into this track.
        if !item.standalone, let previous, !previous.standalone, previous.momentID == nil, previous.holdAt == nil, previous.endFadeSeconds == nil,
           let incoming = transition(into: item.trackID, from: previous.trackID, manifest: manifest),
           let prev = manifest.tracks[incoming.from] {
            let frames = Int(Double(incoming.lengthBars) * barSeconds(prev) * sampleRate)
            applyIncoming(&region, transition: incoming, frames: frames)
        }
        // Outgoing side of the transition out of this track.
        if !item.standalone, item.holdAt == nil, item.endFadeSeconds == nil, let next, !next.standalone, next.momentID == nil,
           let outgoing = transition(into: next.trackID, from: item.trackID, manifest: manifest),
           let outTime = track.time(ofBar: outgoing.outBar) {
            let begin = Int(((item.mixTime(ofTrackPosition: outTime) ?? (item.start + outTime - trackFrom)) - item.start) * sampleRate)
            let frames = Int(Double(outgoing.lengthBars) * barSeconds(track) * sampleRate)
            applyOutgoing(&region, transition: outgoing, from: begin, frames: frames, bpm: track.bpm)
        }
        // A hold point fades out the track (the engine waits there).
        if let holdID = item.holdPointID, let hold = manifest.holdPoints.first(where: { $0.id == holdID }) {
            let fader = MicFader(fadeOutSeconds: hold.fadeOutSeconds)
            let begin = max(0, Int((item.duration - hold.fadeOutSeconds) * sampleRate))
            for c in region.indices where begin < region[c].count { fader.applyFadeOut(&region[c], startFrame: begin, sampleRate: sampleRate) }
        }
        // A set that ends with `hold` or `stop` fades its last track out.
        if item.holdPointID == nil, let fade = item.endFadeSeconds, fade > 0 {
            let fader = MicFader(fadeOutSeconds: fade)
            let begin = max(0, Int((item.duration - fade) * sampleRate))
            for c in region.indices where begin < region[c].count { fader.applyFadeOut(&region[c], startFrame: begin, sampleRate: sampleRate) }
        }
        return Piece(index: index, item: item, channels: region)
    }

    // MARK: Transition DSP

    func applyIncoming(_ region: inout [[Float]], transition: Transition, frames: Int) {
        let volume = transition.curve(.volIn) ?? [CurvePoint(0, 0), CurvePoint(1, 1)]
        let lowIn = transition.curve(.lowIn)
        let hpIn = transition.curve(.hpIn)
        for c in region.indices {
            var low = OnePole(cutoff: 180, sampleRate: sampleRate)
            for i in 0..<min(frames, region[c].count) {
                let t = Double(i) / Double(max(frames, 1))
                let x = region[c][i]
                let lowPart = low.process(x)
                let highPart = x - lowPart
                var lowGain = Float(lowIn.map { value(at: t, in: $0) } ?? 1)
                if let hpIn { lowGain *= Float(1 - value(at: t, in: hpIn)) }
                region[c][i] = (lowPart * lowGain + highPart) * equalPower(value(at: t, in: volume))
            }
        }
    }

    func applyOutgoing(_ region: inout [[Float]], transition: Transition, from begin: Int, frames: Int, bpm: Double) {
        let volume = transition.curve(.volOut) ?? [CurvePoint(0, 1), CurvePoint(1, 0)]
        let lowOut = transition.curve(.lowOut)
        let echo = transition.technique == .echoOut
        let delayFrames = Int(60 / bpm * (bpm >= 115 ? 0.5 : 1) * sampleRate)
        let feedback = Float(transition.curve(.echoFeedback)?.first?.v ?? 0.45)
        for c in region.indices {
            guard begin < region[c].count else { continue }
            var low = OnePole(cutoff: 180, sampleRate: sampleRate)
            var lowpass = OnePole(cutoff: 18_000, sampleRate: sampleRate)
            var delay = [Float](repeating: 0, count: max(delayFrames, 1))
            var writeIndex = 0
            for i in max(begin, 0)..<region[c].count {
                let offset = i - begin
                let t = Double(offset) / Double(max(frames, 1))
                let dry = region[c][i]
                let lowPart = low.process(dry)
                let lowGain = Float(lowOut.map { value(at: min(t, 1), in: $0) } ?? 1)
                var sample = (lowPart * lowGain + (dry - lowPart)) * (t < 1 ? equalPower(value(at: t, in: volume)) : 0)
                if echo {
                    // Feed the dry signal into the delay while the transition runs; let the tail ring after.
                    let send = t < 1 ? dry * Float(value(at: t, in: transition.curve(.fxSend) ?? [CurvePoint(0, 0), CurvePoint(1, 1)])) : 0
                    let delayed = delay[writeIndex]
                    delay[writeIndex] = send + delayed * feedback
                    writeIndex = (writeIndex + 1) % delay.count
                    lowpass.cutoffHz(1_200 + 16_000 * max(0, 1 - t), sampleRate: sampleRate)
                    sample += lowpass.process(delayed)
                }
                region[c][i] = sample
            }
        }
    }

    // MARK: Helpers

    private func transition(into to: String, from: String, manifest: Manifest) -> Transition? {
        manifest.transitions.first { $0.from == from && $0.to == to }
    }

    /// Trims or zero-pads every channel to exactly `frames`.
    static func fit(_ channels: [[Float]], to frames: Int) -> [[Float]] {
        let frames = max(frames, 0)
        return channels.map { samples in
            if samples.count >= frames { return Array(samples.prefix(frames)) }
            return samples + [Float](repeating: 0, count: frames - samples.count)
        }
    }

    private func barSeconds(_ track: Track) -> Double { 60 / track.bpm * Double(track.beatgrid.beatsPerBar) }

    /// Piecewise-linear lookup; equal `t` points make instant steps (e.g. a bass swap on the downbeat).
    func value(at t: Double, in points: [CurvePoint]) -> Double {
        guard let first = points.first else { return 1 }
        if t <= first.t { return first.v }
        for (a, b) in zip(points, points.dropFirst()) where t <= b.t {
            if b.t == a.t { return b.v }
            return a.v + (b.v - a.v) * (t - a.t) / (b.t - a.t)
        }
        return points.last!.v
    }

    /// Maps a linear 0–1 fader value to equal-power gain.
    private func equalPower(_ v: Double) -> Float { Float(sin(min(max(v, 0), 1) * .pi / 2)) }

    func mix(_ source: [[Float]], into out: inout [[Float]], at start: Int, gain: (Int) -> Float) {
        for c in out.indices {
            let input = source[min(c, source.count - 1)]
            for i in 0..<input.count where start + i < out[c].count && start + i >= 0 {
                out[c][start + i] += input[i] * gain(i)
            }
        }
    }

    /// Simple look-ahead-free soft limiter: smooth gain reduction above the ceiling, then a hard clamp.
    func limit(_ out: inout [[Float]]) {
        var envelope: Float = 1
        let release: Float = 1 - 1 / Float(sampleRate * 0.15)
        let frames = out.first?.count ?? 0
        for i in 0..<frames {
            let peak = out.indices.reduce(Float(0)) { max($0, abs(out[$1][i])) }
            let target: Float = peak * envelope > ceiling ? ceiling / peak : 1
            envelope = target < envelope ? target : min(1, envelope + (1 - envelope) * (1 - release))
            for c in out.indices { out[c][i] = max(-ceiling, min(ceiling, out[c][i] * envelope)) }
        }
    }
}

/// One-pole low-pass, used for the bass split and the echo tail filter.
struct OnePole {
    private var a: Float
    private var state: Float = 0

    init(cutoff: Double, sampleRate: Double) {
        a = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
    }

    mutating func cutoffHz(_ cutoff: Double, sampleRate: Double) {
        a = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
    }

    mutating func process(_ x: Float) -> Float {
        state += a * (x - state)
        return state
    }
}

/// Decoded track audio, shared between renders: the most recently used files (LRU), up to `capacity` files and
/// `maxBytes` of samples (a 4-minute stereo song is ~85 MB decoded; the MacBook Air party machine has 8 GB).
/// Files at another sample rate (most web MP3s are 48 kHz) are resampled to the engine's rate when loaded.
public final class AudioCache: @unchecked Sendable {
    public static let defaultMaxBytes = 350_000_000

    private let lock = NSLock()
    private var entries: [URL: [[Float]]] = [:]
    private var order: [URL] = []
    private let capacity: Int
    private let maxBytes: Int

    public init(capacity: Int = 8, maxBytes: Int = AudioCache.defaultMaxBytes) {
        self.capacity = capacity
        self.maxBytes = maxBytes
    }

    /// Bytes of decoded audio held now.
    public var bytes: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.values.reduce(0) { $0 + Self.size($1) }
    }

    static func size(_ channels: [[Float]]) -> Int { channels.reduce(0) { $0 + $1.count * MemoryLayout<Float>.size } }

    public func audio(_ url: URL, sampleRate: Double) throws -> [[Float]] {
        lock.lock()
        if let hit = entries[url] {
            order.removeAll { $0 == url }
            order.append(url)
            lock.unlock()
            return hit
        }
        lock.unlock()
        let stereo = try AudioIO.read(url, at: sampleRate)
        lock.lock()
        entries[url] = stereo
        order.append(url)
        var total = entries.values.reduce(0) { $0 + Self.size($1) }
        // Evict the least recently used, but always keep the newest file.
        while order.count > 1, order.count > capacity || total > maxBytes {
            let evicted = order.removeFirst()
            total -= entries[evicted].map(Self.size) ?? 0
            entries[evicted] = nil
        }
        lock.unlock()
        return stereo
    }
}
