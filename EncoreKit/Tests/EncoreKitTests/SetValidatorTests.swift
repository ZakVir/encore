import Foundation
import Testing
@testable import EncoreKit

// MARK: Helpers

private func issues(_ manifest: Manifest) -> [ValidationIssue] { Validator().validate(manifest).issues }

private func codes(_ manifest: Manifest) -> Set<String> { Set(issues(manifest).map(\.code)) }

/// A copy of the sets fixture with one change.
private func changed(_ edit: (inout Manifest) -> Void) -> Manifest {
    var manifest = makeSetsManifest()
    edit(&manifest)
    return manifest
}

// MARK: Set validation

@Suite struct SetValidatorTests {
    @Test func fixtureValidatesWithNoErrors() {
        let report = Validator().validate(makeSetsManifest())
        #expect(report.errors.isEmpty, "\(report.readableText)")
    }

    @Test func e700DuplicateSet() {
        let manifest = changed { $0.sets.append($0.sets[2]) }
        let found = issues(manifest).filter { $0.code == "E700_DUPLICATE_SET" }
        #expect(found.map(\.path) == ["sets[3].id"])
    }

    @Test func e701EmptySet() {
        #expect(codes(changed { $0.sets[2].timeline = [] }).contains("E701_EMPTY_SET"))
        // A set that holds only a moment block is not empty.
        let moment = Moment(id: "m1", name: "Toast", kind: .performance, blockID: "b-moment",
                            audio: [MomentAudio(trackID: "e", inTime: 0, outTime: 10)])
        let withMoment = changed {
            $0.moments = [moment]
            $0.sets[2].timeline = [Block(id: "b-moment", name: "Toast", kind: .moment, plannedStart: 0, entries: [], momentID: "m1")]
        }
        #expect(!codes(withMoment).contains("E701_EMPTY_SET"))
    }

    @Test func e702UnknownReference() {
        let blockTransition = changed { $0.sets[0].timeline[0].transitionIDs = ["ghost"] }
        #expect(issues(blockTransition).contains { $0.code == "E307_UNKNOWN_TRANSITION" && $0.path.hasPrefix("sets[0].timeline[0]") })
        let blockMoment = changed { $0.sets[0].timeline[0].momentID = "ghost" }
        #expect(issues(blockMoment).contains { $0.code == "E302_UNKNOWN_MOMENT" && $0.path.hasPrefix("sets[0].timeline[0]") })
        #expect(codes(changed { $0.sets[0].holdPoints = ["ghost"] }).contains("E702_UNKNOWN_REFERENCE"))
        #expect(codes(changed { $0.sets[0].moments = ["ghost"] }).contains("E702_UNKNOWN_REFERENCE"))
        #expect(codes(changed { $0.sets[0].end.loopTransitionID = "ghost" }).contains("E702_UNKNOWN_REFERENCE"))
        #expect(codes(changed { $0.sets[1].end.exitTransitionID = "ghost" }).contains("E702_UNKNOWN_REFERENCE"))
    }

    @Test func blockIDsDuplicatedAcrossSetsAreReported() {
        let manifest = changed { $0.sets[1].timeline[0].id = "b-dinner" }
        #expect(codes(manifest).contains("E300_DUPLICATE_ID"))
    }

    @Test func e703Loop() {
        // No loop transition at all.
        #expect(codes(changed { $0.sets[0].end.loopTransitionID = nil }).contains("E703_LOOP"))
        // "ab" goes a → b, but a loop must go from the last song (b) back to the first block.
        #expect(codes(changed { $0.sets[0].end.loopTransitionID = "ab" }).contains("E703_LOOP"))
        // "cd" starts somewhere else entirely.
        #expect(codes(changed { $0.sets[0].end.loopTransitionID = "cd" }).contains("E703_LOOP"))
    }

    @Test func e704NextSetOnTheLastSet() {
        let manifest = changed { $0.sets[2].end = MixSet.End(mode: .nextSet) }
        #expect(codes(manifest).contains("E704_NEXT_SET"))
        // With a next_set_id it's fine.
        let fine = changed { $0.sets[2].end = MixSet.End(mode: .nextSet, nextSetID: "dance") }
        #expect(!codes(fine).contains("E704_NEXT_SET"))
    }

    @Test func e705AtTime() {
        func atTime(_ time: String?) -> Manifest {
            changed { $0.sets[1].start = MixSet.Start(mode: .atTime, time: time) }
        }
        #expect(codes(atTime(nil)).contains("E705_AT_TIME"))
        #expect(codes(atTime("9pm")).contains("E705_AT_TIME"))
        #expect(codes(atTime("25:00")).contains("E705_AT_TIME"))
        #expect(codes(atTime("8:15")).contains("E705_AT_TIME"))
        // The event starts at 18:00.
        #expect(codes(atTime("17:00")).contains("E705_AT_TIME"))
        #expect(!codes(atTime("20:15")).contains("E705_AT_TIME"))
        #expect(!codes(atTime("00:30")).contains("E705_AT_TIME")) // after midnight: the next day, 6.5 h in
        // With no event start time any valid clock time is fine.
        let noStart = changed {
            $0.event.startTime = nil
            $0.sets[1].start = MixSet.Start(mode: .atTime, time: "07:00")
        }
        #expect(!codes(noStart).contains("E705_AT_TIME"))
    }

    @Test func e706Level() {
        #expect(codes(changed { $0.sets[0].levelDB = 3 }).contains("E706_LEVEL"))
        #expect(codes(changed { $0.sets[0].levelDB = -20 }).contains("E706_LEVEL"))
        #expect(!codes(changed { $0.sets[0].levelDB = -18 }).contains("E706_LEVEL"))
    }

    @Test func e707EntryTechnique() {
        #expect(codes(changed { $0.sets[1].entry.technique = .blend }).contains("E707_ENTRY_TECHNIQUE"))
        #expect(codes(changed { $0.sets[1].entry.lengthBars = -1 }).contains("E707_ENTRY_TECHNIQUE"))
        #expect(codes(changed { $0.sets[1].entry.entryCueRank = 0 }).contains("E707_ENTRY_TECHNIQUE"))
        #expect(!codes(changed { $0.sets[1].entry.technique = .cut }).contains("E707_ENTRY_TECHNIQUE"))
    }

    @Test func e708PerformanceSetWithTransitions() {
        // Dance's block has two songs and transition ids.
        #expect(codes(changed { $0.sets[1].kind = .performance }).contains("E708_PERFORMANCE_TRANSITIONS"))
        // One song and no transitions is fine.
        let fine = changed { $0.sets[2].kind = .performance }
        #expect(!codes(fine).contains("E708_PERFORMANCE_TRANSITIONS"))
    }

    @Test func e709UnknownSet() {
        let ghostOrder = changed { manifest in manifest.defaultSetOrder = (manifest.defaultSetOrder ?? []) + ["ghost"] }
        #expect(codes(ghostOrder).contains("E709_UNKNOWN_SET"))
        #expect(codes(changed { $0.startSetID = "ghost" }).contains("E709_UNKNOWN_SET"))
        #expect(codes(changed { $0.sets[1].end.nextSetID = "ghost" }).contains("E709_UNKNOWN_SET"))
    }

    @Test func e710ExitTransition() {
        // "ab" doesn't go from dance's last song (d) to cake's first (e).
        #expect(codes(changed { $0.sets[1].end.exitTransitionID = "ab" }).contains("E710_EXIT_TRANSITION"))
        #expect(!codes(makeSetsManifest()).contains("E710_EXIT_TRANSITION"))
    }

    @Test func w711BackgroundSetShorterThanItsSlot() {
        // Dinner plays once (a few minutes) from 18:00, and dance is due at 22:00.
        let short = changed {
            $0.sets[0].end = MixSet.End(mode: .stop)
            $0.sets[1].start = MixSet.Start(mode: .atTime, time: "22:00")
        }
        #expect(issues(short).contains { $0.code == "W711_BACKGROUND_SHORT" && $0.severity == .warning })
        // Looping fills the gap, so no warning.
        let looping = changed { $0.sets[1].start = MixSet.Start(mode: .atTime, time: "22:00") }
        #expect(!codes(looping).contains("W711_BACKGROUND_SHORT"))
        // Not a background set: no warning either.
        let notBackground = changed {
            $0.sets[0].kind = .dance
            $0.sets[0].end = MixSet.End(mode: .stop)
            $0.sets[1].start = MixSet.Start(mode: .atTime, time: "22:00")
        }
        #expect(!codes(notBackground).contains("W711_BACKGROUND_SHORT"))
    }

    @Test func w712DuplicateSetName() {
        let manifest = changed { $0.sets[1].name = " dinner " }
        #expect(issues(manifest).contains { $0.code == "W712_DUPLICATE_SET_NAME" && $0.severity == .warning })
    }

    @Test func w713UnreachableSet() {
        // Dance now stops into Dinner, and Dinner loops, so nothing leads into Cake (which starts after the previous set).
        let manifest = changed { $0.sets[1].end = MixSet.End(mode: .stop, nextSetID: "dinner") }
        let found = issues(manifest).filter { $0.code == "W713_UNREACHABLE" }
        #expect(found.map(\.path) == ["sets[2].start"])
        #expect(found.allSatisfy { $0.severity == .warning })
        // A manual set is always reachable.
        let manual = changed {
            $0.sets[1].end = MixSet.End(mode: .stop, nextSetID: "dinner")
            $0.sets[2].start = MixSet.Start(mode: .manual)
        }
        #expect(!codes(manual).contains("W713_UNREACHABLE"))
    }

    @Test func blocksAreOrderedWithinEachSetOnly() {
        // Dance's block starts "later" than Cake's, but they're in different sets.
        let manifest = changed { $0.sets[1].timeline[0].plannedStart = 500 }
        #expect(!codes(manifest).contains("W301_ORDER"))
        // Inside one set it still warns, and the path names the set.
        let inside = changed {
            $0.sets[1].timeline[0].plannedStart = 500
            $0.sets[1].timeline.append(Block(id: "b-dance-2", name: "Dance 2", plannedStart: 10, entries: [BlockEntry(trackID: "c")]))
        }
        #expect(issues(inside).contains { $0.code == "W301_ORDER" && $0.path == "sets[1].timeline[1].planned_start" })
    }

    @Test func pathsUseSetsWhenThereAreSets() {
        let manifest = changed { $0.sets[1].timeline[0].entries = [] }
        #expect(issues(manifest).contains { $0.code == "E303_EMPTY_BLOCK" && $0.path == "sets[1].timeline[0].entries" })
    }

    @Test func holdPointsLookAcrossAllSets() {
        // "e" is only in the Cake set, which is fine for a hold point.
        let manifest = changed { $0.holdPoints = [HoldPoint(id: "h-e", afterTrackID: "e", atBar: 25, label: "Toast")] }
        #expect(!codes(manifest).contains("E501_NOT_IN_TIMELINE"))
        let missing = changed {
            $0.holdPoints = [HoldPoint(id: "h-x", afterTrackID: "e", atBar: 25, label: "Toast")]
            $0.sets[2].timeline = []
        }
        #expect(codes(missing).contains("E501_NOT_IN_TIMELINE"))
    }
}

// MARK: v1 files

@Suite struct LegacyValidatorTests {
    @Test func v1ManifestGetsNoSetCodes() {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        manifest.version = 1
        let report = Validator().validate(manifest)
        #expect(report.isValid, "\(report.readableText)")
        #expect(!report.issues.contains { $0.code.hasPrefix("E7") || $0.code.hasPrefix("W7") })
    }

    @Test func v1EmptyTimelineIsStillAllowedAndKeepsLegacyPaths() {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        manifest.version = 1
        manifest.timeline[0].entries.append(BlockEntry(trackID: "ghost"))
        let found = Validator().validate(manifest).issues.filter { $0.code == "E304_UNKNOWN_TRACK" }
        #expect(found.map(\.path) == ["timeline[0].entries[2].track_id"])
        manifest.sets[0].timeline = []
        #expect(!Validator().validate(manifest).issues.contains { $0.code == "E701_EMPTY_SET" })
    }
}
