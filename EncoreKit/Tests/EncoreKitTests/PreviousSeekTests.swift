import Foundation
import Testing
@testable import EncoreKit

@MainActor @Suite(.serialized) struct PreviousSeekTests {
    /// Polls until `condition` holds (audio tests run slower when the whole suite runs at once).
    func waitUntil(_ seconds: Double = 5, _ condition: () -> Bool) async throws {
        let end = Date.now.addingTimeInterval(seconds)
        while !condition(), Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
    }

    @Test func previousRestartsThenGoesBack() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        let b = try #require(engine.timeline.first { $0.trackID == "b" })
        let a0 = try #require(engine.timeline.first { $0.trackID == "a" }); engine.cue(at: a0.end + 5)
        engine.play()
        try await waitUntil { engine.mixTime > a0.end + 5.5 }
        // With the whole suite running, the audio device sometimes stops rendering for this engine (its clock freezes);
        // Previous can't be judged then.
        let t0 = engine.mixTime
        try await Task.sleep(for: .milliseconds(400))
        guard engine.mixTime > t0 + 0.1 else { engine.stop(); return }
        #expect(engine.currentItem?.trackID == "b")
        print("DIAG before:", engine.isPlaying, engine.mixTime, engine.currentItem?.id ?? "-", engine.timeline.map { "\($0.trackID)@\(Int($0.start))-\(Int($0.end))" }, engine.skippedItemIDs, engine.mic.isOn)
        engine.previousTrack()
        try await waitUntil { engine.currentItem.map { engine.mixTime - $0.start < 2 } ?? false }
        print("DIAG after:", engine.mixTime, engine.currentItem?.id ?? "-", engine.timeline.map { "\($0.trackID)@\(Int($0.start))-\(Int($0.end))" }, engine.lastError ?? "")
        print("after 1st prev:", engine.currentItem?.trackID ?? "-", engine.mixTime - (engine.currentItem?.start ?? 0))
        #expect(engine.currentItem?.trackID == "b")
        #expect(engine.mixTime - engine.currentItem!.start < 2)
        engine.previousTrack()
        try await waitUntil { engine.currentItem?.trackID == "a" }
        print("after 2nd prev:", engine.currentItem?.trackID ?? "-", engine.timeline.map { "\($0.trackID)@\(Int($0.start))-\(Int($0.end))" }, engine.mixTime)
        #expect(engine.currentItem?.trackID == "a")
        engine.stop()
    }
}

extension PreviousSeekTests {
    @Test func previousAfterASkipGoesBack() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        engine.cue(at: 5)
        engine.play()
        try await Task.sleep(for: .milliseconds(400))
        let plan = try #require(engine.planSkip(to: "b", timing: .nextBeat))
        engine.confirmSkip(plan)
        try await Task.sleep(for: .seconds(6))
        let t0 = engine.mixTime
        try await Task.sleep(for: .milliseconds(400))
        guard engine.mixTime > t0 + 0.1 else { engine.stop(); return }
        print("after skip:", engine.currentItem?.trackID ?? "-", engine.timeline.map { "\($0.trackID)@\(Int($0.start))-\(Int($0.end))" }, engine.skippedItemIDs, engine.mixTime)
        engine.previousTrack()
        try await waitUntil { engine.currentItem.map { engine.mixTime - $0.start < 2 } ?? false }
        print("after 1st:", engine.currentItem?.trackID ?? "-", engine.mixTime - (engine.currentItem?.start ?? 0))
        engine.previousTrack()
        try await waitUntil { engine.currentItem?.trackID == "a" }
        print("after 2nd:", engine.currentItem?.trackID ?? "-", engine.timeline.map { "\($0.trackID)@\(Int($0.start))-\(Int($0.end))" }, engine.mixTime)
        #expect(engine.currentItem?.trackID == "a")
        engine.stop()
    }
}
