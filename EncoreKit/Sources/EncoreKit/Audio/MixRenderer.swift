import Foundation

/// Offline renderer (M2, first version): builds the main path of a mix from tracks + manifest curves.
///
/// Implemented: sample-accurate placement on downbeats, volume automation, the bass swap
/// (low-band split with a one-pole crossover), high-pass on the incoming track, echo out
/// (BPM-synced feedback delay with a low-pass), moments played exactly as cut, a −1 dBFS peak limiter.
/// Not yet: high-quality time-stretch (tracks play at natural tempo; tempo plans are ignored) —
/// see docs/apple/DEVIATIONS.md.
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

    /// Renders the whole main path (blocks in order, moments exactly as cut).
    public func renderMix(package: EncorePackage) throws -> Output {
        let manifest = package.manifest
        let schedule = MixSchedule(manifest: manifest)
        let total = Int((schedule.totalDuration + 2) * sampleRate)
        var out = [[Float]](repeating: [Float](repeating: 0, count: total), count: 2)
        var cache: [String: [[Float]]] = [:]
        func audio(_ path: String) throws -> [[Float]] {
            if let hit = cache[path] { return hit }
            let (channels, rate) = try AudioIO.read(package.resolve(path))
            precondition(abs(rate - sampleRate) < 1, "resampling isn’t supported yet")
            let stereo = channels.count == 1 ? [channels[0], channels[0]] : channels
            cache[path] = stereo
            return stereo
        }

        for (index, item) in schedule.items.enumerated() {
            let startFrame = Int(item.start * sampleRate)
            guard let block = manifest.timeline.first(where: { $0.id == item.blockID }) else { continue }
            if block.kind == .moment, let moment = block.momentID.flatMap(manifest.moment(id:)) {
                // Exactly as cut: pre-roll silence, then each piece verbatim.
                var cursor = startFrame + Int(moment.rules.preRollSeconds * sampleRate)
                for piece in moment.audio {
                    let source: [[Float]]
                    if let file = piece.file { source = try audio(file) }
                    else if let id = piece.trackID, let track = manifest.tracks[id] { source = try audio(track.file) }
                    else { continue }
                    let sliced = AudioIO.slice(source, from: piece.inTime, to: piece.outTime, sampleRate: sampleRate)
                    mix(sliced, into: &out, at: cursor, gain: { _ in 1 })
                    cursor += sliced[0].count
                }
                continue
            }
            guard let track = manifest.tracks[item.trackID] else { continue }
            let source = try audio(track.file)
            let trackFrom = item.start == 0 && index == 0 ? 0 : trackStart(for: item, index: index, schedule: schedule, manifest: manifest)
            let length = Int((item.end - item.start) * sampleRate)
            var region = AudioIO.slice(source, from: trackFrom, to: trackFrom + Double(length) / sampleRate, sampleRate: sampleRate)

            // Incoming side of the transition into this track.
            if index > 0, let incoming = transition(into: item.trackID, from: schedule.items[index - 1].trackID, manifest: manifest),
               let prev = manifest.tracks[incoming.from] {
                let frames = Int(Double(incoming.lengthBars) * barSeconds(prev) * sampleRate)
                applyIncoming(&region, transition: incoming, frames: frames)
            }
            // Outgoing side of the transition out of this track.
            if index + 1 < schedule.items.count,
               let outgoing = transition(into: schedule.items[index + 1].trackID, from: item.trackID, manifest: manifest),
               let outTime = track.time(ofBar: outgoing.outBar) {
                let begin = Int((outTime - trackFrom) * sampleRate)
                let frames = Int(Double(outgoing.lengthBars) * barSeconds(track) * sampleRate)
                applyOutgoing(&region, transition: outgoing, from: begin, frames: frames, bpm: track.bpm)
            }
            // A hold point fades out the outgoing track (the app pauses there).
            if let hold = manifest.holdPoints.first(where: { $0.afterTrackID == track.id }), let bar = hold.atBar,
               let holdTime = track.time(ofBar: bar) {
                let fader = MicFader(fadeOutSeconds: hold.fadeOutSeconds)
                let begin = Int((holdTime - trackFrom) * sampleRate)
                for c in region.indices where begin < region[c].count { fader.applyFadeOut(&region[c], startFrame: max(begin, 0), sampleRate: sampleRate) }
            }
            mix(region, into: &out, at: startFrame, gain: { _ in 1 })
        }
        limit(&out)
        return Output(channels: out, sampleRate: sampleRate)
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

    private func trackStart(for item: MixSchedule.Item, index: Int, schedule: MixSchedule, manifest: Manifest) -> Double {
        guard index > 0, let transition = transition(into: item.trackID, from: schedule.items[index - 1].trackID, manifest: manifest),
              let track = manifest.tracks[item.trackID] else {
            return manifest.timeline.flatMap(\.entries).first { $0.trackID == item.trackID }?.playFrom ?? 0
        }
        return track.time(ofBar: transition.inBar) ?? 0
    }

    private func transition(into to: String, from: String, manifest: Manifest) -> Transition? {
        manifest.transitions.first { $0.from == from && $0.to == to }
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

    private func mix(_ source: [[Float]], into out: inout [[Float]], at start: Int, gain: (Int) -> Float) {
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
