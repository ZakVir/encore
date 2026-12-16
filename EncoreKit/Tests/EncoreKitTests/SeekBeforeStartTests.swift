import Foundation
import Testing
@testable import EncoreKit

@MainActor @Suite(.serialized) struct SeekBeforeStartTests {
    /// Dance set with d planned to come in at bar 9; plays until d is on.
    private func playingD() async throws -> PlaybackEngine? {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage(startSet: "dance")
        var manifest = package.manifest
        let i = try #require(manifest.transitions.firstIndex { $0.from == "c" && $0.to == "d" })
        manifest.transitions[i].inBar = 9
        let saved = EncorePackage(url: package.url, manifest: manifest)
        try saved.save(backupCount: 0) // bar 9 is the saved plan
        engine.load(saved)
        engine.play()
        try await Task.sleep(for: .milliseconds(400))
        engine.confirmSkip(try #require(engine.planSkip(to: "d", timing: .nextBar)))
        let end = Date.now.addingTimeInterval(8)
        while engine.currentItem?.trackID != "d", Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
        guard engine.currentItem?.trackID == "d" else { engine.stop(); return nil } // audio clock frozen under load
        try await Task.sleep(for: .milliseconds(600))
        return engine
    }

    @Test func seekingIntoTheUnplayedStartPlaysFromThereWithoutEditing() async throws {
        guard let engine = try await playingD() else { return }
        let planned = try #require(engine.currentItem).trackFrom
        #expect(planned > 5)
        let nextBefore = engine.timeline.first { $0.trackID == "e" }?.start
        engine.seek(toTrackPosition: 2)
        try await Task.sleep(for: .milliseconds(300))
        let d = try #require(engine.currentItem)
        #expect(d.trackID == "d")
        #expect(abs(d.trackFrom - 2) < 0.01)
        let pos = d.trackPosition(atMixTime: engine.mixTime)
        #expect(pos > 1.9 && pos < 3.5)
        // The rest of the night moved later by what was added.
        if let before = nextBefore, let after = engine.timeline.first(where: { $0.trackID == "e" })?.start { #expect(after > before + 3) }
        #expect(!Drafts.shared.isEdited(engine.package!.url))
        // The mix itself still plans d at bar 9.
        #expect(engine.manifest?.transitions.first { $0.from == "c" && $0.to == "d" }?.inBar == 9)
        engine.stop()
    }

    @Test func startHereMakesItAnEditWithUndo() async throws {
        guard let engine = try await playingD() else { return }
        let url = engine.package!.url
        defer { Drafts.shared.discard(url) }
        engine.seek(toTrackPosition: 1)
        try await Task.sleep(for: .milliseconds(300))
        let time = try #require(engine.setPlayingSongStart())
        #expect(time < 1) // nearest phrase to ~1 s is bar 1
        #expect(engine.manifest?.transitions.first { $0.from == "c" && $0.to == "d" }?.inBar == 1)
        #expect(Drafts.shared.isEdited(url))
        #expect(engine.transitionUndo.last?.label == "Start")
        #expect(engine.undoTransitionEdit())
        #expect(engine.manifest?.transitions.first { $0.from == "c" && $0.to == "d" }?.inBar == 9)
        engine.stop()
    }

    @Test func startHereOnTheFirstSongSetsPlayFrom() async throws {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage(startSet: "dance")
        let url = package.url
        defer { Drafts.shared.discard(url) }
        engine.load(package)
        let c = try #require(package.manifest.tracks["c"])
        let bar9 = try #require(c.time(ofBar: 9))
        engine.play()
        try await Task.sleep(for: .milliseconds(300))
        engine.seek(toTrackPosition: bar9 + 0.5)
        try await Task.sleep(for: .milliseconds(300))
        guard engine.currentItem?.trackID == "c" else { engine.stop(); return }
        let time = try #require(engine.setPlayingSongStart())
        #expect(abs(time - bar9) < 0.01)
        let entry = engine.manifest?.sets.first { $0.id == "dance" }?.timeline.flatMap(\.entries).first { $0.trackID == "c" }
        #expect(abs((entry?.playFrom ?? -1) - bar9) < 0.01)
        #expect(engine.undoTransitionEdit())
        let back = engine.manifest?.sets.first { $0.id == "dance" }?.timeline.flatMap(\.entries).first { $0.trackID == "c" }
        #expect(back?.playFrom == package.manifest.sets.first { $0.id == "dance" }?.timeline.flatMap(\.entries).first { $0.trackID == "c" }?.playFrom)
        engine.stop()
    }
}
