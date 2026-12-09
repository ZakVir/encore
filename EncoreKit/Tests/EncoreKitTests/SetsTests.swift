import Foundation
import Testing
@testable import EncoreKit

// MARK: Fixtures

/// Three sets over five tracks: dinner (a, b; loops b→a, −8 dB) → dance (c, d; next_set into cake via d→e) →
/// cake (e; holds, then back to dance).
func makeSetsManifest() -> Manifest {
    let tracks = [makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 124, camelot: "9A"),
                  makeTrack("c", bpm: 126, camelot: "9A"), makeTrack("d", bpm: 126, camelot: "10A"),
                  makeTrack("e", bpm: 124, camelot: "10A")]
    func tr(_ id: String, _ from: String, _ to: String, _ technique: Technique = .blend, bars: Int = 8) -> Transition {
        Transition(id: id, from: from, to: to, technique: technique, outBar: 25, inBar: 1, lengthBars: bars, reason: "test")
    }
    let transitions = [tr("ab", "a", "b"), tr("ba", "b", "a"), tr("cd", "c", "d"), tr("de", "d", "e", .echoOut, bars: 4)]
    let sets = [
        MixSet(id: "dinner", name: "Dinner", kind: .background,
               timeline: [Block(id: "b-dinner", name: "Dinner", plannedStart: 0,
                                entries: [BlockEntry(trackID: "a"), BlockEntry(trackID: "b")], transitionIDs: ["ab"])],
               end: MixSet.End(mode: .loop, loopTransitionID: "ba"), levelDB: -8,
               entry: MixSet.Entry(technique: .fade, timing: .phraseEnd, lengthBars: 4)),
        MixSet(id: "dance", name: "Dance", kind: .dance,
               timeline: [Block(id: "b-dance", name: "Dance", plannedStart: 0,
                                entries: [BlockEntry(trackID: "c"), BlockEntry(trackID: "d")], transitionIDs: ["cd", "de"])],
               end: MixSet.End(mode: .nextSet, exitTransitionID: "de", nextSetID: "cake"),
               entry: MixSet.Entry(technique: .echoOut, timing: .nextBar, lengthBars: 2, entryCueRank: 2)),
        MixSet(id: "cake", name: "Cake", kind: .ceremony,
               timeline: [Block(id: "b-cake", name: "Cake", plannedStart: 0, entries: [BlockEntry(trackID: "e")])],
               start: MixSet.Start(mode: .afterPrevious), end: MixSet.End(mode: .hold, nextSetID: "dance"), levelDB: -3),
    ]
    return Manifest(createdBy: CreatedBy(tool: "tests"),
                    event: Event(name: "Sets Party", date: "2026-12-20", timezone: "America/Chicago", startTime: "18:00"),
                    tracks: Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) }),
                    sets: sets, defaultSetOrder: ["dinner", "dance", "cake"], startSetID: "dinner",
                    transitions: transitions)
}

// MARK: Format

@Suite struct SetFormatTests {
    @Test func v1LoadsAsOneMainSetAndSavesBackAsV1() throws {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 124, camelot: "9A")])
        manifest.version = 1
        let data = try EncoreCoding.encoder().encode(manifest)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains("\"timeline\""))
        #expect(!json.contains("\"sets\""))
        let decoded = try EncorePackage.decodeManifest(data)
        #expect(decoded.sets.count == 1)
        #expect(decoded.sets[0].id == "main")
        #expect(decoded.sets[0].name == "Main")
        #expect(decoded.sets[0].kind == .dance)
        #expect(decoded.timeline == manifest.timeline)
        #expect(decoded == manifest)
    }

    @Test func v1PlaysExactlyAsBefore() throws {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 124, camelot: "9A"),
                                     makeTrack("c", bpm: 124, camelot: "9A")])
        manifest.version = 1
        let items = MixSchedule(manifest: manifest).items
        #expect(items.map(\.trackID) == ["a", "b", "c"])
        #expect(items.allSatisfy { $0.setID == "main" && $0.endFadeSeconds == nil && $0.loopSetID == nil })
        // b enters at a's bar 25 and overlaps it for 8 bars.
        let a = manifest.tracks["a"]!
        #expect(abs(items[1].start - a.time(ofBar: 25)!) < 0.001)
        #expect(abs(items[0].end - (items[1].start + 8 * 4 * 60 / 124)) < 0.001)
    }

    @Test func v2RoundTripsSets() throws {
        let manifest = makeSetsManifest()
        let data = try EncoreCoding.encoder().encode(manifest)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains("\"sets\""))
        #expect(json.contains("\"level_db\""))
        #expect(json.contains("\"loop_transition_id\""))
        #expect(!json.contains("\"timeline\" :") || json.contains("\"sets\""))
        #expect(try EncorePackage.decodeManifest(data) == manifest)
    }

    @Test func setDefaultsWhenFieldsAreMissing() throws {
        let data = Data(#"{"id":"x","name":"X","timeline":[]}"#.utf8)
        let set = try JSONDecoder().decode(MixSet.self, from: data)
        #expect(set.kind == .custom)
        #expect(set.start.mode == .manual)
        #expect(set.end.mode == .stop)
        #expect(set.levelDB == 0)
        #expect(set.entry == MixSet.Entry())
    }

    @Test func orderAndNextSet() {
        let manifest = makeSetsManifest()
        #expect(manifest.orderedSets.map(\.id) == ["dinner", "dance", "cake"])
        #expect(manifest.startSet?.id == "dinner")
        #expect(manifest.nextSet(after: "dinner")?.id == "dance")
        #expect(manifest.nextSet(after: "cake")?.id == "dance") // next_set_id wins
        #expect(manifest.setID(forTrack: "e") == "cake")
        #expect(manifest.timeline.map(\.id) == ["b-dinner", "b-dance", "b-cake"])
    }
}

// MARK: Schedule chain

@Suite struct SetScheduleTests {
    @Test func loopSetEndsAfterOnePassFlaggedToLoop() {
        let items = MixSchedule(manifest: makeSetsManifest(), setID: "dinner").items
        #expect(items.map(\.trackID) == ["a", "b"])
        #expect(items.last?.loopSetID == "dinner")
        #expect(items.allSatisfy { $0.setID == "dinner" })
    }

    @Test func loopPassOverlapsThroughTheLoopTransition() {
        let manifest = makeSetsManifest()
        let first = MixSchedule(manifest: manifest, setID: "dinner").items
        let result = MixSchedule.loopPass(manifest: manifest, setID: "dinner", after: first[1])
        #expect(result.pass.map(\.trackID) == ["a", "b"])
        let b = manifest.tracks["b"]!
        // a re-enters at b's bar 25 (the loop transition's out_bar)...
        #expect(abs(result.pass[0].start - (first[1].start + b.time(ofBar: 25)! - first[1].trackFrom)) < 0.001)
        // ...and b now ends where the 8-bar overlap ends.
        #expect(abs(result.last.end - (result.pass[0].start + 8 * 4 * 60 / 124)) < 0.001)
        #expect(result.last.loopSetID == nil)
        #expect(result.pass.last?.loopSetID == "dinner")
        #expect(Set((first + result.pass).map(\.id)).count == 4) // ids stay unique
    }

    @Test func nextSetAppendsThroughTheExitTransitionThenHolds() {
        let manifest = makeSetsManifest()
        let items = MixSchedule(manifest: manifest, setID: "dance").items
        #expect(items.map(\.trackID) == ["c", "d", "e"])
        #expect(items.map(\.setID) == ["dance", "dance", "cake"])
        let d = manifest.tracks["d"]!
        // e enters at d's bar 25 through the 4-bar exit transition.
        #expect(abs(items[2].start - (items[1].start + d.time(ofBar: 25)! - items[1].trackFrom)) < 0.001)
        // Cake ends with hold: a fade, a wait, then "Start Dance".
        #expect(items[2].holdAt == items[2].end)
        #expect(items[2].holdNextSetID == "dance")
        #expect(items[2].endFadeSeconds == 2)
        #expect(!items[2].stopsAfter)
    }

    @Test func stopIntoManualSetEndsTheChain() {
        var manifest = makeSetsManifest()
        manifest.sets[1].end = MixSet.End(mode: .stop)
        manifest.sets[2].start = MixSet.Start(mode: .manual)
        let items = MixSchedule(manifest: manifest, setID: "dance").items
        #expect(items.map(\.trackID) == ["c", "d"])
        #expect(items.last?.stopsAfter == true)
        #expect(items.last?.endFadeSeconds == 2)
    }

    @Test func stopIntoAfterPreviousContinuesWithoutOverlap() {
        var manifest = makeSetsManifest()
        manifest.sets[1].end = MixSet.End(mode: .stop, fadeOutSeconds: 3)
        let items = MixSchedule(manifest: manifest, setID: "dance").items
        #expect(items.map(\.trackID) == ["c", "d", "e"])
        #expect(items[1].stopsAfter == false)
        #expect(items[1].endFadeSeconds == 3)
        #expect(abs(items[2].start - items[1].end) < 0.001) // starts after the fade, no overlap
    }

    @Test func setHoldPointsOnlyApplyInTheirSet() {
        var manifest = makeSetsManifest()
        manifest.holdPoints = [HoldPoint(id: "h-a", afterTrackID: "a", atBar: 25, label: "Toast")]
        manifest.sets[1].holdPoints = []               // dance claims no hold points
        manifest.sets[1].timeline[0].entries.insert(BlockEntry(trackID: "a"), at: 0)
        let dinner = MixSchedule(manifest: manifest, setID: "dinner").items
        let dance = MixSchedule(manifest: manifest, setID: "dance", chain: false).items
        #expect(dinner.first?.holdPointID == "h-a")    // nil list: v1 behaviour, applies
        #expect(dance.first?.holdPointID == nil)        // listed (empty): doesn't
    }
}

// MARK: Set changes

@Suite struct SetChangePlannerTests {
    let planner = SetChangePlanner()

    @Test func usesTheTargetSetsEntry() throws {
        let manifest = makeSetsManifest()
        // From dinner (a, mid-verse) to dance: echo out, 2 bars, next bar, entry cue rank 2 of c (the intro).
        let plan = try planner.plan(manifest: manifest, from: "a", at: 20, toSet: "dance")
        #expect(plan.toTrackID == "c")
        #expect(plan.technique == .echoOut)
        #expect(plan.lengthBars == 2)
        #expect(plan.timing == .nextBar)
        #expect(plan.landing.rank == 2)
        #expect(plan.landing.label == "Intro")
        #expect(plan.echoBeats != nil)
        let a = manifest.tracks["a"]!
        #expect(a.beatgrid.downbeats.contains { abs($0 - plan.startTime) < 0.0001 }) // quantised to a bar
        #expect(plan.startTime > 20)
    }

    @Test func phraseEndTimingLandsOnAPhraseStart() throws {
        let manifest = makeSetsManifest()
        let plan = try planner.plan(manifest: manifest, from: "c", at: 20, toSet: "dinner")
        #expect(plan.technique == .fade)
        #expect(plan.timing == .phraseEnd)
        let c = manifest.tracks["c"]!
        let phraseStarts = c.phrases.compactMap { c.time(ofBar: $0.startBar) }
        #expect(phraseStarts.contains { abs($0 - plan.startTime) < 0.0001 })
    }

    @Test func nowTimingQuantisesToTheBeatAndCutIsOneBeat() throws {
        var manifest = makeSetsManifest()
        manifest.sets[1].entry = MixSet.Entry(technique: .cut, timing: .now, lengthBars: 4, entryCueRank: 1)
        let plan = try planner.plan(manifest: manifest, from: "a", at: 20.1, toSet: "dance")
        #expect(plan.timing == .nextBeat)
        #expect(plan.technique == .cut)
        #expect(plan.lengthBars == 0.25)
        let a = manifest.tracks["a"]!
        #expect(a.beatgrid.beats.contains { abs($0 - plan.startTime) < 0.0001 })
    }

    @Test func timingOverrideWins() throws {
        let plan = try planner.plan(manifest: makeSetsManifest(), from: "a", at: 20, toSet: "dance", timing: .phraseEnd)
        #expect(plan.timing == .phraseEnd)
    }

    @Test func missingRankFallsBackToTheNearestLowerRank() {
        let track = makeTrack("x", bpm: 120, camelot: "8A")
        #expect(SetChangePlanner.cue(rank: 9, in: track)?.rank == 3)
        #expect(SetChangePlanner.cue(rank: 1, in: track)?.rank == 1)
    }
}

// MARK: Timed sets

@Suite struct SetSchedulerTests {
    func timedManifest() -> Manifest {
        var manifest = makeSetsManifest()
        manifest.sets[1].start = MixSet.Start(mode: .atTime, time: "20:15")
        return manifest
    }

    @Test func dateIsLocalToTheEventTimezone() throws {
        let manifest = timedManifest()
        let date = try #require(SetScheduler.date(of: "20:15", event: manifest.event))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        // 20:15 in Chicago on 2026-12-20 (CST, UTC−6) is 02:15 UTC the next day.
        #expect(calendar.component(.hour, from: date) == 2)
        #expect(calendar.component(.minute, from: date) == 15)
        #expect(calendar.component(.day, from: date) == 21)
    }

    @Test func countdownThenDue() throws {
        let manifest = timedManifest()
        let fire = try #require(SetScheduler.date(of: "20:15", event: manifest.event))
        let scheduler = SetScheduler()
        #expect(scheduler.check(manifest: manifest, now: fire.addingTimeInterval(-120), currentSetID: "dinner").upcoming == nil)
        let soon = scheduler.check(manifest: manifest, now: fire.addingTimeInterval(-30), currentSetID: "dinner")
        #expect(soon.upcoming == SetScheduler.Upcoming(setID: "dance", fireDate: fire))
        #expect(soon.due == nil)
        #expect(scheduler.check(manifest: manifest, now: fire.addingTimeInterval(1), currentSetID: "dinner").due == "dance")
        // Already in that set, or far too late: nothing.
        #expect(scheduler.check(manifest: manifest, now: fire.addingTimeInterval(1), currentSetID: "dance").due == nil)
        #expect(scheduler.check(manifest: manifest, now: fire.addingTimeInterval(3600), currentSetID: "dinner").due == nil)
    }

    @Test func postponeAddsFiveMinutesAndCancelStopsIt() throws {
        let manifest = timedManifest()
        let fire = try #require(SetScheduler.date(of: "20:15", event: manifest.event))
        var scheduler = SetScheduler()
        scheduler.postpone("dance", event: manifest.event, set: manifest.set(id: "dance"), now: fire.addingTimeInterval(-20))
        #expect(scheduler.fireDate(of: manifest.set(id: "dance")!, event: manifest.event) == fire.addingTimeInterval(300))
        #expect(scheduler.check(manifest: manifest, now: fire.addingTimeInterval(1), currentSetID: "dinner").due == nil)
        #expect(scheduler.check(manifest: manifest, now: fire.addingTimeInterval(301), currentSetID: "dinner").due == "dance")
        scheduler.cancelled.insert("dance")
        #expect(scheduler.check(manifest: manifest, now: fire.addingTimeInterval(301), currentSetID: "dinner").due == nil)
    }
}

// MARK: Set level

@Suite struct SetGainTests {
    @Test func rampsAcrossAnOverlapBetweenSets() {
        let items = [MixSchedule.Item(trackID: "a", blockID: "x", start: 0, end: 60, trackFrom: 0, setID: "dinner"),
                     MixSchedule.Item(trackID: "c", blockID: "y", start: 50, end: 120, trackFrom: 0, setID: "dance")]
        let levels = ["dinner": -8.0, "dance": 0.0]
        #expect(SetGain.targetDB(at: 10, items: items, levels: levels) == -8)
        #expect(abs(SetGain.targetDB(at: 55, items: items, levels: levels) - -4) < 0.001)
        #expect(SetGain.targetDB(at: 90, items: items, levels: levels) == 0)
    }

    @Test func neverJumps() {
        // A hard cut between sets 8 dB apart, ticked at 120 Hz.
        let items = [MixSchedule.Item(trackID: "a", blockID: "x", start: 0, end: 10, trackFrom: 0, setID: "dance"),
                     MixSchedule.Item(trackID: "b", blockID: "y", start: 10, end: 20, trackFrom: 0, setID: "dinner")]
        let levels = ["dinner": -8.0, "dance": 0.0]
        var level = 0.0
        var biggest = 0.0
        for tick in 0..<(20 * 120) {
            let time = Double(tick) / 120
            let next = SetGain.step(from: level, to: SetGain.targetDB(at: time, items: items, levels: levels), dt: 1.0 / 120)
            biggest = max(biggest, abs(next - level))
            level = next
        }
        #expect(biggest <= SetGain.maxDBPerSecond / 120 + 1e-9)
        #expect(abs(level - -8) < 0.001)
    }
}

// MARK: Set-change audio checks

@Suite struct SetChangeAnalysisTests {
    func result(_ samples: [Float], sourceJump: [Float]) -> SetChangeRenderer.Result {
        SetChangeRenderer.Result(channels: [samples, samples], sampleRate: 44_100, changeStart: 0, incomingAt: 0, outgoingEnd: 0,
                                 audibleEnd: Double(samples.count) / 44_100, designedSilence: nil, technique: .cut,
                                 fromSetID: "a", toSetID: "b", fromTrackID: "x", toTrackID: "y", fromLevelDB: 0, toLevelDB: 0,
                                 minLevelDB: 0, maxLevelDB: 0, changeMixTime: 0, sourceJump: sourceJump)
    }

    @Test func aDrumHitInTheSourceIsNotAClick() {
        // A sharp step that the source itself takes.
        let samples: [Float] = (0..<4_410).map { $0 < 2_000 ? 0 : 0.7 }
        var jumps = [Float](repeating: 0, count: samples.count)
        jumps[2_000] = 0.7
        #expect(!SetChangeRenderer.Analysis(result(samples, sourceJump: jumps)).hasClick)
    }

    @Test func anAbruptCutIsAClick() {
        // Loud audio cut to zero with no fade, where the source keeps going smoothly.
        let samples: [Float] = (0..<4_410).map { $0 < 2_000 ? 0.6 : 0 }
        let analysis = SetChangeRenderer.Analysis(result(samples, sourceJump: [Float](repeating: 0.001, count: samples.count)))
        #expect(analysis.hasClick)
    }
}
