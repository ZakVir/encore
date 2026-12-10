import Foundation
import Testing
@testable import EncoreKit

@MainActor @Suite(.serialized) struct PreviousSeekTests {
    @Test func previousRestartsThenGoesBack() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        let b = try #require(engine.timeline.first { $0.trackID == "b" })
        let a0 = try #require(engine.timeline.first { $0.trackID == "a" }); engine.cue(at: a0.end + 5)
        engine.play()
        try await Task.sleep(for: .milliseconds(600))
        #expect(engine.currentItem?.trackID == "b")
        engine.previousTrack()
        try await Task.sleep(for: .milliseconds(600))
        print("after 1st prev:", engine.currentItem?.trackID ?? "-", engine.mixTime - (engine.currentItem?.start ?? 0))
        #expect(engine.currentItem?.trackID == "b")
        #expect(engine.mixTime - engine.currentItem!.start < 2)
        engine.previousTrack()
        try await Task.sleep(for: .milliseconds(600))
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
        print("after skip:", engine.currentItem?.trackID ?? "-", engine.timeline.map { "\($0.trackID)@\(Int($0.start))-\(Int($0.end))" }, engine.skippedItemIDs, engine.mixTime)
        engine.previousTrack()
        try await Task.sleep(for: .milliseconds(600))
        print("after 1st:", engine.currentItem?.trackID ?? "-", engine.mixTime - (engine.currentItem?.start ?? 0))
        engine.previousTrack()
        try await Task.sleep(for: .milliseconds(600))
        print("after 2nd:", engine.currentItem?.trackID ?? "-", engine.timeline.map { "\($0.trackID)@\(Int($0.start))-\(Int($0.end))" }, engine.mixTime)
        #expect(engine.currentItem?.trackID == "a")
        engine.stop()
    }
}
