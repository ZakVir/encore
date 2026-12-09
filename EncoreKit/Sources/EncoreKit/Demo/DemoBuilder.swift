import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Builds the demo `.encore`: one event with three sets (Dinner background loop at −8 dB → Dance party →
/// Cake cutting, which holds and goes back to the dance party), synthetic tracks named after the design mockups,
/// one hold point, one performance moment and one garba block. Real audio, real skip data.
public struct DemoBuilder {
    public struct Spec: Sendable {
        var id: String
        var title: String
        var artist: String
        var bpm: Double
        var key: String
        var camelot: String
        var rootHz: Double
        var energy: Int
        var genre: String
        var language: String
        var clean: CleanStatus
        var userAdded: Bool
        var hue: Double
    }

    public static let specs: [Spec] = [
        Spec(id: "saffron-skies", title: "Saffron Skies", artist: "Arjun Mehra", bpm: 124, key: "A minor", camelot: "8A",
             rootHz: 55.0, energy: 6, genre: "Bollywood", language: "hi", clean: .clean, userAdded: false, hue: 0.08),
        Spec(id: "golden-hour-bhangra", title: "Golden Hour Bhangra", artist: "Kiran Dhillon", bpm: 126, key: "E minor",
             camelot: "9A", rootHz: 41.2, energy: 7, genre: "Bhangra", language: "pa", clean: .clean, userAdded: false, hue: 0.12),
        Spec(id: "dil-nachda", title: "Dil Nachda", artist: "Your Pick", bpm: 126, key: "G major", camelot: "9B",
             rootHz: 49.0, energy: 8, genre: "Bollywood", language: "hi", clean: .explicit, userAdded: true, hue: 0.92),
        Spec(id: "dhol-diaries", title: "Dhol Diaries", artist: "Sukh Brar", bpm: 127, key: "D major", camelot: "10B",
             rootHz: 36.7, energy: 9, genre: "Bhangra", language: "pa", clean: .clean, userAdded: false, hue: 0.0),
        Spec(id: "chogada-lights", title: "Chogada Lights", artist: "Mira Patel", bpm: 118, key: "B minor", camelot: "10A",
             rootHz: 61.7, energy: 6, genre: "Garba", language: "gu", clean: .clean, userAdded: false, hue: 0.55),
        Spec(id: "raas-rangeela", title: "Raas Rangeela", artist: "Dev Shah", bpm: 124, key: "F# minor", camelot: "11A",
             rootHz: 46.2, energy: 8, genre: "Garba", language: "gu", clean: .clean, userAdded: false, hue: 0.72),
    ]

    public static let bars = 32
    public static let sampleRate = 44_100.0

    public init() {}

    // swiftlint:disable:next function_body_length
    @discardableResult
    public func build(at url: URL) throws -> EncorePackage {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
        let skeleton = Manifest(createdBy: CreatedBy(tool: "encore demo", model: nil, toolVersion: "1.0"),
                                event: Event(name: "Cousin's Party", date: "2026-12-20", timezone: "America/Chicago",
                                             venue: "Community Hall", startTime: "18:00"))
        var package = try EncorePackage.create(at: url, manifest: skeleton)

        var tracks: [String: Track] = [:]
        var rendered: [String: Synth.Rendered] = [:]
        for spec in Self.specs {
            let synth = Synth(spec: spec, bars: Self.bars, sampleRate: Self.sampleRate)
            let audio = synth.render()
            rendered[spec.id] = audio
            try AudioIO.writeFLAC(audio.mix, sampleRate: Self.sampleRate, to: url.appending(path: "tracks/\(spec.id).flac"))
            try fm.createDirectory(at: url.appending(path: "stems/\(spec.id)"), withIntermediateDirectories: true)
            for (name, buffer) in [("vocals", audio.vocals), ("drums", audio.drums), ("bass", audio.bass), ("other", audio.other), ("instrumental", audio.instrumental)] {
                try AudioIO.writeFLAC(buffer, sampleRate: Self.sampleRate, to: url.appending(path: "stems/\(spec.id)/\(name).flac"))
            }
            let track = synth.track(loudness: audio.loudnessLUFS)
            tracks[spec.id] = track
            try write(AnalysisFile(track: track), to: url.appending(path: "analysis/\(spec.id).json"))
            try write(LyricsFile.demo(for: spec, track: track), to: url.appending(path: "lyrics/\(spec.id).json"))
            try write(WaveformFile(rendered: audio, sampleRate: Self.sampleRate), to: url.appending(path: "waveforms/\(spec.id).json"))
            try ArtMaker.writeJPEG(hue: spec.hue, title: spec.title, size: 600, to: url.appending(path: "art/\(spec.id).jpg"))
        }

        // Performance edit: two pieces cut on downbeats, ≤1 beat crossfade, 2 s pre-roll.
        let dil = tracks["dil-nachda"]!, dhol = tracks["dhol-diaries"]!
        let pieceA = (from: dil.time(ofBar: 9)!, to: dil.time(ofBar: 25)!)
        let pieceB = (from: dhol.time(ofBar: 17)!, to: dhol.time(ofBar: 33) ?? dhol.duration)
        let performance = AudioIO.concatenate(
            [AudioIO.slice(rendered["dil-nachda"]!.mix, from: pieceA.from, to: pieceA.to, sampleRate: Self.sampleRate),
             AudioIO.slice(rendered["dhol-diaries"]!.mix, from: pieceB.from, to: pieceB.to, sampleRate: Self.sampleRate)],
            crossfadeSeconds: 60 / dil.bpm / 2, sampleRate: Self.sampleRate)
        try AudioIO.writeFLAC(performance, sampleRate: Self.sampleRate, to: url.appending(path: "segments/m-family.flac"))
        let performanceDuration = Double(performance[0].count) / Self.sampleRate

        func blend(_ id: String, _ from: String, _ to: String, technique: Technique = .blend, bars: Int = 8, reason: String) -> Transition {
            let a = tracks[from]!, b = tracks[to]!
            return Transition(
                id: id, from: from, to: to, technique: technique, outBar: 25, inBar: 1, lengthBars: bars,
                tempoPlan: abs(a.bpm - b.bpm) > 0.1 && technique != .echoOut ? TempoPlan(fromBPM: a.bpm, toBPM: a.bpm, curve: .sCurve, rampBackBars: 16) : nil,
                automation: Curves.standard(for: technique),
                stems: StemChoice(outgoing: .full, incoming: .full), reason: reason,
                qc: QCResult(status: .pass, notes: ["Synthetic demo: no vocals overlap (outro and intro are instrumental)."]),
                locked: false, segmentID: nil, dirty: true)
        }

        let transitions = [
            blend("tr-01", "saffron-skies", "golden-hour-bhangra",
                  reason: "8A → 9A is one step up; a long, quiet blend for dinner."),
            blend("tr-02", "dil-nachda", "dhol-diaries", reason: "9B → 10B, 126 → 127 BPM: a long bass-swap blend lifts the floor."),
            blend("tr-03", "dhol-diaries", "chogada-lights", technique: .echoOut, bars: 4,
                  reason: "127 → 118 BPM is a 7% gap: echo out, then the garba starts clean on its downbeat."),
            blend("tr-04", "chogada-lights", "raas-rangeela", reason: "The garba set builds 118 → 124 BPM with a tight blend."),
            blend("tr-05", "golden-hour-bhangra", "saffron-skies",
                  reason: "Dinner loops: 9A back to 8A with the same long blend, so nobody notices the repeat."),
            blend("tr-06", "raas-rangeela", "saffron-skies", technique: .echoOut, bars: 4,
                  reason: "Out of the garba into the cake cutting: an echo out, then the song starts clean."),
        ]

        var manifest = package.manifest
        manifest.version = Manifest.currentVersion
        manifest.tracks = tracks
        manifest.transitions = transitions
        manifest.sets = [
            MixSet(id: "dinner", name: "Dinner", kind: .background,
                   timeline: [Block(id: "b-dinner", name: "Dinner", plannedStart: 0, energyTarget: 3,
                                    entries: [BlockEntry(trackID: "saffron-skies"), BlockEntry(trackID: "golden-hour-bhangra")],
                                    transitionIDs: ["tr-01"])],
                   start: MixSet.Start(mode: .manual),
                   end: MixSet.End(mode: .loop, loopTransitionID: "tr-05"),
                   levelDB: -8,
                   entry: MixSet.Entry(technique: .fade, timing: .phraseEnd, lengthBars: 4, entryCueRank: 1)),
            MixSet(id: "dance", name: "Dance Party", kind: .dance,
                   timeline: [
                       Block(id: "b-peak", name: "Bhangra Peak", plannedStart: 0, energyTarget: 9,
                             entries: [BlockEntry(trackID: "dil-nachda"), BlockEntry(trackID: "dhol-diaries")],
                             transitionIDs: ["tr-02"]),
                       Block(id: "b-family", name: "Family Dance Medley", kind: .moment, plannedStart: 0,
                             entries: [], momentID: "m-family"),
                       Block(id: "b-garba", name: "Garba Set", plannedStart: 0, energyTarget: 8,
                             entries: [BlockEntry(trackID: "chogada-lights"), BlockEntry(trackID: "raas-rangeela")],
                             transitionIDs: ["tr-04", "tr-06"]),
                   ],
                   holdPoints: ["h-family"], moments: ["m-family", "m-garba"],
                   start: MixSet.Start(mode: .manual),
                   end: MixSet.End(mode: .nextSet, exitTransitionID: "tr-06", nextSetID: "cake"),
                   levelDB: 0,
                   entry: MixSet.Entry(technique: .echoOut, timing: .nextBar, lengthBars: 2, entryCueRank: 1)),
            MixSet(id: "cake", name: "Cake Cutting", kind: .ceremony,
                   timeline: [Block(id: "b-cake", name: "Cake Cutting", plannedStart: 0, energyTarget: 5,
                                    entries: [BlockEntry(trackID: "saffron-skies")])],
                   start: MixSet.Start(mode: .afterPrevious),
                   end: MixSet.End(mode: .hold, nextSetID: "dance", fadeOutSeconds: 3),
                   levelDB: -3,
                   entry: MixSet.Entry(technique: .filterSweep, timing: .phraseEnd, lengthBars: 2, entryCueRank: 1)),
        ]
        manifest.defaultSetOrder = ["dinner", "dance", "cake"]
        manifest.startSetID = "dinner"
        manifest.moments = [
            Moment(id: "m-family", name: "Family Dance Medley", kind: .performance, blockID: "b-family", holdBefore: true,
                   audio: [MomentAudio(file: "segments/m-family.flac", inTime: 0, outTime: performanceDuration)],
                   rules: MomentRules(noTransitionsInside: true, hardStart: true, preRollSeconds: 2, countdown: false,
                                      fadeOutSeconds: 0, after: "chogada-lights"),
                   cueSheet: [CueSheetLine(time: 0, text: "Two-second pause"), CueSheetLine(time: 2, text: "Kids open"),
                              CueSheetLine(time: 2 + (pieceA.to - pieceA.from), text: "Everyone, finale")],
                   performers: ["The cousins", "The aunties"], notes: "Plays exactly as cut. Toasts follow; music waits."),
            Moment(id: "m-garba", name: "Garba Set", kind: .groupDance, blockID: "b-garba", holdBefore: false,
                   audio: [MomentAudio(trackID: "chogada-lights", inTime: 0, outTime: tracks["chogada-lights"]!.duration),
                           MomentAudio(trackID: "raas-rangeela", inTime: 0, outTime: tracks["raas-rangeela"]!.duration)],
                   rules: MomentRules(noTransitionsInside: false, hardStart: false, preRollSeconds: 0),
                   tempoPlan: TempoPlan(fromBPM: 118, toBPM: 124, curve: .linear, rampBackBars: 0),
                   notes: "Builds 118 → 124 BPM; no genre interruptions until the set ends."),
        ]
        manifest.holdPoints = [
            HoldPoint(id: "h-family", afterTrackID: "dhol-diaries", atBar: 25, label: "Before Family Dance Medley",
                      momentID: "m-family", fadeOutSeconds: 2),
        ]
        manifest.recommendations = [
            Recommendation(id: "r-01", title: "Dhol Diaries", artist: "Sukh Brar", version: "Clean", bpmLow: 125, bpmHigh: 128,
                           why: "Bridges 9A to 10B and lifts the floor", star: true, status: .inFolder, blockID: "b-peak"),
            Recommendation(id: "r-02", title: "Punjab Nights", artist: "Harleen Gill", version: "Radio Edit", bpmLow: 126, bpmHigh: 130,
                           why: "Peak energy, everyone knows the hook", star: true, status: .missing, blockID: "b-peak"),
            Recommendation(id: "r-03", title: "Rooftop Giddha", artist: "Mehak & Co.", version: "Intro Clean", bpmLow: 126, bpmHigh: 130,
                           why: "Long intro for a smooth blend", star: false, status: .inFolder, blockID: "b-peak"),
            Recommendation(id: "r-04", title: "Midnight Baraat", artist: "The Lalli Brothers", version: "Clean", bpmLow: 123, bpmHigh: 127,
                           why: "Great reset before the next push", star: false, status: .missing),
        ]
        // Planned starts: seconds from the start of each set's first pass.
        for set in manifest.sets.indices {
            let schedule = MixSchedule(manifest: manifest, setID: manifest.sets[set].id, chain: false)
            for block in manifest.sets[set].timeline.indices {
                let id = manifest.sets[set].timeline[block].id
                manifest.sets[set].timeline[block].plannedStart = schedule.items.first { $0.blockID == id }?.start ?? 0
            }
        }
        manifest.render = RenderInfo(loudnessTargetLUFS: -9, truePeakCeilingDBTP: -1, sampleRate: Int(Self.sampleRate),
                                     validSegments: ["m-family"],
                                     segmentChain: [])
        package.manifest = manifest
        try package.save(backupCount: 0)

        // Brief, reports, thumbnail.
        try write(DemoBrief(manifest: manifest), to: url.appending(path: "brief.json"))
        let report = Validator(packageURL: url).validate(manifest)
        try write(report, to: url.appending(path: "reports/qc.json"))
        try ("# DJ notes\n\nSynthetic demo mix generated by `encore demo`. Every track is 32 bars: "
            + "intro (1–8, instrumental), verse (9–16), chorus (17–24), outro (25–32, instrumental).\n")
            .write(to: url.appending(path: "reports/notes.md"), atomically: true, encoding: .utf8)
        try ArtMaker.writeThumbnail(hues: Self.specs.map(\.hue), title: manifest.event.name, to: url.appending(path: "thumbnail.png"))
        return package
    }

    private func write(_ value: some Encodable, to url: URL) throws {
        try EncoreCoding.encoder().encode(value).write(to: url, options: .atomic)
    }
}

// MARK: - Supporting files

struct AnalysisFile: Codable {
    var trackID: String
    var bpm: Double
    var camelot: String
    var loudnessLUFS: Double?
    var beatgrid: Beatgrid
    var phrases: [Phrase]
    var vocalActivity: [Double]
    var energyPerBar: [Double]

    enum CodingKeys: String, CodingKey {
        case bpm, camelot, beatgrid, phrases
        case trackID = "track_id"
        case loudnessLUFS = "loudness_lufs"
        case vocalActivity = "vocal_activity"
        case energyPerBar = "energy_per_bar"
    }

    init(track: Track) {
        trackID = track.id
        bpm = track.bpm
        camelot = track.camelot
        loudnessLUFS = track.loudnessLUFS
        beatgrid = track.beatgrid
        phrases = track.phrases
        vocalActivity = track.vocalActivity
        energyPerBar = track.phrases.flatMap { phrase in
            Array(repeating: phrase.label == .chorus ? 0.9 : phrase.label == .verse ? 0.7 : 0.5, count: phrase.bars)
        }
    }
}

/// `lyrics/<id>.json`: timed lines, with profanity spans.
public struct LyricsFile: Codable, Sendable {
    public struct Line: Codable, Sendable {
        public var start: Double
        public var end: Double
        public var text: String
        public var profanity: [Span]
    }

    public struct Span: Codable, Sendable {
        /// Character range in `text`.
        public var location: Int
        public var length: Int
    }

    public var trackID: String
    public var language: String
    public var lines: [Line]

    enum CodingKeys: String, CodingKey {
        case language, lines
        case trackID = "track_id"
    }

    static func demo(for spec: DemoBuilder.Spec, track: Track) -> LyricsFile {
        let words = [
            "Lights come up over the city", "Hands in the air, we're not going home", "Every heartbeat sounds like a drum",
            "Dance with me under the saffron sky", "Turn it up, the night is young", "Sing it louder, everybody now",
            "Golden hour, golden hour", "We were made for nights like this",
        ]
        var lines: [Line] = []
        for (index, bar) in stride(from: 9, through: 23, by: 2).enumerated() {
            guard let start = track.time(ofBar: bar), let end = track.time(ofBar: bar + 2) else { continue }
            var text = words[index % words.count]
            var spans: [Span] = []
            if spec.clean == .explicit, index == 3 {
                text = "Dance like you don't give a damn"
                spans = [Span(location: 26, length: 4)]
            }
            lines.append(Line(start: start, end: end, text: text, profanity: spans))
        }
        return LyricsFile(trackID: spec.id, language: spec.language, lines: lines)
    }
}

/// `waveforms/<id>.json`: ~100 peaks per second plus 3-band values, for fast drawing.
public struct WaveformFile: Codable, Sendable {
    public var trackID: String?
    public var pointsPerSecond: Int
    public var peaks: [Float]
    public var low: [Float]
    public var mid: [Float]
    public var high: [Float]

    enum CodingKeys: String, CodingKey {
        case peaks, low, mid, high
        case trackID = "track_id"
        case pointsPerSecond = "points_per_second"
    }

    init(rendered: Synth.Rendered, sampleRate: Double, pointsPerSecond: Int = 100) {
        trackID = nil
        self.pointsPerSecond = pointsPerSecond
        let hop = Int(sampleRate) / pointsPerSecond
        func envelope(_ buffer: [Float]) -> [Float] {
            stride(from: 0, to: buffer.count, by: hop).map { start in
                var peak: Float = 0
                for i in start..<min(start + hop, buffer.count) { peak = max(peak, abs(buffer[i])) }
                return (peak * 1000).rounded() / 1000
            }
        }
        peaks = envelope(rendered.mix[0])
        low = envelope(zip(rendered.bass[0], rendered.drums[0]).map { $0 + $1 * 0.6 })
        mid = envelope(zip(rendered.vocals[0], rendered.other[0]).map(+))
        high = envelope(rendered.drums[0].map { $0 * 0.4 })
    }
}

struct DemoBrief: Codable {
    var event: Event
    var genres: [String: Double]
    var yourSongs: [String]
    var dances: [String]
    var rules: Rules

    enum CodingKeys: String, CodingKey {
        case event, genres, dances, rules
        case yourSongs = "your_songs"
    }

    init(manifest: Manifest) {
        event = manifest.event
        genres = ["Bollywood": 0.35, "Bhangra": 0.35, "Garba": 0.2, "Hip-Hop": 0.1]
        yourSongs = ["Dil Nachda — Your Pick"]
        dances = ["Family Dance Medley · performance · Dil Nachda + Dhol Diaries · after the warm-up · hold before"]
        rules = manifest.rules
    }
}

enum Curves {
    static func standard(for technique: Technique) -> [String: [CurvePoint]] {
        switch technique {
        case .echoOut:
            [AutomationLane.volOut.rawValue: [CurvePoint(0, 1), CurvePoint(0.5, 0.6), CurvePoint(1, 0)],
             AutomationLane.volIn.rawValue: [CurvePoint(0, 0), CurvePoint(0.5, 0.2), CurvePoint(1, 1)],
             AutomationLane.fxSend.rawValue: [CurvePoint(0, 0), CurvePoint(0.4, 0.8), CurvePoint(1, 0.8)],
             AutomationLane.echoFeedback.rawValue: [CurvePoint(0, 0.45), CurvePoint(1, 0.45)],
             AutomationLane.lpOut.rawValue: [CurvePoint(0, 1), CurvePoint(1, 0.2)]]
        default:
            [AutomationLane.volOut.rawValue: [CurvePoint(0, 1), CurvePoint(0.75, 0.9), CurvePoint(1, 0)],
             AutomationLane.volIn.rawValue: [CurvePoint(0, 0), CurvePoint(0.25, 0.8), CurvePoint(1, 1)],
             AutomationLane.lowOut.rawValue: [CurvePoint(0, 1), CurvePoint(0.5, 1), CurvePoint(0.5, 0), CurvePoint(1, 0)],
             AutomationLane.lowIn.rawValue: [CurvePoint(0, 0), CurvePoint(0.5, 0), CurvePoint(0.5, 1), CurvePoint(1, 1)],
             AutomationLane.hpIn.rawValue: [CurvePoint(0, 0.6), CurvePoint(0.5, 0.6), CurvePoint(0.5, 0), CurvePoint(1, 0)]]
        }
    }
}
