import Foundation
import Testing
@testable import EncoreKit

// MARK: Fixtures

func makeTrack(_ id: String, bpm: Double, camelot: String, vocals: ClosedRange<Int>? = 9...24,
               artist: String? = nil, clean: CleanStatus = .clean, userAdded: Bool = false) -> Track {
    let bars = 32
    let duration = Double(bars * 4) * 60 / bpm
    let grid = Beatgrid.steady(bpm: bpm, duration: duration)
    func t(_ bar: Int) -> Double { grid.downbeats[bar - 1] }
    return Track(
        id: id, title: id.capitalized, artist: artist ?? "Artist \(id)", duration: duration, bpm: bpm, key: "", camelot: camelot,
        energy: 6, genre: "Pop", cleanStatus: clean, userAdded: userAdded, file: "tracks/\(id).flac",
        stems: Stems(instrumental: "stems/\(id)/instrumental.flac"), beatgrid: grid,
        phrases: [Phrase(startBar: 1, bars: 8, label: .intro), Phrase(startBar: 9, bars: 8, label: .verse),
                  Phrase(startBar: 17, bars: 8, label: .chorus), Phrase(startBar: 25, bars: 8, label: .outro)],
        vocalActivity: (1...bars).map { vocals?.contains($0) == true ? 1 : 0 },
        entryCues: [EntryCue(rank: 1, bar: 17, time: t(17), label: "Hook", vocalFree: false),
                    EntryCue(rank: 2, bar: 1, time: t(1), label: "Intro", vocalFree: true),
                    EntryCue(rank: 3, bar: 25, time: t(25), label: "Outro", vocalFree: true)])
}

func makeManifest(_ tracks: [Track]) -> Manifest {
    let transitions = zip(tracks, tracks.dropFirst()).enumerated().map { index, pair in
        Transition(id: "tr-\(index)", from: pair.0.id, to: pair.1.id, technique: .blend, outBar: 25, inBar: 1,
                   lengthBars: 8, reason: "test")
    }
    return Manifest(
        createdBy: CreatedBy(tool: "tests"), event: Event(name: "Test Party", date: "2026-12-20", timezone: "America/Chicago"),
        tracks: Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, $0) }),
        timeline: [Block(id: "b1", name: "Main", plannedStart: 0, entries: tracks.map { BlockEntry(trackID: $0.id) },
                         transitionIDs: transitions.map(\.id))],
        transitions: transitions)
}

// MARK: Camelot

@Suite struct CamelotTests {
    @Test func parses() {
        #expect(Camelot("8A")?.number == 8)
        #expect(Camelot("12b")?.isMajor == true)
        #expect(Camelot("13A") == nil)
        #expect(Camelot("8C") == nil)
    }

    @Test(arguments: [("8A", "8A", true), ("8A", "9A", true), ("8A", "7A", true), ("8A", "8B", true),
                      ("12A", "1A", true), ("8A", "10A", false), ("8A", "9B", false)])
    func compatibility(a: String, b: String, expected: Bool) {
        #expect(Camelot(a)!.isCompatible(with: Camelot(b)!) == expected)
    }
}

// MARK: Skip rule table (B5)

@Suite struct SkipPlannerTests {
    let planner = SkipPlanner()

    @Test func closeTempoAndKeyGivesQuickBlend() throws {
        let a = makeTrack("a", bpm: 124, camelot: "8A"), b = makeTrack("b", bpm: 126, camelot: "9A")
        let plan = try planner.plan(from: a, at: 10.1, to: b, timing: .nextBar)
        #expect(plan.technique == .quickBlend)
        #expect(plan.lengthBars == 2)
        #expect(abs(plan.incomingRate - 124.0 / 126.0) < 0.0001)
        #expect(a.beatgrid.downbeats.contains(plan.startTime))
        #expect(plan.startTime >= 10.1)
    }

    @Test func outgoingVocalsSwitchToInstrumentalAndLandVocalFree() throws {
        let a = makeTrack("a", bpm: 124, camelot: "8A"), b = makeTrack("b", bpm: 124, camelot: "8A")
        let inVerse = try #require(a.time(ofBar: 12))
        let plan = try planner.plan(from: a, at: inVerse - 0.5, to: b, timing: .nextBar)
        #expect(plan.outgoingToInstrumental)
        #expect(plan.landing.vocalFree)
    }

    @Test func keyClashGivesFilterSweep() throws {
        let a = makeTrack("a", bpm: 124, camelot: "8A"), b = makeTrack("b", bpm: 125, camelot: "3B")
        let plan = try planner.plan(from: a, at: 5, to: b, timing: .nextBar)
        #expect(plan.technique == .filterSweep)
        #expect(plan.incomingRate == 1)
    }

    @Test func bigTempoGapGivesEchoOut() throws {
        let a = makeTrack("a", bpm: 128, camelot: "8A"), b = makeTrack("b", bpm: 96, camelot: "8A")
        let plan = try planner.plan(from: a, at: 5, to: b, timing: .phraseEnd)
        #expect(plan.technique == .echoOut)
        #expect(plan.echoFeedback == 0.45)
        #expect(plan.echoBeats == 0.5)
        let phraseStarts = a.phrases.compactMap { a.time(ofBar: $0.startBar) }
        #expect(phraseStarts.contains(plan.startTime))
    }

    @Test func rightNowWithBigGapFadesFromTheBeat() throws {
        let a = makeTrack("a", bpm: 128, camelot: "8A"), b = makeTrack("b", bpm: 96, camelot: "2B")
        let plan = try planner.plan(from: a, at: 7.3, to: b, timing: .nextBeat)
        #expect(plan.technique == .fade) // never a hard cut
        #expect(plan.lengthBars == 1)
        #expect(a.beatgrid.beats.contains(plan.startTime))
    }

    @Test func intoPerformanceFadesAndStartsAtTheTop() throws {
        let a = makeTrack("a", bpm: 128, camelot: "8A"), b = makeTrack("b", bpm: 100, camelot: "8A")
        let plan = try planner.plan(from: a, at: 5, to: b, timing: .nextBar, intoPerformance: true)
        #expect(plan.technique == .fade)
        #expect(plan.landing.bar == 1)
    }

    @Test func fuzzPlansStayOnGrid() {
        let tracks = [makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A"),
                      makeTrack("c", bpm: 98, camelot: "4B"), makeTrack("d", bpm: 140, camelot: "9B")]
        let result = SkipTester(manifest: makeManifest(tracks)).run(count: 500)
        #expect(result.problems.isEmpty, "\(result.problems.prefix(5))")
        #expect(result.techniques.count >= 3)
    }
}

// MARK: Validator

@Suite struct ValidatorTests {
    @Test func validManifestPasses() {
        let manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        let report = Validator().validate(manifest)
        #expect(report.isValid, "\(report.readableText)")
    }

    @Test func transitionOffPhraseIsAnError() {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        manifest.transitions[0].outBar = 23
        let codes = Validator().validate(manifest).errors.map(\.code)
        #expect(codes.contains("E205_PHRASE_BOUNDARY"))
    }

    @Test func missingTransitionAndUnknownTrack() {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        manifest.transitions = []
        manifest.timeline[0].transitionIDs = []
        manifest.timeline[0].entries.append(BlockEntry(trackID: "ghost"))
        let codes = Set(Validator().validate(manifest).errors.map(\.code))
        #expect(codes.contains("E309_MISSING_TRANSITION"))
        #expect(codes.contains("E304_UNKNOWN_TRACK"))
    }

    @Test func cleanRuleAppliesOnlyToAdditions() {
        let explicitPick = makeTrack("a", bpm: 124, camelot: "8A", clean: .explicit, userAdded: true)
        let explicitAddition = makeTrack("b", bpm: 126, camelot: "9A", clean: .explicit, userAdded: false)
        let report = Validator().validate(makeManifest([explicitPick, explicitAddition]))
        let flagged = report.errors.filter { $0.code == "E150_CLEAN_RULE" }.map(\.path)
        #expect(flagged == ["tracks.b.clean_status"])
    }

    @Test func entryCuesMustBeOnTheGrid() {
        var b = makeTrack("b", bpm: 126, camelot: "9A")
        b.entryCues[0].time += 0.3
        b.entryCues.removeLast(2)
        let codes = Set(Validator().validate(makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), b])).errors.map(\.code))
        #expect(codes.contains("E142_ENTRY_CUE_GRID"))
        #expect(codes.contains("E140_ENTRY_CUES"))
    }

    @Test func absolutePathsAreRejected() {
        var a = makeTrack("a", bpm: 124, camelot: "8A")
        a.file = "/Users/someone/Music/a.flac"
        let codes = Validator().validate(makeManifest([a, makeTrack("b", bpm: 126, camelot: "9A")])).errors.map(\.code)
        #expect(codes.contains("E106_RELATIVE_PATH"))
    }

    @Test func stretchLimit() {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 110, camelot: "9A")])
        manifest.transitions[0].tempoPlan = TempoPlan(fromBPM: 124, toBPM: 124)
        #expect(Validator().validate(manifest).errors.map(\.code).contains("E220_STRETCH"))
    }
}

// MARK: Coding, packages and archives

@Suite struct FormatTests {
    @Test func manifestRoundTripsWithSnakeCaseKeys() throws {
        let manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        let data = try EncoreCoding.encoder().encode(manifest)
        let json = String(decoding: data, as: UTF8.self)
        #expect(json.contains("\"hold_points\""))
        #expect(json.contains("\"entry_cues\""))
        #expect(json.contains("\"out_bar\""))
        #expect(!json.contains("holdPoints"))
        #expect(try EncorePackage.decodeManifest(data) == manifest)
    }

    @Test func futureVersionIsRejectedReadably() throws {
        var manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A")])
        manifest.version = 99
        let data = try EncoreCoding.encoder().encode(manifest)
        #expect(throws: EncoreError.unsupportedVersion(99)) { try EncorePackage.decodeManifest(data) }
    }

    @Test func missingFieldErrorNamesThePath() throws {
        let data = Data(#"{"format":"encore","version":1,"created_by":{"tool":"x"}}"#.utf8)
        do {
            _ = try EncorePackage.decodeManifest(data)
            Issue.record("expected an error")
        } catch let EncoreError.invalidManifest(detail) {
            #expect(detail.contains("missing required field"))
        }
    }

    @Test func saveKeepsRollingBackups() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "encore-test-\(UUID().uuidString)/Party.encore")
        var package = try EncorePackage.create(at: dir, manifest: makeManifest([makeTrack("a", bpm: 124, camelot: "8A")]))
        package.manifest.event.name = "Renamed"
        try package.save(backupCount: 3)
        let reloaded = try EncorePackage.load(from: dir)
        #expect(reloaded.manifest.event.name == "Renamed")
        let backups = try FileManager.default.contentsOfDirectory(atPath: dir.appending(path: ".backups").path)
        #expect(backups.count == 1)
    }

    @Test func zipRoundTrip() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "encore-zip-\(UUID().uuidString)")
        let package = try EncorePackage.create(at: root.appending(path: "Party.encore"),
                                               manifest: makeManifest([makeTrack("a", bpm: 124, camelot: "8A")]))
        let payload = Data((0..<10_000).map { UInt8($0 % 251) })
        try payload.write(to: package.url.appending(path: "tracks/a.flac"))
        let archive = root.appending(path: "Party.encorez")
        try ZipArchive.pack(package: package.url, to: archive)
        let unpacked = try ZipArchive.unpack(archive, into: root.appending(path: "out"))
        #expect(unpacked.lastPathComponent == "Party.encore")
        #expect(try Data(contentsOf: unpacked.appending(path: "tracks/a.flac")) == payload)
        #expect(try EncorePackage.load(from: unpacked).manifest == package.manifest)
    }

    @Test func zipRejectsPathTraversal() throws {
        let data = try ZipArchive.write([ZipArchive.Entry(path: "../evil.txt", data: Data("x".utf8))])
        let url = FileManager.default.temporaryDirectory.appending(path: "evil-\(UUID().uuidString).encorez")
        try data.write(to: url)
        #expect(throws: EncoreError.self) { try ZipArchive.unpack(url, into: FileManager.default.temporaryDirectory) }
    }

    @Test func crc32KnownValue() {
        #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
    }

    @Test func diffFindsChangedTransitions() {
        let old = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        var new = old
        new.transitions[0].lengthBars = 16
        let diff = ManifestDiff(old: old, new: new)
        #expect(diff.dirtyTransitions == ["tr-0"])
        #expect(!diff.orderChanged)
        #expect(ManifestDiff(old: old, new: old).isEmpty)
    }

    @Test func scheduleOverlapsTransitions() throws {
        let a = makeTrack("a", bpm: 120, camelot: "8A"), b = makeTrack("b", bpm: 120, camelot: "9A")
        let schedule = MixSchedule(manifest: makeManifest([a, b]))
        let outTime = try #require(a.time(ofBar: 25))
        #expect(abs(schedule.items[1].start - outTime) < 0.001)
        #expect(abs(schedule.totalDuration - (outTime + b.duration)) < 0.001)
    }

    @Test func schemaIsBundled() throws {
        let object = try JSONSerialization.jsonObject(with: EncoreCoding.schemaData()) as? [String: Any]
        #expect(object?["$schema"] as? String != nil)
    }
}

// MARK: Golden demo

@Suite(.serialized) struct DemoTests {
    @Test func demoBuildsValidatesAndSurvivesSkips() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "encore-demo-\(UUID().uuidString)/Cousin's Party.encore")
        let package = try DemoBuilder().build(at: url)
        let report = Validator.validate(package: url)
        #expect(report.isValid, "\(report.readableText)")
        let manifest = package.manifest
        #expect(manifest.tracks.count == 6)
        #expect(manifest.holdPoints.count == 1)
        #expect(manifest.moments.contains { $0.kind == .performance && $0.holdBefore })
        #expect(manifest.moments.contains { $0.kind == .groupDance })
        #expect(manifest.timeline.map(\.name) == ["Dinner", "Bhangra Peak", "Family Dance Medley", "Garba Set", "Cake Cutting"])
        // Three sets: Dinner (loops, −8 dB) → Dance Party (→ Cake Cutting) → Cake Cutting (holds, back to the dance).
        #expect(manifest.version == 2)
        #expect(manifest.orderedSets.map(\.name) == ["Dinner", "Dance Party", "Cake Cutting"])
        #expect(manifest.set(id: "dinner")?.end.mode == .loop)
        #expect(manifest.set(id: "dinner")?.levelDB == -8)
        #expect(manifest.set(id: "dance")?.start.mode == .manual)
        #expect(manifest.set(id: "cake")?.end.mode == .hold)
        #expect(manifest.nextSet(after: "cake")?.id == "dance")
        #expect(report.issues.allSatisfy { !$0.code.hasPrefix("E7") && !$0.code.hasPrefix("W7") })
        #expect(SkipTester(manifest: manifest).run(count: 200).problems.isEmpty)
        let (channels, rate) = try AudioIO.read(url.appending(path: "tracks/saffron-skies.flac"))
        #expect(channels.count == 2)
        #expect(rate == 44_100)
        let peak = channels[0].reduce(Float(0)) { max($0, abs($1)) }
        #expect(peak <= 0.9 && peak > 0.5)
    }
}

// MARK: Mic fade (B4) and renderer (M2)

@Suite struct MicAndRenderTests {
    @Test func micFadeIsEqualPowerAndEndsAtFullVolume() {
        let fader = MicFader()
        #expect(fader.fadeOutGain(at: 0) == 1)
        #expect(fader.fadeOutGain(at: 1.5) < 0.0001)
        #expect(abs(fader.fadeOutGain(at: 0.75) - Float(sqrt(0.5))) < 0.001)
        #expect(fader.fadeInGain(at: 2) == 1)
        #expect(fader.fadeInGain(at: 10) == 1)
    }

    @Test func micFadeHasNoClicks() {
        var buffer = [Float](repeating: 0.8, count: 44_100 * 3)
        let resume = MicFader().applyFadeOut(&buffer, startFrame: 22_050, sampleRate: 44_100)
        let maxStep = zip(buffer, buffer.dropFirst()).map { abs($0 - $1) }.max() ?? 0
        #expect(maxStep < 0.001)
        #expect(resume == 22_050 + 66_150)
        #expect(buffer.last == 0)
    }

    @Test func micButtonTitles() {
        #expect(MicState().buttonTitle == "Mic")
        #expect(MicState(isOn: true, reason: .button).buttonTitle == "Resume Music")
        #expect(MicState(isOn: true, reason: .holdPoint, momentName: "Couple Dance").buttonTitle == "Start Couple Dance")
    }

    @Test func curveLookupStepsOnTheDownbeat() {
        let renderer = MixRenderer()
        let swap = [CurvePoint(0, 1), CurvePoint(0.5, 1), CurvePoint(0.5, 0), CurvePoint(1, 0)]
        #expect(renderer.value(at: 0.49, in: swap) == 1)
        #expect(renderer.value(at: 0.5, in: swap) == 1)
        #expect(renderer.value(at: 0.51, in: swap) == 0)
    }

    @Test func limiterKeepsPeaksUnderTheCeiling() {
        let renderer = MixRenderer()
        var out: [[Float]] = [(0..<44_100).map { Float(sin(Double($0) * 0.05)) * 1.6 }, [Float](repeating: 0, count: 44_100)]
        renderer.limit(&out)
        #expect(out[0].map(abs).max()! <= renderer.ceiling + 0.0001)
    }
}
