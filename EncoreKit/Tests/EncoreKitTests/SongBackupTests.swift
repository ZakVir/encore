import Foundation
import Testing
@testable import EncoreKit

@MainActor @Suite(.serialized) struct SongBackupTests {
    @Test func picksTheNewestSoundingItemAndItsSpot() {
        var a = MixSchedule.Item(trackID: "a", blockID: "b", start: 0, end: 100, trackFrom: 10)
        a.cuts = [BlockEntry.Cut(from: 30, to: 40)]
        let b = MixSchedule.Item(trackID: "b", blockID: "b", start: 90, end: 200, trackFrom: 5,
                                 stretch: .init(sourceFrom: 5, sourceLength: 11, outputLength: 10))
        #expect(PlaybackEngine.backupItem(at: 50, in: [a, b], skipped: [])?.trackID == "a")
        #expect(PlaybackEngine.backupItem(at: 95, in: [a, b], skipped: [])?.trackID == "b") // the blend becomes a cut
        #expect(PlaybackEngine.backupPosition(a, at: 25).position == 45) // 10 + 25, past the 10 s cut
        let inBlend = PlaybackEngine.backupPosition(b, at: 95)
        #expect(abs(inBlend.position - 10.5) < 1e-9 && abs(inBlend.rate - 1.1) < 1e-9)
        #expect(PlaybackEngine.backupPosition(b, at: 150).rate == 1)
    }

    /// Dinner left early for the dance set, then the engine fails: the backup plays the dance set's song, not a recording.
    @Test func aSetLeftEarlyThenAFailurePlaysThatSetsSong() async throws {
        let engine = PlaybackEngine()
        engine.volume = 0
        engine.load(try SetEngineTests().makePackage())
        engine.goToSet("dance") // stopped: starts the dance set at the current clock
        defer { engine.stop() }
        try await Task.sleep(for: .milliseconds(400))
        engine.playBackupMix()
        try await Task.sleep(for: .milliseconds(600))
        #expect(engine.isUsingBackup && engine.isPlaying)
        let item = try #require(engine.currentItem)
        #expect(item.setID == "dance")
        let now = try #require(engine.backupNowPlaying)
        #expect(now.file.lastPathComponent == engine.manifest?.tracks[item.trackID]?.file.split(separator: "/").last.map(String.init))
        #expect(abs(now.position - item.trackPosition(atMixTime: engine.mixTime)) < 0.4)
        // Pause holds the clock; Play carries on from there.
        engine.pause()
        let paused = engine.mixTime
        try await Task.sleep(for: .milliseconds(300))
        #expect(engine.mixTime == paused && !engine.isPlaying)
        engine.play()
        try await Task.sleep(for: .milliseconds(300))
        #expect(engine.mixTime > paused && engine.isUsingBackup)
    }

    /// AJ's real party (ENCORE_REAL_PARTY=path): Welcome left early, then a failure in each set.
    @Test(arguments: ["game-props", "dinner", "performance", "party", "dj-newyear"])
    func realPartyBackupFollowsTheSet(set: String) async throws {
        guard let path = ProcessInfo.processInfo.environment["ENCORE_REAL_PARTY"] else { return }
        let engine = PlaybackEngine()
        engine.volume = 0
        engine.load(try EncorePackage.load(from: URL(fileURLWithPath: path)))
        engine.goToSet("welcome")
        defer { engine.stop() }
        try await Task.sleep(for: .milliseconds(1500))
        engine.pause()
        engine.goToSet(set) // Welcome left after a moment, by tap
        try await Task.sleep(for: .milliseconds(1500))
        engine.playBackupMix()
        try await Task.sleep(for: .milliseconds(1000))
        let item = try #require(engine.currentItem)
        let now = try #require(engine.backupNowPlaying)
        print("BACKUP", set, item.trackID, engine.manifest?.tracks[item.trackID]?.title ?? "", now.file.lastPathComponent, now.position,
              item.trackPosition(atMixTime: engine.mixTime), now.playing)
        #expect(engine.isUsingBackup && engine.isPlaying && now.playing)
        #expect(item.setID == set)
        #expect(now.file.lastPathComponent == URL(fileURLWithPath: engine.manifest?.tracks[item.trackID]?.file ?? "").lastPathComponent)
        #expect(abs(now.position - item.trackPosition(atMixTime: engine.mixTime)) < 0.4)
    }
}
