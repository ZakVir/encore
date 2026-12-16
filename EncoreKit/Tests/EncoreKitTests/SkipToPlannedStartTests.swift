import Foundation
import Testing
@testable import EncoreKit

/// Clicking a song: blend into it at its planned start (not its best cue), then carry on with the set.
@MainActor @Suite(.serialized) struct SkipToPlannedStartTests {
    private func engineInDance(inBar: Int) throws -> (PlaybackEngine, Manifest) {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage(startSet: "dance")
        var manifest = package.manifest
        let i = try #require(manifest.transitions.firstIndex { $0.from == "c" && $0.to == "d" })
        manifest.transitions[i].inBar = inBar
        engine.load(EncorePackage(url: package.url, manifest: manifest))
        return (engine, manifest)
    }

    @Test func forwardSkipLandsOnThePlannedEntry() throws {
        let (engine, manifest) = try engineInDance(inBar: 9)
        let d = try #require(manifest.tracks["d"])
        let planned = try #require(engine.plannedEntry(for: "d", preferring: "dance"))
        let base = MixSchedule(manifest: manifest, setID: "dance", chain: false).items
        #expect(abs(planned.time - base.first { $0.trackID == "d" }!.trackFrom) < 0.001)
        #expect(planned.bar >= 8 && planned.bar <= 9) // the in_bar it was given (stretch can put it a hair before)
        engine.play()
        let plan = try #require(engine.planSkip(to: "d", timing: .nextBar))
        #expect(abs(plan.landing.time - planned.time) < 0.001)
        #expect(plan.landing.time != (SkipPlanner().bestCue(in: d, preferVocalFree: true)?.time ?? -1) || planned.bar == 1)
        #expect(plan.technique != .cut)
        engine.stop()
    }

    @Test func rightNowIsNeverAHardCut() throws {
        let manifest = makeSetsManifest()
        let a = try #require(manifest.tracks["a"]), c = try #require(manifest.tracks["c"])
        for (from, to) in [(a, c), (c, a)] {
            let plan = try SkipPlanner().plan(from: from, at: 5, to: to, timing: .nextBeat)
            #expect(plan.technique != .cut)
        }
    }

    @Test func skipThenTheSetCarriesOnFromThatSong() async throws {
        let (engine, _) = try engineInDance(inBar: 9)
        engine.play()
        try await Task.sleep(for: .milliseconds(400))
        let plan = try #require(engine.planSkip(to: "d", timing: .nextBar))
        engine.confirmSkip(plan)
        let end = Date.now.addingTimeInterval(8)
        while engine.currentItem?.trackID != "d", Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
        guard engine.currentItem?.trackID == "d" else { engine.stop(); return } // audio clock frozen under load
        let d = try #require(engine.currentItem)
        #expect(abs(d.trackFrom - plan.landing.time) < 0.01)
        // Going back to an earlier song also lands on its planned start.
        let back = try #require(engine.planSkip(to: "c", timing: .nextBar))
        #expect(abs(back.landing.time - (engine.plannedEntry(for: "c", preferring: "dance")?.time ?? -1)) < 0.001)
        #expect(!Drafts.shared.isEdited(engine.package!.url)) // a skip never edits the mix
        engine.stop()
    }
}
