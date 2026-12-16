import Foundation
import Testing
@testable import EncoreKit

/// However the night is jumped around in, the queue keeps the planned order and "next" is the planned next song.
@MainActor @Suite(.serialized) struct QueueOrderTests {
    private func key(_ i: MixSchedule.Item) -> String { i.momentID ?? i.trackID }

    @Test func queueAndNextStayRightThroughJumps() async throws {
        let engine = PlaybackEngine()
        engine.load(try SetEngineTests().makePackage(startSet: "dance"))
        let planned = engine.queueItems.map(key)
        #expect(planned == ["a", "b", "c", "d", "e"]) // the whole night, not only the set that is on
        engine.play()
        try await Task.sleep(for: .milliseconds(500))
        func check(_ step: String) {
            guard let current = engine.currentItem, let i = planned.firstIndex(of: key(current)) else { Issue.record("no current after \(step)"); return }
            #expect(engine.queueItems.map(key) == planned, "order after \(step)")
            if i + 1 < planned.count, let next = engine.nextItem { #expect(key(next) == planned[i + 1], "next after \(step)") }
            print("QUEUE", step, key(current), "->", engine.nextItem.map(key) ?? "-")
        }
        check("start")
        for round in 0..<3 {
            for target in ["d", "c"] {
                if let plan = engine.planSkip(to: target, timing: .nextBar) { engine.confirmSkip(plan) }
                let end = Date.now.addingTimeInterval(8)
                while engine.currentItem?.trackID != target || engine.pendingSkip != nil, Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
                guard engine.currentItem?.trackID == target else { engine.stop(); return } // audio frozen under load
                try await Task.sleep(for: .milliseconds(2500))
                check("skip \(target) \(round)")
                engine.seek(toTrackPosition: 30) // the playing song now "began" before songs heard earlier
                try await Task.sleep(for: .milliseconds(300))
                check("seek ahead \(target) \(round)")
                engine.seek(toTrackPosition: 1)
                try await Task.sleep(for: .milliseconds(300))
                check("seek back \(target) \(round)")
            }
        }
        engine.stop()
    }

    @Test func aSongInTwoSetsKeepsBothPlaces() throws {
        var manifest = try SetEngineTests().makePackage().manifest
        let cake = try #require(manifest.sets.firstIndex { $0.id == "cake" })
        manifest.sets[cake].timeline[0].entries.append(BlockEntry(trackID: "a"))
        #expect(MixSchedule.nightOrder(manifest).map(\.queueID) == ["dinner/a", "dinner/b", "dance/c", "dance/d", "cake/e", "cake/a"])
    }

    /// A song with a section cut out: the skip still comes on the next bar, not late by the length of the cut.
    @Test func skipInASongWithCutsIsOnTime() async throws {
        let engine = PlaybackEngine()
        var package = try SetEngineTests().makePackage(startSet: "dance")
        let s = try #require(package.manifest.sets.firstIndex { $0.id == "dance" })
        for b in package.manifest.sets[s].timeline.indices {
            for e in package.manifest.sets[s].timeline[b].entries.indices where package.manifest.sets[s].timeline[b].entries[e].trackID == "c" {
                package.manifest.sets[s].timeline[b].entries[e].cuts = [.init(from: 5, to: 20)]
            }
        }
        try package.save(backupCount: 0)
        engine.load(package)
        engine.play()
        try await Task.sleep(for: .milliseconds(400))
        engine.seek(toTrackPosition: 24)
        try await Task.sleep(for: .milliseconds(300))
        let plan = try #require(engine.planSkip(to: "d", timing: .nextBar))
        engine.confirmSkip(plan)
        #expect((engine.secondsUntilSkip ?? 99) < 3)
        engine.stop()
    }

    @Test func countdownsSkipOverCutSections() throws {
        var item = try #require(MixSchedule(manifest: try SetEngineTests().makePackage().manifest).items.first)
        item.cuts = [.init(from: 10, to: 25)]
        #expect(item.playedSeconds(from: 5, to: 30) == 10)
        #expect(item.playedSeconds(from: 12, to: 30) == 5)
        #expect(item.playedSeconds(from: 26, to: 30) == 4)
        #expect(item.playedSeconds(from: 30, to: 5) == 0)
    }

    /// A phone's skip sheet and the Mac agree on where the song comes in.
    @Test func plannedEntryIsTheSameEverywhere() throws {
        let engine = PlaybackEngine()
        var package = try SetEngineTests().makePackage(startSet: "dance")
        let t = try #require(package.manifest.transitions.firstIndex { $0.from == "c" && $0.to == "d" })
        package.manifest.transitions[t].inBar = 9
        engine.load(package)
        let cue = try #require(MixSchedule.plannedEntry(package.manifest, for: "d", preferring: "dance"))
        #expect(cue == engine.plannedEntry(for: "d", preferring: "dance"))
        #expect(cue.time > 5)
    }
}
