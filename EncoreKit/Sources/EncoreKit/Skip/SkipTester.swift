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

    public init(manifest: Manifest) {
        self.manifest = manifest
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
