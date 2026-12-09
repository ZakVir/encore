import Foundation

/// Plans random emergency skips and checks each plan against the B5 rules.
/// (Audio-level checks — clicks, peaks, loudness — run in the M2 render fuzz test.)
public struct SkipTester: Sendable {
    public struct Result: Sendable {
        public var count: Int
        public var techniques: [Technique: Int]
        public var problems: [String]

        public var text: String {
            var lines = ["Planned \(count) random emergency skips."]
            for (technique, n) in techniques.sorted(by: { $0.value > $1.value }) {
                lines.append("  \(technique.displayName): \(n)")
            }
            if problems.isEmpty {
                lines.append("No problems found.")
            } else {
                lines.append("\(problems.count) problems:")
                lines += problems.prefix(50).enumerated().map { "  \($0.offset + 1). \($0.element)" }
            }
            return lines.joined(separator: "\n")
        }
    }

    public var manifest: Manifest
    /// The package with its audio; needed by `runSetChanges`.
    public var package: EncorePackage?

    public init(manifest: Manifest) {
        self.manifest = manifest
    }

    public init(package: EncorePackage) {
        self.manifest = package.manifest
        self.package = package
    }

    public func run(count: Int, seed: UInt64 = 42) -> Result {
        var generator = SeededGenerator(seed: seed)
        let ids = Array(Set(manifest.playOrder)).sorted()
        var techniques: [Technique: Int] = [:]
        var problems: [String] = []
        guard ids.count > 1 else { return Result(count: 0, techniques: [:], problems: ["The mix needs at least 2 tracks."]) }
        let planner = SkipPlanner()
        for _ in 0..<count {
            let fromID = ids.randomElement(using: &generator)!
            var toID = ids.randomElement(using: &generator)!
            while toID == fromID { toID = ids.randomElement(using: &generator)! }
            let from = manifest.tracks[fromID]!, to = manifest.tracks[toID]!
            let position = Double.random(in: 0..<(from.duration * 0.9), using: &generator)
            let timing = SkipTiming.allCases.randomElement(using: &generator)!
            let label = "\(from.title) @ \(String(format: "%.1f", position))s → \(to.title) (\(timing.rawValue))"
            do {
                let plan = try planner.plan(manifest: manifest, from: fromID, at: position, to: toID, timing: timing)
                techniques[plan.technique, default: 0] += 1
                // Start must be on the outgoing grid, never mid-beat.
                if !from.beatgrid.beats.contains(where: { abs($0 - plan.startTime) < 0.010 }) {
                    problems.append("\(label): start \(plan.startTime)s isn’t on a beat")
                }
                if timing != .nextBeat, !from.beatgrid.downbeats.contains(where: { abs($0 - plan.startTime) < 0.010 }) {
                    problems.append("\(label): start isn’t on a downbeat")
                }
                if plan.startTime < position { problems.append("\(label): starts in the past") }
                // Landing must be on the incoming downbeat.
                if let expected = to.time(ofBar: plan.landing.bar), abs(expected - plan.landing.time) > 0.010 {
                    problems.append("\(label): lands off the downbeat of bar \(plan.landing.bar)")
                }
                if abs(plan.incomingRate - 1) * 100 > SkipPlanner.maxTempoMatchPercent + 0.01 {
                    problems.append("\(label): stretches the incoming track by \(Int(abs(plan.incomingRate - 1) * 100))%")
                }
            } catch SkipPlannerError.pastEnd {
                continue // Planned transition plays instead; not a problem.
            } catch {
                problems.append("\(label): \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
            }
        }
        return Result(count: count, techniques: techniques, problems: problems)
    }
}

// MARK: - Set changes

extension SkipTester {
    /// What `runSetChanges` found.
    public struct SetChangeResult: Sendable {
        public var count: Int
        public var techniques: [Technique: Int]
        /// Changes the planner skipped because the song was ending (the planned transition plays instead).
        public var skipped: Int
        public var clicks = 0
        public var gaps = 0
        public var loud = 0
        public var loudnessJumps = 0
        public var planErrors = 0
        public var maxJump: Float = 0
        public var longestGap: Double = 0
        public var peak: Float = 0
        public var worstLoudnessJump: Double = 0
        public var problems: [String]
        public var note: String?

        public var text: String {
            var lines = ["Rendered \(count) random set changes."]
            if let note { lines.append(note) }
            for (technique, n) in techniques.sorted(by: { $0.value > $1.value }) {
                lines.append("  \(technique.displayName): \(n)")
            }
            if skipped > 0 { lines.append("  (\(skipped) skipped: the song was ending)") }
            lines.append(String(format: "Worst: jump %.3f (limit %.1f), gap %.0f ms (limit %.0f), peak %.3f (limit %.2f), loudness jump %.1f LU (limit %.0f)",
                                maxJump, Double(SetChangeRenderer.Analysis.clickThreshold), longestGap * 1000,
                                SetChangeRenderer.Analysis.gapSeconds * 1000, peak, Double(SetChangeRenderer.Analysis.peakLimit),
                                worstLoudnessJump, SetChangeRenderer.Analysis.loudnessLimit))
            lines.append("Failures: \(planErrors) plan errors, \(clicks) clicks, \(gaps) gaps, \(loud) peaks over limit, \(loudnessJumps) loudness jumps")
            if problems.isEmpty {
                lines.append("No problems found.")
            } else {
                lines.append("\(problems.count) problems:")
                lines += problems.prefix(50).enumerated().map { "  \($0.offset + 1). \($0.element)" }
            }
            return lines.joined(separator: "\n")
        }
    }

    /// Random set changes, rendered offline and analysed: a random current set and a random song in it (tracks only),
    /// a random other set as the target and a random timing. Fails on a plan error, a click (jump > 0.5), a gap
    /// (> 50 ms of silence), a peak over 0.9 or a loudness jump of 2 LU or more once `level_db` is taken out.
    public func runSetChanges(count: Int = 200, seed: UInt64 = 42) -> SetChangeResult {
        var result = SetChangeResult(count: 0, techniques: [:], skipped: 0, problems: [])
        guard let package else {
            result.problems = ["Set changes need the package's audio (create the tester with init(package:))."]
            return result
        }
        let sets = manifest.orderedSets
        guard sets.count > 1 else {
            result.note = "The event has fewer than 2 sets, so there are no set changes to test."
            return result
        }
        var generator = SeededGenerator(seed: seed)
        let planner = SetChangePlanner()
        let renderer = SetChangeRenderer()
        let cache = AudioCache(capacity: 16)
        // One pass of each set, tracks only.
        var passes: [String: [MixSchedule.Item]] = [:]
        for set in sets {
            let items = MixSchedule(manifest: manifest, setID: set.id, chain: false).items
                .filter { $0.momentID == nil && manifest.tracks[$0.trackID] != nil }
            if !items.isEmpty { passes[set.id] = items }
        }
        let sources = sets.filter { passes[$0.id] != nil }
        guard !sources.isEmpty else {
            result.problems = ["No set has a song to change from."]
            return result
        }
        for _ in 0..<count {
            let current = sources.randomElement(using: &generator)!
            let item = passes[current.id]!.randomElement(using: &generator)!
            let position = item.trackFrom + Double.random(in: 0..<(item.duration * 0.9), using: &generator)
            let targets = sets.filter { $0.id != current.id }
            let target = targets.randomElement(using: &generator)!
            let timing = SkipTiming.allCases.randomElement(using: &generator)!
            let title = manifest.tracks[item.trackID]?.title ?? item.trackID
            let label = "\(current.name) @ \(String(format: "%.1f", position))s (\(title)) → \(target.name) (\(timing.rawValue))"
            do {
                let (plan, rendered) = try renderer.renderChange(package: package, outgoing: item, position: position,
                                                                  toSetID: target.id, timing: timing, planner: planner, cache: cache)
                result.count += 1
                result.techniques[plan.technique, default: 0] += 1
                let analysis = SetChangeRenderer.Analysis(rendered)
                result.maxJump = max(result.maxJump, analysis.maxJump)
                result.longestGap = max(result.longestGap, analysis.longestGap)
                result.peak = max(result.peak, analysis.peak)
                result.worstLoudnessJump = max(result.worstLoudnessJump, analysis.loudnessJump)
                let tag = "\(label) [\(plan.technique.rawValue)]"
                if analysis.hasClick { result.clicks += 1; result.problems.append("\(tag): " + String(format: "click, jump %.2f at %.2fs", analysis.maxJump, analysis.maxJumpAt)) }
                if analysis.hasGap { result.gaps += 1; result.problems.append("\(tag): " + String(format: "gap, %.0f ms of silence at %.2fs", analysis.longestGap * 1000, analysis.longestGapAt)) }
                if analysis.peakTooHigh { result.loud += 1; result.problems.append("\(tag): " + String(format: "peak %.3f over %.2f", analysis.peak, SetChangeRenderer.Analysis.peakLimit)) }
                if analysis.loudnessJumps {
                    result.loudnessJumps += 1
                    result.problems.append("\(tag): " + String(format: "loudness jump %.1f LU (expected %+.1f dB)", analysis.loudnessJump, analysis.expectedDifferenceDB))
                }
            } catch SkipPlannerError.pastEnd {
                result.skipped += 1
            } catch let error as SkipPlannerError {
                result.planErrors += 1
                result.problems.append("\(label): plan error: \(error.errorDescription ?? "\(error)")")
            } catch {
                result.planErrors += 1
                result.problems.append("\(label): render error: \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
            }
        }
        return result
    }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
