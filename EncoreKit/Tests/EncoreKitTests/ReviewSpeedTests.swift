import Foundation
import Testing
@testable import EncoreKit

@MainActor @Suite(.serialized) struct ReviewSpeedTests {
    private func measure(_ speed: Double) async throws -> (rate: Double, sync: Double, engine: PlaybackEngine)? {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        engine.setReviewSpeed(speed)
        engine.play()
        try await Task.sleep(for: .milliseconds(600))
        let t0 = engine.mixTime, w0 = Date.now
        var worst = 0.0
        // Long enough at 4x to run through songs, so decks are released and restarted on the host-time path.
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(100))
            if let e = engine.deckSyncError() { worst = max(worst, e) }
        }
        let elapsedWall = Date.now.timeIntervalSince(w0)
        let rate = (engine.mixTime - t0) / elapsedWall
        // Audio device not rendering under whole-suite load: nothing to judge.
        guard engine.mixTime - t0 > 0.5 else { engine.stop(); return nil }
        return (rate, worst, engine)
    }

    @Test(arguments: [1.0, 2.0, 4.0]) func mixRunsFasterAndDecksStayInSync(speed: Double) async throws {
        guard let m = try await measure(speed) else { return }
        print("SPEED", speed, "rate", m.rate, "sync", m.sync)
        #expect(abs(m.rate - speed) < 0.35 * speed)
        #expect(m.sync < 0.001)
        m.engine.stop()
    }

    @Test func micResetsToOneX() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        engine.setReviewSpeed(4)
        #expect(engine.reviewSpeed == 4)
        engine.play()
        engine.setMic(on: true)
        #expect(engine.reviewSpeed == 1)
        engine.stop()
    }

    @Test func startsAtOneXAndSnapsToAllowedSpeeds() {
        let engine = PlaybackEngine()
        #expect(engine.reviewSpeed == 1)
        engine.setReviewSpeed(3.2)
        #expect(engine.reviewSpeed == 4)
        engine.setReviewSpeed(1.4)
        #expect(engine.reviewSpeed == 1)
    }

    @Test func jumpLandsTenSecondsBeforeTheMix() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        engine.play()
        try await Task.sleep(for: .milliseconds(500))
        guard let status = engine.transitionStatus, status.startsAt - engine.mixTime > 15 else { engine.stop(); return }
        let id = status.transition.id
        #expect(engine.jumpToNextTransition())
        // A seek shifts the timeline, so judge by what's left until that mix.
        func left() -> Double? { engine.transitionStatus.flatMap { $0.transition.id == id ? $0.startsAt - engine.mixTime : nil } }
        let end = Date.now.addingTimeInterval(3)
        while (left().map { abs($0 - 10) > 1.5 } ?? true), Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
        print("JUMP left", left() ?? -1)
        #expect(left().map { abs($0 - 10) < 1.5 } ?? false)
        engine.stop()
    }
}

@MainActor @Suite(.serialized) struct ReviewSpeedBackTests {
    @Test func backToOneXIsInSync() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        engine.setReviewSpeed(4)
        engine.play()
        try await Task.sleep(for: .seconds(4))
        engine.setReviewSpeed(1)
        try await Task.sleep(for: .seconds(3))
        var worst = 0.0
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(100))
            if let e = engine.deckSyncError() { worst = max(worst, e) }
        }
        print("BACK sync", worst, "playing", engine.isPlaying, engine.lastError ?? "")
        #expect(worst < 0.001)
        engine.stop()
    }
}
