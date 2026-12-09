import Foundation
import Testing
@testable import EncoreKit

/// The live engine moving between sets, in real time, on silent audio (nothing is heard).
/// Uses `makeSetsManifest()`: dinner (a, b; loops) → dance (c, d; next_set into cake) → cake (e; holds, back to dance).
@MainActor @Suite(.serialized) struct SetEngineTests {
    /// A package with the fixture's tracks written as silent FLAC files.
    func makePackage(startSet: String = "dinner") throws -> EncorePackage {
        var manifest = makeSetsManifest()
        manifest.startSetID = startSet
        let url = FileManager.default.temporaryDirectory.appending(path: "encore-sets-\(UUID().uuidString)/Sets Party.encore")
        let package = try EncorePackage.create(at: url, manifest: manifest)
        for track in manifest.tracks.values {
            let frames = Int(track.duration * 44_100) + 4_410
            let silence = [[Float]](repeating: [Float](repeating: 0, count: frames), count: 2)
            try AudioIO.writeFLAC(silence, sampleRate: 44_100, to: url.appending(path: track.file))
        }
        return package
    }

    func wait(_ seconds: Double) async { try? await Task.sleep(for: .milliseconds(Int(seconds * 1000))) }

    @Test func dinnerLoopsAreExtendedAhead() throws {
        let engine = PlaybackEngine()
        engine.load(try makePackage())
        // One pass of dinner is a then b; the engine appends the next pass (through the loop transition) ahead of time.
        #expect(engine.timeline.count > 2)
        #expect(Array(engine.timeline.prefix(3).map(\.trackID)) == ["a", "b", "a"])
        #expect(engine.timeline.allSatisfy { $0.setID == "dinner" })
        #expect(engine.currentSetID == "dinner")
        #expect(abs(engine.setLevelDB - -8) < 0.001)
    }

    @Test func goToSetChangesTheSetLiveOnTheBeatGrid() async throws {
        let engine = PlaybackEngine()
        engine.load(try makePackage())
        engine.cue(at: 5)
        engine.play()
        await wait(0.5)
        #expect(engine.isPlaying)
        engine.goToSet("dance", timing: .nextBar)
        #expect(engine.pendingSetID == "dance")
        #expect(engine.pendingSkip?.technique == .echoOut) // dance's entry
        // Next bar (≤ 1.94 s at 124 BPM) + a 2-bar echo out (3.9 s), then c is playing.
        for _ in 0..<40 where engine.currentSetID != "dance" { await wait(0.25) }
        #expect(engine.currentSetID == "dance")
        #expect(engine.pendingSetID == nil)
        #expect(engine.currentItem?.trackID == "c")
        // The set level ramps from −8 dB towards 0 dB (never a jump).
        for _ in 0..<20 where engine.setLevelDB < -0.01 { await wait(0.25) }
        #expect(abs(engine.setLevelDB) < 0.01)
        engine.stop()
    }

    @Test func aPendingSetChangeCanBeCancelled() async throws {
        let engine = PlaybackEngine()
        engine.load(try makePackage())
        engine.cue(at: 5)
        engine.play()
        await wait(0.5)
        engine.goToSet("cake", timing: .phraseEnd)
        #expect(engine.pendingSetID == "cake")
        engine.cancelSetChange()
        #expect(engine.pendingSetID == nil)
        #expect(engine.pendingSkip == nil)
        await wait(1)
        #expect(engine.currentSetID == "dinner")
        engine.stop()
    }

    @Test func aSetEndHoldWaitsThenStartsTheNextSet() async throws {
        let engine = PlaybackEngine()
        engine.load(try makePackage(startSet: "cake"))
        // Cake is one song (e) that ends with `hold` → "Start Dance". Start 2.5 s before the hold.
        let holdAt = try #require(engine.timeline.first { $0.holdNextSetID != nil }?.holdAt)
        engine.cue(at: holdAt - 2.5)
        engine.play()
        for _ in 0..<30 where engine.holdingForSetID == nil { await wait(0.25) }
        #expect(engine.holdingForSetID == "dance")
        #expect(engine.mic.isOn)
        #expect(engine.mic.reason == .holdPoint)
        #expect(engine.mic.momentName == "Dance") // the Mic button reads "Start Dance"
        #expect(engine.nextSetID == "dance")
        // "Start Dance": the music comes back with the dance set's first song.
        engine.goToSet("dance")
        for _ in 0..<20 where engine.currentSetID != "dance" { await wait(0.25) }
        #expect(!engine.mic.isOn)
        #expect(engine.isPlaying)
        #expect(engine.currentSetID == "dance")
        #expect(engine.currentItem?.trackID == "c")
        engine.stop()
    }

    @Test func goToSetWhileStoppedStartsThatSet() async throws {
        let engine = PlaybackEngine()
        engine.load(try makePackage())
        engine.goToSet("cake")
        await wait(0.5)
        #expect(engine.isPlaying)
        #expect(engine.currentSetID == "cake")
        #expect(engine.currentItem?.trackID == "e")
        engine.stop()
    }

    @Test func aTimedSetCountsDownCanBePostponedThenChangesAtThePhraseEnd() async throws {
        var manifest = makeSetsManifest()
        manifest.sets[1].start = MixSet.Start(mode: .atTime, time: "20:15")
        let package = try makePackage()
        let timed = EncorePackage(url: package.url, manifest: manifest)
        try timed.save(backupCount: 0)
        let fire = try #require(SetScheduler.date(of: "20:15", event: manifest.event))
        nonisolated(unsafe) var clock = fire.addingTimeInterval(-30)
        let engine = PlaybackEngine()
        engine.now = { clock }
        engine.load(timed)
        engine.cue(at: 5)
        engine.play()
        // Inside the last 60 s: the countdown appears.
        for _ in 0..<12 where engine.scheduledSetChange == nil { await wait(0.25) }
        #expect(engine.scheduledSetChange == SetScheduler.Upcoming(setID: "dance", fireDate: fire))
        // +5 min: the countdown goes away until 20:19:30.
        engine.postponeScheduledSetChange()
        #expect(engine.scheduledSetChange == nil)
        clock = fire.addingTimeInterval(10)
        await wait(1.5)
        #expect(engine.pendingSetID == nil)
        // At 20:20 the change is planned for the end of the phrase, with the dance set's entry.
        clock = fire.addingTimeInterval(301)
        for _ in 0..<12 where engine.pendingSetID == nil { await wait(0.25) }
        #expect(engine.pendingSetID == "dance")
        #expect(engine.pendingSkip?.timing == .phraseEnd)
        engine.stop()
    }
}
