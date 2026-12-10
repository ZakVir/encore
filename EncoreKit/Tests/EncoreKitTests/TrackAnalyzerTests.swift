import Foundation
import Testing
@testable import EncoreKit

// MARK: Helpers

/// A mono click track: a short decaying 1 kHz burst on every beat.
private func clickTrack(bpm: Double, seconds: Double, offset: Double, sampleRate: Double = 44_100) -> [Float] {
    let count = Int(sampleRate * seconds)
    var samples = [Float](repeating: 0, count: count)
    let period = 60 / bpm
    let length = Int(0.04 * sampleRate)
    var t = offset
    while t < seconds - 0.1 {
        let start = Int(t * sampleRate)
        for i in 0..<length where start + i < count {
            let s = Double(i) / sampleRate
            samples[start + i] = Float(0.8 * sin(2 * Double.pi * 1_000 * s) * exp(-s * 150))
        }
        t += period
    }
    return samples
}

/// The E1xx (track data) errors the validator finds for a manifest holding only `track`.
private func trackErrors(_ track: Track) -> [ValidationIssue] {
    Validator().validate(makeManifest([track])).errors.filter { $0.code.hasPrefix("E1") }
}

// MARK: Tests

@Suite(.serialized) struct TrackAnalyzerTests {
    @Test(arguments: [("A minor", "8A"), ("C major", "8B"), ("E minor", "9A"), ("F# minor", "11A"), ("Db major", "3B"),
                      ("Bb minor", "3A"), ("Gb major", "2B"), ("C# minor", "12A"), ("G# minor", "1A"), ("Eb minor", "2A"),
                      ("D# minor", "2A"), ("B major", "1B"), ("F major", "7B")])
    func camelotCodes(key: String, expected: String) {
        #expect(TrackAnalyzer.camelot(forKey: key) == expected)
    }

    @Test func unknownKeysGiveNil() {
        #expect(TrackAnalyzer.camelot(forKey: "H minor") == nil)
        #expect(TrackAnalyzer.camelot(forKey: "A") == nil)
        #expect(TrackAnalyzer.camelot(forKey: "A dorian") == nil)
        #expect(TrackAnalyzer.camelot(forKey: "") == nil)
    }

    @Test func fileNamesSplitIntoArtistAndTitle() {
        let named = TrackAnalyzer.nameParts(fromFileName: "Arijit Singh - Tum Hi Ho")
        #expect(named.artist == "Arijit Singh")
        #expect(named.title == "Tum Hi Ho")
        let plain = TrackAnalyzer.nameParts(fromFileName: "Just_A_Title")
        #expect(plain.artist == nil)
        #expect(plain.title == "Just A Title")
        #expect(TrackAnalyzer.nameParts(fromFileName: "01 - Intro").artist == nil)
    }

    @Test func clickTrackAt120BPM() throws {
        let offset = 0.25
        let samples = clickTrack(bpm: 120, seconds: 60, offset: offset)
        let result = TrackAnalyzer().analyze(channels: [samples], sampleRate: 44_100, id: "click", title: "Click",
                                             artist: "Test", file: "tracks/click.wav")
        let track = result.track
        #expect(abs(track.bpm - 120) <= 0.5, "bpm \(track.bpm)")
        #expect(track.bpmConfidence > 0.3, "confidence \(track.bpmConfidence)")
        #expect(abs(track.duration - 60) < 0.01)
        #expect(track.beatgrid.beats.count > 100)
        // Every beat sits on a click (within 30 ms), whichever click starts the bars.
        let misplaced = track.beatgrid.beats.filter { beat in
            let position = (beat - offset) / 0.5
            return abs(position - position.rounded()) * 0.5 > 0.03
        }
        #expect(misplaced.isEmpty, "beats off the clicks: \(misplaced.prefix(5))")
        #expect((3...5).contains(track.entryCues.count))
        #expect(track.vocalActivity.count == track.barCount)
        #expect(track.cleanStatus == .suspect)
        #expect(track.userAdded && !track.mustPlay)
        #expect(track.genre == "Unknown" && track.language == "und")
        #expect(track.file == "tracks/click.wav")
        let errors = trackErrors(track)
        #expect(errors.isEmpty, "\(errors)")
        let warnings = Validator().validate(makeManifest([track])).warnings.filter { $0.code == "W113_BPM_GRID" }
        #expect(warnings.isEmpty, "\(warnings)")
        let waveform = try #require(result.waveform)
        #expect(abs(waveform.peaks.count - 6_000) <= 2)
        #expect(waveform.pointsPerSecond == 100)
        #expect(waveform.peaks.max() == 1)
    }

    @Test func silenceStillGivesAValidTrack() {
        let silence = [Float](repeating: 0, count: 44_100 * 30)
        let result = TrackAnalyzer().analyze(channels: [silence, silence], sampleRate: 44_100, id: "quiet", title: "Quiet",
                                             artist: "Nobody", file: "tracks/quiet.wav")
        let track = result.track
        #expect((40...220).contains(track.bpm))
        #expect((1...10).contains(track.energy))
        #expect(Camelot(track.camelot) != nil)
        let errors = trackErrors(track)
        #expect(errors.isEmpty, "\(errors)")
    }

    @Test func tooShortAndUnreadableFilesThrow() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "encore-analyzer-short-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let short = directory.appending(path: "Short Song.flac")
        let tone = (0..<(44_100 * 10)).map { Float(0.3 * sin(2 * Double.pi * 440 * Double($0) / 44_100)) }
        try AudioIO.writeFLAC([tone], sampleRate: 44_100, to: short)
        #expect(throws: TrackAnalyzerError.self) { try TrackAnalyzer().analyze(url: short, id: "short") }

        let garbage = directory.appending(path: "not audio.mp3")
        try Data("this is not audio".utf8).write(to: garbage)
        #expect(throws: TrackAnalyzerError.self) { try TrackAnalyzer().analyze(url: garbage, id: "garbage") }
    }

    /// Analyses the six synthetic demo songs (built once; the demo takes about a minute) and compares them with what
    /// the demo manifest says. The demo synth plays a major triad on every root, even for its "minor" specs, so
    /// "same tonic" counts as a key match as well as an exact Camelot match.
    @Test func demoSongsAreMarkedLikeTheirManifest() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "encore-analyzer-\(UUID().uuidString)")
        let url = root.appending(path: "Demo.encore")
        defer { try? FileManager.default.removeItem(at: root) }
        let package = try DemoBuilder().build(at: url)

        var keyMatches = 0
        var exactMatches = 0
        var report: [String] = []
        for spec in DemoBuilder.specs {
            let expected = try #require(package.manifest.tracks[spec.id])
            let analysed = try TrackAnalyzer().analyze(url: url.appending(path: "tracks/\(spec.id).flac"), id: spec.id)
            let track = analysed.track

            #expect(abs(track.bpm - expected.bpm) <= 1.5, "\(spec.id): bpm \(track.bpm), expected \(expected.bpm)")
            let firstDownbeat = try #require(track.beatgrid.downbeats.first, "\(spec.id): no downbeats")
            let expectedFirst = try #require(expected.beatgrid.downbeats.first)
            #expect(abs(firstDownbeat - expectedFirst) <= 0.06, "\(spec.id): first downbeat \(firstDownbeat), expected \(expectedFirst)")
            #expect(abs(track.barCount - expected.barCount) <= 1, "\(spec.id): \(track.barCount) bars, expected \(expected.barCount)")
            #expect(track.vocalActivity.count == track.barCount)
            #expect(track.vocalActivity.allSatisfy { (0...1).contains($0) })
            #expect(track.phrases.first?.startBar == 1)
            #expect(track.phrases.first?.label == .intro)
            #expect((3...5).contains(track.entryCues.count), "\(spec.id): \(track.entryCues.count) entry cues")
            #expect(track.cue("mix_in")?.bar == 1)
            #expect((1...10).contains(track.energy))
            if let measured = track.loudnessLUFS, let wanted = expected.loudnessLUFS {
                #expect(abs(measured - wanted) < 0.5, "\(spec.id): loudness \(measured), expected \(wanted)")
            }
            let errors = trackErrors(track)
            #expect(errors.isEmpty, "\(spec.id): \(errors)")
            let driftWarnings = Validator().validate(makeManifest([track])).warnings.filter { $0.code == "W113_BPM_GRID" }
            #expect(driftWarnings.isEmpty, "\(spec.id): \(driftWarnings)")

            let waveform = try #require(analysed.waveform)
            #expect(abs(waveform.peaks.count - Int((track.duration * 100).rounded())) <= 2)
            #expect(waveform.peaks.count == waveform.low.count && waveform.low.count == waveform.mid.count
                    && waveform.mid.count == waveform.high.count)
            #expect((waveform.peaks + waveform.low + waveform.mid + waveform.high).allSatisfy { (0...1).contains($0) })

            if track.camelot == expected.camelot { exactMatches += 1 }
            let found = TrackAnalyzer.parseKey(track.key)
            let wanted = TrackAnalyzer.parseKey(spec.key)
            if track.camelot == expected.camelot || found?.pitchClass == wanted?.pitchClass { keyMatches += 1 }
            report.append("\(spec.id): \(track.key) \(track.camelot) (manifest \(spec.key) \(expected.camelot)), \(track.bpm) BPM, energy \(track.energy)")
        }
        #expect(keyMatches >= 4, "keys matched on \(keyMatches) of 6 (exact Camelot \(exactMatches)):\n\(report.joined(separator: "\n"))")
    }
}
