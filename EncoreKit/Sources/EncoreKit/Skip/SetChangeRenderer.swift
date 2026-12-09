import Foundation

/// Offline renderer for one set change (no AVAudioEngine): the outgoing song faded exactly the way
/// `PlaybackEngine.commitSkip` fades it, the target set's first song entering the way `shapeEntry` shapes it,
/// the set level ramp (`SetGain`) applied sample by sample, and a −1 dBFS peak limiter on top.
/// Used by `encore skiptest --sets` and `encore setrender`, and by tests.
///
/// Simplifications: the outgoing song is rendered on its own (no planned neighbours), an echo out's wet/dry mix
/// ramps in over 30 ms instead of switching instantly, and the instrumental-stem switch is not modelled.
public struct SetChangeRenderer: Sendable {
    public var sampleRate: Double = 44_100
    /// −1 dBFS.
    public var ceiling: Float = 0.891
    /// Seconds rendered before the change starts.
    public var preSeconds: Double = 4
    /// Seconds rendered after the incoming song lands.
    public var postSeconds: Double = 8

    static let attackSeconds = 0.002
    static let releaseSeconds = 0.15

    public init() {}

    // MARK: Result

    public struct Result: Sendable {
        public var channels: [[Float]]
        public var sampleRate: Double
        /// Seconds into the buffer where the change starts (the outgoing song begins to fade).
        public var changeStart: Double
        /// Seconds into the buffer where the incoming song starts.
        public var incomingAt: Double
        /// Seconds into the buffer where the outgoing song is gone.
        public var outgoingEnd: Double
        /// Seconds into the buffer after which no side should be audible any more (end of the incoming audio).
        public var audibleEnd: Double
        /// Silence that is intended (a moment's pre-roll), excluded from gap checks.
        public var designedSilence: ClosedRange<Double>?
        public var technique: Technique
        public var fromSetID: String
        public var toSetID: String
        public var fromTrackID: String
        public var toTrackID: String
        public var fromLevelDB: Double
        public var toLevelDB: Double
        /// Lowest and highest set level applied while rendering (dB).
        public var minLevelDB: Double
        public var maxLevelDB: Double
        /// Mix time of the change start on the outgoing set's clock.
        public var changeMixTime: Double
        /// Per sample: the largest step the unprocessed sources (at unity gain, lined up as rendered) take there.
        /// A step in `channels` well beyond it was made by the change itself: a click.
        public var sourceJump: [Float] = []

        public var duration: Double { Double(channels.first?.count ?? 0) / sampleRate }
        public var peak: Float { channels.reduce(Float(0)) { max($0, $1.reduce(Float(0)) { max($0, abs($1)) }) } }
    }

    // MARK: Technique shape (mirrors commitSkip)

    struct Shape {
        var fadeLength: Double
        var incomingOffset: Double
        var fadeIn: Double

        init(plan: SkipPlan, bpm: Double, bar: Double) {
            let length = plan.lengthBars * bar
            fadeLength = 60 / bpm
            incomingOffset = 0
            fadeIn = 0.005
            switch plan.technique {
            case .quickBlend: fadeLength = length; fadeIn = length / 2
            case .filterSweep: fadeLength = length; incomingOffset = length
            case .echoOut, .backspin, .brake: fadeLength = length + bar; incomingOffset = length
            case .fade: fadeLength = length > 0 ? length : 2; incomingOffset = fadeLength
            default: break // cut: one beat
            }
        }
    }

    // MARK: Rendering

    /// Plans the change with `SetChangePlanner`, then renders it. `position` is a time in the outgoing song (seconds).
    public func renderChange(package: EncorePackage, outgoing item: MixSchedule.Item, position: Double, toSetID: String,
                             timing: SkipTiming? = nil, planner: SetChangePlanner = SetChangePlanner(),
                             cache: AudioCache = AudioCache(capacity: 8)) throws -> (plan: SkipPlan, result: Result) {
        let plan = try planner.plan(manifest: package.manifest, from: item.trackID, at: position, toSet: toSetID, timing: timing)
        let mixTime = item.start + (plan.startTime - item.trackFrom)
        let result = try render(package: package, outgoing: item, mixTime: mixTime, plan: plan, toSetID: toSetID, cache: cache)
        return (plan, result)
    }

    /// Renders `plan` (made for `item`'s song) as the night moves from `item.setID` to `toSetID`.
    /// `mixTime` is where the change starts on the outgoing clock (only used for moments and for the result).
    public func render(package: EncorePackage, outgoing item: MixSchedule.Item, mixTime: Double, plan: SkipPlan,
                       toSetID: String, cache: AudioCache = AudioCache(capacity: 8)) throws -> Result {
        let manifest = package.manifest
        guard let target = SetChangePlanner.firstItem(of: toSetID, in: manifest) else {
            throw EncoreError.invalidManifest("unknown set \(toSetID)")
        }
        let rate = sampleRate
        let renderer = pieceRenderer()
        let fromTrack = manifest.tracks[plan.fromTrackID]
        let fromBPM = fromTrack?.bpm ?? 120
        let bar = 60 / fromBPM * Double(fromTrack?.beatgrid.beatsPerBar ?? 4)
        let shape = Shape(plan: plan, bpm: fromBPM, bar: bar)

        // Outgoing: the item rendered alone (no planned neighbours, no stretch).
        var raw = item
        raw.stretch = nil
        let outgoing = try renderer.renderPiece(item: raw, previous: nil, next: nil, index: 0, package: package, cache: cache)
        let outgoingSeconds = Double(outgoing.channels.first?.count ?? 0) / rate
        let regionStart = item.momentID == nil ? plan.startTime - item.trackFrom : mixTime - item.start
        let offset = max(0, regionStart)
        let pre = min(preSeconds, offset)

        // Incoming: the target set's first song from the landing cue (or a moment from its start).
        var incoming = target
        incoming.stretch = nil
        incoming.holdAt = nil
        incoming.start = 0
        if target.momentID == nil {
            incoming.end = max(target.duration - (plan.landing.time - target.trackFrom), 1)
            incoming.trackFrom = plan.landing.time
        } else {
            incoming.end = target.duration
        }
        let entering = try renderer.renderPiece(item: incoming, previous: nil, next: nil, index: 0, package: package, cache: cache)

        let totalSeconds = pre + max(shape.incomingOffset + postSeconds, shape.fadeLength + 2)
        let total = max(1, Int((totalSeconds * rate).rounded()))
        let startIndex = Int((pre * rate).rounded())
        let base = Int(((offset - pre) * rate).rounded())
        var out = [[Float]](repeating: [Float](repeating: 0, count: total), count: 2)
        var sourceJump = [Float](repeating: 0, count: total)

        // Outgoing fade (equal-power cos over fadeLength, as the deck ramp does) with the echo ahead of the fade.
        let echo = plan.technique == .echoOut
        let delayFrames = max(1, Int(60 / fromBPM * (plan.echoBeats ?? 0.5) * rate))
        let feedback = Float(plan.echoFeedback ?? 0.45)
        let fadeFrames = max(1, Int(shape.fadeLength * rate))
        let rampFrames = max(1, Int(0.03 * rate))
        for c in 0..<2 {
            let source = outgoing.channels[min(c, outgoing.channels.count - 1)]
            var ring = [Float](repeating: 0, count: delayFrames)
            var write = 0
            var lowpass = OnePole(cutoff: 3_000, sampleRate: rate)
            var lastDelayed: Float = 0
            for i in 0..<total {
                let index = base + i
                let dry: Float = index >= 0 && index < source.count ? source[index] : 0
                let previousDry: Float = index - 1 >= 0 && index - 1 < source.count ? source[index - 1] : 0
                sourceJump[i] = max(sourceJump[i], abs(dry - previousDry))
                guard i >= startIndex else { out[c][i] = dry; continue }
                let k = i - startIndex
                var sample = dry
                if echo {
                    let delayed = lowpass.process(ring[write])
                    sourceJump[i] = max(sourceJump[i], abs(dry - previousDry) + abs(delayed - (k > 0 ? lastDelayed : 0)))
                    lastDelayed = delayed
                    ring[write] = dry + feedback * delayed
                    write = (write + 1) % delayFrames
                    let wet = 0.5 * Float(min(1, Double(k) / Double(rampFrames)))
                    sample = dry * (1 - wet) + delayed * wet
                }
                let gain: Float = k < fadeFrames ? Float(cos(Double(k) / Double(fadeFrames) * .pi / 2)) : 0
                out[c][i] = sample * gain
            }
        }

        // Incoming entry: sin fade-in like shapeEntry. If the outgoing song stops sounding first (it was fading for a
        // hold point or a set end), the incoming comes in as it goes, as the engine does: never silence.
        let outgoingAudible = pre + max(outgoingSeconds - offset, 0)
        let plannedIn = pre + shape.incomingOffset
        let incomingIndex = Int((min(plannedIn, max(pre, outgoingAudible - 0.05)) * rate).rounded())
        let fadeInFrames = max(1, Int(max(shape.fadeIn, 0.005) * rate))
        for c in 0..<2 {
            let source = entering.channels[min(c, entering.channels.count - 1)]
            for i in 0..<source.count where incomingIndex + i < total {
                let gain: Float = i < fadeInFrames ? Float(sin(Double(i) / Double(fadeInFrames) * .pi / 2)) : 1
                out[c][incomingIndex + i] += source[i] * gain
                let step = abs(source[i] - (i > 0 ? source[i - 1] : 0))
                sourceJump[incomingIndex + i] += c == 0 ? step : 0
                if c == 1 { sourceJump[incomingIndex + i] = max(sourceJump[incomingIndex + i], step) }
            }
        }
        let incomingAt = Double(incomingIndex) / rate
        let enteringSeconds = Double(entering.channels.first?.count ?? 0) / rate

        // Set level: outgoing item until its fade ends, incoming from where it lands.
        let levels = Dictionary(manifest.sets.map { ($0.id, $0.levelDB) }, uniquingKeysWith: { a, _ in a })
        let fadeEnd = pre + shape.fadeLength
        let outgoingEnd = pre + min(shape.fadeLength, max(outgoingSeconds - offset, 0))
        let outItem = MixSchedule.Item(trackID: item.trackID, blockID: item.blockID, start: -1_000_000, end: outgoingEnd,
                                       trackFrom: 0, setID: item.setID)
        let inItem = MixSchedule.Item(trackID: target.trackID, blockID: target.blockID, momentID: target.momentID,
                                      start: incomingAt, end: incomingAt + enteringSeconds, trackFrom: 0, setID: toSetID)
        let range = applyLevel(&out, items: [outItem, inItem], levels: levels, startDB: levels[item.setID] ?? 0)
        limit(&out)

        var designed: ClosedRange<Double>?
        if let moment = target.momentID.flatMap(manifest.moment(id:)), moment.rules.preRollSeconds > 0 {
            let low = fadeEnd, high = incomingAt + moment.rules.preRollSeconds
            if high > low { designed = low...high }
        }
        return Result(channels: out, sampleRate: rate, changeStart: pre, incomingAt: incomingAt, outgoingEnd: fadeEnd,
                      audibleEnd: min(totalSeconds, incomingAt + enteringSeconds), designedSilence: designed,
                      technique: plan.technique, fromSetID: item.setID, toSetID: toSetID, fromTrackID: plan.fromTrackID,
                      toTrackID: plan.toTrackID, fromLevelDB: levels[item.setID] ?? 0, toLevelDB: levels[toSetID] ?? 0,
                      minLevelDB: range.min, maxLevelDB: range.max, changeMixTime: mixTime, sourceJump: sourceJump)
    }

    /// Renders a planned boundary of a schedule (a loop wrap, or the hand-off between two sets) the way the
    /// engine plays it: every piece with its neighbours' transition halves, summed, level ramp, limiter.
    /// `boundary` is the index of the first item of the new pass or set.
    public func renderBoundary(package: EncorePackage, items: [MixSchedule.Item], boundary: Int, technique: Technique = .blend,
                               cache: AudioCache = AudioCache(capacity: 8)) throws -> Result {
        guard items.indices.contains(boundary), boundary > 0 else { throw EncoreError.invalidManifest("no boundary at \(boundary)") }
        let manifest = package.manifest
        let rate = sampleRate
        let renderer = pieceRenderer()
        let incoming = items[boundary], outgoing = items[boundary - 1]
        let begin = max(incoming.start - preSeconds, outgoing.start)
        let finish = max(incoming.start, outgoing.end) + postSeconds
        let included = items.indices.filter { items[$0].end > begin && items[$0].start < finish }
        let total = max(1, Int(((finish - begin) * rate).rounded()))
        var out = [[Float]](repeating: [Float](repeating: 0, count: total), count: 2)
        var sourceJump = [Float](repeating: 0, count: total)
        for index in included {
            let piece = try renderer.renderPiece(item: items[index], previous: index > 0 ? items[index - 1] : nil,
                                                 next: index + 1 < items.count ? items[index + 1] : nil,
                                                 index: index, package: package, cache: cache)
            let at = Int(((items[index].start - begin) * rate).rounded())
            renderer.mix(piece.channels, into: &out, at: at, gain: { _ in 1 })
            for channel in piece.channels {
                for i in channel.indices where at + i >= 0 && at + i < total {
                    sourceJump[at + i] += abs(channel[i] - (i > 0 ? channel[i - 1] : 0)) / Float(piece.channels.count) * 2
                }
            }
        }
        let levels = Dictionary(manifest.sets.map { ($0.id, $0.levelDB) }, uniquingKeysWith: { a, _ in a })
        let local = included.map { items[$0].shifted(by: -begin) }
        let range = applyLevel(&out, items: local, levels: levels, startDB: local.first.map { levels[$0.setID] ?? 0 } ?? 0)
        limit(&out)
        let lastEnd = included.map { items[$0].end }.max() ?? finish
        var designed: ClosedRange<Double>?
        if let moment = incoming.momentID.flatMap(manifest.moment(id:)), moment.rules.preRollSeconds > 0 {
            let low = outgoing.end - begin, high = incoming.start - begin + moment.rules.preRollSeconds
            if high > low { designed = low...high }
        }
        return Result(channels: out, sampleRate: rate, changeStart: incoming.start - begin, incomingAt: incoming.start - begin,
                      outgoingEnd: outgoing.end - begin, audibleEnd: min(finish, lastEnd) - begin, designedSilence: designed,
                      technique: technique, fromSetID: outgoing.setID, toSetID: incoming.setID, fromTrackID: outgoing.trackID,
                      toTrackID: incoming.trackID, fromLevelDB: levels[outgoing.setID] ?? 0, toLevelDB: levels[incoming.setID] ?? 0,
                      minLevelDB: range.min, maxLevelDB: range.max, changeMixTime: incoming.start, sourceJump: sourceJump)
    }

    // MARK: DSP

    private func pieceRenderer() -> MixRenderer {
        var renderer = MixRenderer()
        renderer.sampleRate = sampleRate
        return renderer
    }

    /// Applies `SetGain.targetDB` (re-evaluated every 32 samples) through `SetGain.step` at the sample rate.
    private func applyLevel(_ out: inout [[Float]], items: [MixSchedule.Item], levels: [String: Double],
                            startDB: Double) -> (min: Double, max: Double) {
        let frames = out.first?.count ?? 0
        let dt = 1 / sampleRate
        var level = startDB
        var target = startDB
        var gain = SetGain.linear(level)
        var low = level, high = level
        for i in 0..<frames {
            if i % 32 == 0 { target = SetGain.targetDB(at: Double(i) * dt, items: items, levels: levels) }
            let next = SetGain.step(from: level, to: target, dt: dt)
            if next != level {
                level = next
                gain = SetGain.linear(level)
                low = min(low, level)
                high = max(high, level)
            }
            for c in out.indices { out[c][i] *= gain }
        }
        return (low, high)
    }

    /// Peak limiter at the ceiling: a 2 ms look-ahead attack ramp (gain only falls at 1/attack per sample, so the
    /// reduction is in place before a peak arrives) and a 150 ms release.
    func limit(_ out: inout [[Float]]) {
        let frames = out.first?.count ?? 0
        guard frames > 0 else { return }
        var need = [Float](repeating: 1, count: frames)
        for i in 0..<frames {
            var peak: Float = 0
            for c in out.indices { peak = max(peak, abs(out[c][i])) }
            if peak > ceiling { need[i] = ceiling / peak }
        }
        let slope = 1 / Float(max(1, Int(Self.attackSeconds * sampleRate)))
        var i = frames - 2
        while i >= 0 {
            need[i] = min(need[i], need[i + 1] + slope)
            i -= 1
        }
        let release = 1 / Float(Self.releaseSeconds * sampleRate)
        var envelope: Float = 1
        for n in 0..<frames {
            envelope = min(need[n], envelope + (1 - envelope) * release)
            for c in out.indices { out[c][n] = max(-ceiling, min(ceiling, out[c][n] * envelope)) }
        }
    }

    // MARK: WAV

    /// 16-bit PCM WAV file contents (interleaved, little-endian).
    public static func wavData(_ channels: [[Float]], sampleRate: Double) -> Data {
        let count = channels.count
        let frames = channels.first?.count ?? 0
        let dataBytes = frames * count * 2
        var data = Data()
        data.reserveCapacity(44 + dataBytes)
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8))
        append32(UInt32(36 + dataBytes))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append32(16)
        append16(1)
        append16(UInt16(count))
        append32(UInt32(sampleRate))
        append32(UInt32(sampleRate) * UInt32(count) * 2)
        append16(UInt16(count * 2))
        append16(16)
        data.append(contentsOf: Array("data".utf8))
        append32(UInt32(dataBytes))
        var samples = [Int16](repeating: 0, count: frames * count)
        for frame in 0..<frames {
            for c in 0..<count {
                let scaled = (channels[c][frame] * 32_767).rounded()
                samples[frame * count + c] = Int16(max(-32_768, min(32_767, scaled))).littleEndian
            }
        }
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }

    // MARK: Analysis

    /// Click, gap, peak and loudness checks on a rendered change.
    public struct Analysis: Sendable {
        /// A click: a step this much larger than the sources themselves take at that sample (a drum hit is not a click;
        /// a splice or an abrupt gain change is).
        public static let clickThreshold: Float = 0.1
        /// Silence longer than this (seconds) inside the audible region is a gap.
        public static let gapSeconds = 0.05
        public static let silenceLevel: Float = 1e-4
        /// −1 dBFS is 0.891; a little headroom for rounding.
        public static let peakLimit: Float = 0.9
        public static let loudnessLimit = 2.0

        /// Largest sample-to-sample step beyond what the sources take there, on any channel, and where (seconds).
        public var maxJump: Float
        public var maxJumpAt: Double
        /// Longest run of near-silence inside the region where either side should sound (seconds), and where it starts.
        public var longestGap: Double
        public var longestGapAt: Double
        /// Largest absolute sample.
        public var peak: Float
        /// Median 400 ms RMS (dB) just before the change and after it has settled; nil if too short to measure.
        public var loudnessBeforeDB: Double?
        public var loudnessAfterDB: Double?
        /// `level_db(target) − level_db(source)`: the loudness change that is intended.
        public var expectedDifferenceDB: Double
        /// |after − before − expected| in dB.
        public var loudnessJump: Double

        public var hasClick: Bool { maxJump > Self.clickThreshold }
        public var hasGap: Bool { longestGap > Self.gapSeconds }
        public var peakTooHigh: Bool { peak > Self.peakLimit }
        public var loudnessJumps: Bool { loudnessJump >= Self.loudnessLimit }

        /// One line per problem; empty when the change is clean.
        public var failures: [String] {
            var found: [String] = []
            if hasClick { found.append(String(format: "click: jump %.2f at %.2fs", maxJump, maxJumpAt)) }
            if hasGap { found.append(String(format: "gap: %.0f ms of silence at %.2fs", longestGap * 1000, longestGapAt)) }
            if peakTooHigh { found.append(String(format: "peak %.3f over %.2f", peak, Self.peakLimit)) }
            if loudnessJumps { found.append(String(format: "loudness jump %.1f LU (expected change %.1f dB)", loudnessJump, expectedDifferenceDB)) }
            return found
        }

        public var summary: String {
            let before = loudnessBeforeDB.map { String(format: "%.1f", $0) } ?? "n/a"
            let after = loudnessAfterDB.map { String(format: "%.1f", $0) } ?? "n/a"
            return String(format: "max jump %.3f, longest gap %.0f ms, peak %.3f, loudness %@ → %@ dB (expected %+.1f), jump %.1f LU",
                          maxJump, longestGap * 1000, peak, before, after, expectedDifferenceDB, loudnessJump)
        }

        public init(_ result: Result) {
            let rate = result.sampleRate
            let channels = result.channels
            let frames = channels.first?.count ?? 0

            var jump: Float = 0
            var jumpIndex = 0
            var peak: Float = 0
            for channel in channels {
                guard !channel.isEmpty else { continue }
                peak = max(peak, abs(channel[0]))
                for i in 1..<max(channel.count, 1) {
                    peak = max(peak, abs(channel[i]))
                    let allowed = i < result.sourceJump.count ? result.sourceJump[i] : 0
                    let step = abs(channel[i] - channel[i - 1]) - allowed
                    if step > jump { jump = step; jumpIndex = i }
                }
            }
            maxJump = jump
            maxJumpAt = Double(jumpIndex) / rate
            self.peak = peak

            // Gaps: both channels near zero, inside the audible region and outside any intended silence.
            let audibleEnd = min(frames, Int(result.audibleEnd * rate))
            let designedLow = result.designedSilence.map { Int($0.lowerBound * rate) } ?? Int.max
            let designedHigh = result.designedSilence.map { Int($0.upperBound * rate) } ?? Int.min
            var run = 0, longest = 0, longestStart = 0
            for i in 0..<max(audibleEnd, 0) {
                var quiet = i < designedLow || i > designedHigh
                if quiet { for channel in channels where abs(channel[i]) >= Self.silenceLevel { quiet = false; break } }
                if quiet {
                    run += 1
                    if run > longest { longest = run; longestStart = i - run + 1 }
                } else {
                    run = 0
                }
            }
            longestGap = Double(longest) / rate
            longestGapAt = Double(longestStart) / rate

            // Loudness: median of 400 ms RMS windows (100 ms hop), 2 s before the change and 2 s after it settles.
            var cumulative = [Double](repeating: 0, count: frames + 1)
            for i in 0..<frames {
                var power = 0.0
                for channel in channels { power += Double(channel[i]) * Double(channel[i]) }
                cumulative[i + 1] = cumulative[i] + power / Double(max(channels.count, 1))
            }
            func median(from: Double, to: Double) -> Double? {
                let window = Int(0.4 * rate), hop = max(1, Int(0.1 * rate))
                let low = max(0, Int(from * rate)), high = min(frames, Int(to * rate))
                guard high - low >= window else { return nil }
                var values: [Double] = []
                var start = low
                while start + window <= high {
                    let mean = (cumulative[start + window] - cumulative[start]) / Double(window)
                    values.append(10 * log10(max(mean, 1e-10)))
                    start += hop
                }
                values.sort()
                return values[values.count / 2]
            }
            let expected = result.toLevelDB - result.fromLevelDB
            expectedDifferenceDB = expected
            let settle = abs(expected) / SetGain.maxDBPerSecond + 0.2
            let afterStart = max(result.incomingAt, result.outgoingEnd) + settle
            let before = median(from: result.changeStart - 2, to: result.changeStart)
            let after = median(from: afterStart, to: afterStart + 2)
            loudnessBeforeDB = before
            loudnessAfterDB = after
            if let before, let after {
                loudnessJump = abs(after - before - expected)
            } else {
                loudnessJump = 0
            }
        }
    }
}
