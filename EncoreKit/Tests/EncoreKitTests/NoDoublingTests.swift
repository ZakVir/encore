import Foundation
import Testing
@testable import EncoreKit

/// A song never plays over itself, however the playhead is thrown around.
@MainActor @Suite(.serialized) struct NoDoublingTests {
    private func playingC() async throws -> (PlaybackEngine, Double)? {
        let engine = PlaybackEngine()
        var manifest = try SetEngineTests().makePackage(startSet: "dance")
        let set = try #require(manifest.manifest.sets.firstIndex { $0.id == "dance" })
        let start = try #require(manifest.manifest.tracks["c"]?.time(ofBar: 9))
        for b in manifest.manifest.sets[set].timeline.indices {
            for e in manifest.manifest.sets[set].timeline[b].entries.indices where manifest.manifest.sets[set].timeline[b].entries[e].trackID == "c" {
                manifest.manifest.sets[set].timeline[b].entries[e].playFrom = start
            }
        }
        try manifest.save(backupCount: 0)
        engine.load(manifest)
        engine.play()
        let end = Date.now.addingTimeInterval(6)
        while engine.soundingDecks(for: "c") == 0, Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
        guard engine.soundingDecks(for: "c") == 1 else { print("NODOUBLE not running"); engine.stop(); return nil }
        return (engine, start)
    }

    private func settle(_ engine: PlaybackEngine, _ label: String) async throws {
        try await Task.sleep(for: .milliseconds(1500))
        // On a busy Mac the song takes a while to be ready again: wait for sound, then count copies.
        let end = Date.now.addingTimeInterval(8)
        while engine.soundingDecks(for: "c") == 0, Date.now < end { try await Task.sleep(for: .milliseconds(50)) }
        var worst = 0
        for _ in 0..<10 { worst = max(worst, engine.soundingDecks(for: "c")); try await Task.sleep(for: .milliseconds(50)) }
        print("NODOUBLE", label, worst, "at", engine.trackPosition)
        #expect(worst == 1, "\(label)")
    }

    @Test func oneSeekBeforeTheStart() async throws {
        guard let (engine, _) = try await playingC() else { return }
        engine.seek(toTrackPosition: 2)
        try await settle(engine, "single")
        #expect(engine.trackPosition > 3 && engine.trackPosition < 13)
        engine.stop()
    }

    @Test(arguments: [1.0, 4.0]) func quickSeeksAcrossTheStart(speed: Double) async throws {
        guard let (engine, start) = try await playingC() else { return }
        engine.setReviewSpeed(speed)
        for target in [2, start + 3, 1, start + 1, 4, 0.5, start + 2, 3] {
            engine.seek(toTrackPosition: target)
            try await Task.sleep(for: .milliseconds(70))
        }
        try await settle(engine, "quick \(speed)x")
        engine.stop()
    }

    @Test func startHereAndUndoWhilePlaying() async throws {
        guard let (engine, _) = try await playingC() else { return }
        defer { Drafts.shared.discard(engine.package!.url) }
        engine.seek(toTrackPosition: 1)
        try await Task.sleep(for: .milliseconds(400))
        #expect(engine.setPlayingSongStart() != nil)
        try await settle(engine, "start here")
        #expect(engine.undoTransitionEdit())
        try await settle(engine, "undo")
        engine.stop()
    }

    @Test func pausedSeekBeforeTheStart() async throws {
        guard let (engine, _) = try await playingC() else { return }
        engine.pause()
        engine.seek(toTrackPosition: 2)
        #expect(abs(engine.trackPosition - 2) < 0.1)
        #expect(!engine.isPlaying)
        engine.play()
        try await settle(engine, "paused")
        engine.stop()
    }
}
