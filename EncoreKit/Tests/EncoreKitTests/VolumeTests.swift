import Foundation
import Testing
@testable import EncoreKit

@MainActor @Suite(.serialized) struct VolumeTests {
    @Test func startsFullAndFollowsWhileStopped() {
        let engine = PlaybackEngine()
        #expect(engine.volume == 1 && engine.outputVolume == 1)
        engine.volume = 0.4
        #expect(abs(engine.outputVolume - 0.4) < 0.001)
    }

    @Test func glidesWhilePlayingAndLandsOnTheLastValue() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage())
        let before = engine.manifest
        engine.play()
        defer { engine.stop() }
        try await Task.sleep(for: .milliseconds(300))
        guard engine.isPlaying else { return } // no audio device
        engine.volume = 0.2
        #expect(engine.outputVolume > 0.9) // no jump
        engine.volume = 0.6 // a newer change takes over
        #expect(await settles(engine, at: 0.6))
        #expect(engine.manifest == before) // not an edit
        engine.volume = 3 // never a boost
        #expect(await settles(engine, at: 1))
    }

    /// The glide takes about 80 ms; a whole-suite run can keep the main actor busy for much longer.
    private func settles(_ engine: PlaybackEngine, at level: Float) async -> Bool {
        for _ in 0..<600 {
            if abs(engine.outputVolume - level) < 0.001 { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }
}
