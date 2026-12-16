import Foundation
import Testing
@testable import EncoreKit

@MainActor struct TransitionMoveTests {
    private func fixture() throws -> (EncorePackage, Transition, Track, Track) {
        let package = try SetEngineTests().makePackage()
        let t = try #require(package.manifest.transitions.first { package.manifest.tracks[$0.from]?.phrases.count ?? 0 > 1 && package.manifest.tracks[$0.to]?.phrases.count ?? 0 > 1 })
        return (package, t, package.manifest.tracks[t.from]!, package.manifest.tracks[t.to]!)
    }

    @Test func entrySnapsToNearestPhraseAndKeepsStart() throws {
        let (_, t, out, inc) = try fixture()
        let target = try #require(inc.phrases.map(\.startBar).sorted().dropFirst().first)
        let time = try #require(inc.time(ofBar: target))
        let moved = try #require(TransitionMove.moved(t, .entry, toTrackTime: time + 0.4, outgoing: out, incoming: inc))
        #expect(moved.transition.inBar == target)
        #expect(moved.transition.outBar == t.outBar)
        #expect(moved.transition.inBar + moved.transition.lengthBars <= inc.barCount + 1)
        #expect(moved.transition.dirty)
    }

    @Test func blendShortensWhenItNoLongerFits() throws {
        let (_, t, out, inc) = try fixture()
        var long = t; long.lengthBars = 16
        let last = try #require(out.phrases.map(\.startBar).max())
        let moved = try #require(TransitionMove.moved(long, .start, toTrackTime: out.duration, outgoing: out, incoming: inc))
        #expect(moved.transition.outBar + moved.transition.lengthBars <= out.barCount + 1)
        if last + 16 > out.barCount + 1 { #expect(moved.transition.lengthBars < 16) }
    }

    @Test func warnsOnBakedEffectsAndTeases() throws {
        let (_, t, _, _) = try fixture()
        var baked = t; baked.bakedInto = ["outgoing"]
        #expect(TransitionMove.warning(baked, .start, outgoingTitle: "A", incomingTitle: "B") != nil)
        #expect(TransitionMove.warning(baked, .entry, outgoingTitle: "A", incomingTitle: "B") == nil)
        var tease = t; tease.technique = .acapellaTease; tease.bakedInto = nil
        #expect(TransitionMove.warning(tease, .entry, outgoingTitle: "A", incomingTitle: "B") != nil)
        #expect(TransitionMove.warning(t, .entry, outgoingTitle: "A", incomingTitle: "B") == nil || t.technique == .acapellaTease)
    }

    @Test func bakedIntoRoundTrips() throws {
        let (_, t, _, _) = try fixture()
        var baked = t; baked.bakedInto = ["outgoing", "incoming"]
        let data = try JSONEncoder().encode(baked)
        #expect(String(decoding: data, as: UTF8.self).contains("baked_into"))
        #expect(try JSONDecoder().decode(Transition.self, from: data) == baked)
        #expect(try JSONDecoder().decode(Transition.self, from: JSONEncoder().encode(t)).bakedInto == nil)
    }
}

@MainActor @Suite(.serialized) struct LiveEntryMoveTests {
    @Test func liveEntryMoveReplansSavesAndUndoes() async throws {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage()
        engine.load(package)
        engine.play()
        let end = Date.now.addingTimeInterval(5)
        while engine.changeableTransition == nil, Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
        let t = try #require(engine.changeableTransition)
        let inc = try #require(package.manifest.tracks[t.to])
        let bars = inc.phrases.map(\.startBar).sorted().filter { $0 != t.inBar }
        let target = try #require(bars.first)
        let time = try #require(engine.moveUpcomingEntry(toTrackTime: inc.time(ofBar: target)!))
        #expect(abs(time - inc.time(ofBar: target)!) < 0.01)
        #expect(engine.manifest?.transitions.first { $0.id == t.id }?.inBar == target)
        #expect(engine.nextItem.map { abs($0.trackFrom - (inc.time(ofBar: target)! - 0)) < 40 } ?? false)
        // Unsaved: the mix file keeps its old value, the working copy has the move.
        #expect(try EncorePackage.load(from: package.url).manifest.transitions.first { $0.id == t.id }?.inBar == t.inBar)
        #expect(try EncorePackage.loadWorking(from: package.url).manifest.transitions.first { $0.id == t.id }?.inBar == target)
        #expect(Drafts.shared.isEdited(package.url))
        #expect(engine.transitionUndo.last?.label == "Comes In")
        #expect(engine.undoTransitionEdit())
        #expect(engine.manifest?.transitions.first { $0.id == t.id }?.inBar == t.inBar)
        #expect(try EncorePackage.loadWorking(from: package.url).manifest.transitions.first { $0.id == t.id }?.inBar == t.inBar)
        Drafts.shared.discard(package.url)
        engine.stop()
    }
}
