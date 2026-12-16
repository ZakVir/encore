import Foundation
import Testing
@testable import EncoreKit

/// Adding a song while the party plays ("Play Next") and at the end of a set, on silent audio.
@MainActor @Suite(.serialized) struct AddSongEngineTests {
    func silentFile(_ track: Track) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "encore-add-\(UUID().uuidString)/\(track.id).flac")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let frames = Int(track.duration * 44_100) + 4_410
        try AudioIO.writeFLAC([[Float]](repeating: [Float](repeating: 0, count: frames), count: 2), sampleRate: 44_100, to: url)
        return url
    }

    @Test func playNextInsertsAfterThePlayingSongLive() async throws {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage()
        engine.load(package)
        engine.cue(at: 5)
        engine.play()
        try await Task.sleep(for: .milliseconds(500))
        #expect(engine.currentItem?.trackID == "a")
        let placement = try #require(engine.playNextPlacement)
        #expect(placement == .after(trackID: "a", setID: "dinner"))
        // The live transition must start at least 8 s from now.
        #expect((engine.liveNotBeforeBar ?? 0) > 1)

        let new = makeTrack("x", bpm: 125, camelot: "9A")
        let result = try engine.addSong(from: try silentFile(new), analyzed: AnalyzedTrack(track: new), placement: placement)
        #expect(result.trackID == "x")
        let incoming = try #require(result.incoming)
        let outgoing = try #require(result.outgoing)
        #expect(incoming.from == "a" && incoming.to == "x" && incoming.technique == .blend)
        #expect(outgoing.from == "x" && outgoing.to == "b")
        #expect(result.summary.contains("Blend"))

        // Live plan: a, then x through the new transition, then b from x; a's ending moved to the new overlap.
        let order = engine.timeline.prefix(3).map(\.trackID)
        #expect(Array(order) == ["a", "x", "b"])
        let a = engine.timeline[0], x = engine.timeline[1], b = engine.timeline[2]
        let aTrack = try #require(engine.manifest?.tracks["a"])
        #expect(abs(x.start - (a.start + aTrack.time(ofBar: incoming.outBar)! - a.trackFrom)) < 0.001)
        #expect(a.end > x.start && a.end < x.start + 30)  // overlap = the blend
        #expect(b.start > x.start && b.start < x.end)      // b enters from x
        #expect(x.start > engine.mixTime + PlaybackEngine.liveLead - 0.5)

        // Unsaved: the mix file is untouched; the working copy has the song (audio copied) and stays valid.
        #expect(try EncorePackage.load(from: package.url).manifest.tracks["x"] == nil)
        let saved = try EncorePackage.loadWorking(from: package.url)
        #expect(saved.manifest.tracks["x"]?.file == "tracks/x.flac")
        #expect(saved.manifest.sets[0].playOrder == ["a", "x", "b"])
        #expect(FileManager.default.fileExists(atPath: package.url.appending(path: "tracks/x.flac").path))
        // (The fixture songs have no stem files, so E104 for stems is expected; nothing else may fail.)
        let errors = Validator(packageURL: package.url).validate(saved.manifest).errors.filter { !$0.path.hasSuffix(".stems") }
        #expect(errors.isEmpty, "\(errors)")

        // Still playing a, no gap, no error, after the hand-over.
        try await Task.sleep(for: .seconds(1.5))
        #expect(engine.isPlaying)
        #expect(engine.lastError == nil)
        #expect(engine.currentItem?.trackID == "a")
        engine.stop()
    }

    @Test func endOfALoopingSetTakesOverTheLoopBack() throws {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage()
        engine.load(package)
        let new = makeTrack("y", bpm: 124, camelot: "8A")
        let result = try engine.addSong(from: try silentFile(new), analyzed: AnalyzedTrack(track: new), placement: .endOfSet("dinner"))
        let dinner = try #require(result.manifest.set(id: "dinner"))
        #expect(dinner.playOrder == ["a", "b", "y"])
        #expect(result.incoming?.from == "b")
        #expect(result.outgoing?.to == "a")                 // y loops back to a
        #expect(dinner.end.loopTransitionID == result.outgoing?.id)
        #expect(Validator(packageURL: package.url).validate(result.manifest).errors.filter { !$0.path.hasSuffix(".stems") }.isEmpty)
        // Not started yet: the live plan is rebuilt with y last, marked to loop back (the next pass is added
        // when it comes within a minute).
        #expect(Array(engine.timeline.prefix(3).map(\.trackID)) == ["a", "b", "y"])
        #expect(engine.timeline[2].loopSetID == "dinner")
        let pass = MixSchedule.loopPass(manifest: result.manifest, setID: "dinner", after: engine.timeline[2])
        #expect(pass.pass.first?.trackID == "a")
    }

    @Test func performanceSetsRefuseSongs() throws {
        var manifest = makeSetsManifest()
        manifest.sets[2].kind = .performance
        let new = makeTrack("z", bpm: 124, camelot: "8A")
        #expect(throws: SongInsertionError.performanceSet("Cake")) {
            try SongInsertion.insert(AnalyzedTrack(track: new), into: manifest, placement: .endOfSet("cake"))
        }
    }

    @Test func autoTransitionFollowsTheRuleTable() {
        let a = makeTrack("a", bpm: 124, camelot: "8A")
        #expect(AutoTransition.choose(from: a, to: makeTrack("b", bpm: 126, camelot: "9A")).technique == .blend)
        #expect(AutoTransition.choose(from: a, to: makeTrack("c", bpm: 126, camelot: "3B")).technique == .filterSweep)
        #expect(AutoTransition.choose(from: a, to: makeTrack("d", bpm: 95, camelot: "8A")).technique == .echoOut)
        // Live: no phrase start after the end of the song → shorter or none.
        #expect(AutoTransition.outBar(in: a, lengthBars: 8, notBefore: 0) == 25)
        #expect(AutoTransition.outBar(in: a, lengthBars: 8, notBefore: a.time(ofBar: 26)!) == nil)
    }
}

@MainActor @Suite(.serialized) struct BenchAndReloadTests {
    func packageWithBench() throws -> EncorePackage {
        let base = try SetEngineTests().makePackage()
        var manifest = base.manifest
        let bench = makeTrack("z", bpm: 124, camelot: "9A")
        manifest.tracks["z"] = bench
        let frames = Int(bench.duration * 44_100) + 4_410
        try AudioIO.writeFLAC([[Float]](repeating: [Float](repeating: 0, count: frames), count: 2), sampleRate: 44_100,
                              to: base.url.appending(path: bench.file))
        let package = EncorePackage(url: base.url, manifest: manifest)
        try package.save(backupCount: 0)
        return package
    }

    @Test func benchSongsAreTracksInNoSetAndPlaceWithoutCopying() async throws {
        let engine = PlaybackEngine()
        let package = try packageWithBench()
        engine.load(package)
        #expect(engine.benchTracks.map(\.id) == ["z"])
        engine.cue(at: 5)
        engine.play()
        try await Task.sleep(for: .milliseconds(400))
        let placement = try #require(engine.playNextPlacement)
        let result = try engine.addBenchSong("z", placement: placement)
        #expect(result.trackID == "z")
        #expect(result.manifest.tracks.count == package.manifest.tracks.count) // nothing new: the bench song itself
        #expect(result.manifest.tracks["z"]?.file == "tracks/z.flac")
        #expect(result.manifest.set(id: "dinner")?.playOrder == ["a", "z", "b"])
        #expect(engine.benchTracks.isEmpty)
        #expect(Array(engine.timeline.prefix(3).map(\.trackID)) == ["a", "z", "b"])
        try await Task.sleep(for: .seconds(1))
        #expect(engine.lastError == nil && engine.isPlaying)
        engine.stop()
    }

    @Test func bestSpotSkipsTheNextTwoSongsAndPrefersTheBestFit() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage(startSet: "dance"))
        engine.play()
        try await Task.sleep(for: .milliseconds(300))
        // dance: c (9A, 126) → d (10A, 126) → [exit] → e (cake, 10A, 124, holds). A 10A/126 song fits after d best,
        // but d is within the first 2 songs: the spot must be later or nil.
        let spot = engine.bestSpot(for: makeTrack("w", bpm: 126, camelot: "10A"), skip: 2)
        if let spot {
            #expect(spot.placement != .after(trackID: "c", setID: "dance"))
            #expect(spot.placement != .after(trackID: "d", setID: "dance"))
        }
        #expect(engine.bestSpot(for: makeTrack("w", bpm: 126, camelot: "10A"), skip: 0)?.placement == .after(trackID: "c", setID: "dance"))
        engine.stop()
    }

    @Test func reloadFromDiskKeepsThePlayingSongAndRebuildsTheRest() async throws {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage()
        engine.load(package)
        engine.cue(at: 5)
        engine.play()
        try await Task.sleep(for: .milliseconds(400))
        // Another tool (the mini's pipeline) rewrites the file: a song x after b in dinner.
        let x = makeTrack("x", bpm: 124, camelot: "9A")
        let frames = Int(x.duration * 44_100) + 4_410
        try AudioIO.writeFLAC([[Float]](repeating: [Float](repeating: 0, count: frames), count: 2), sampleRate: 44_100,
                              to: package.url.appending(path: x.file))
        let edited = try SongInsertion.insert(AnalyzedTrack(track: x), into: package.manifest, placement: .after(trackID: "b", setID: "dinner")).manifest
        let before = engine.mixTime
        engine.reloadFromDisk(edited)
        #expect(engine.currentItem?.trackID == "a")
        #expect(engine.mixTime >= before)
        #expect(Array(engine.timeline.prefix(4).map(\.trackID)) == ["a", "b", "x", "a"] || Array(engine.timeline.prefix(3).map(\.trackID)) == ["a", "b", "x"])
        try await Task.sleep(for: .seconds(1))
        #expect(engine.lastError == nil && engine.isPlaying)
        engine.stop()
    }
}
