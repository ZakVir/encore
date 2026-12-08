import Foundation
import Testing
@testable import EncoreKit

@Suite struct TimeStretchTests {
    func sine(seconds: Double, hz: Double = 440, sampleRate: Double = 44_100) -> [[Float]] {
        let frames = Int(seconds * sampleRate)
        let samples = (0..<frames).map { Float(0.5 * sin(2 * .pi * hz * Double($0) / sampleRate)) }
        return [samples, samples]
    }

    @Test func stretchChangesLengthByRate() throws {
        let input = sine(seconds: 2)
        let output = try TimeStretch.stretch(input, rate: 1.05, sampleRate: 44_100)
        #expect(output.count == 2)
        let expected = Double(input[0].count) / 1.05
        let actual = Double(output[0].count)
        #expect(abs(actual - expected) / expected < 0.02)
        #expect(output[0].contains { abs($0) > 0.1 })
    }

    @Test func rateOneReturnsInput() throws {
        let input = sine(seconds: 0.5)
        let output = try TimeStretch.stretch(input, rate: 1.0002, sampleRate: 44_100)
        #expect(output == input)
    }

    @Test func tempoPlanKeepsLaterMappingConsistent() throws {
        let a = makeTrack("a", bpm: 124, camelot: "8A"), b = makeTrack("b", bpm: 126, camelot: "9A")
        var manifest = makeManifest([a, b])
        manifest.transitions[0].tempoPlan = TempoPlan(fromBPM: 124, toBPM: 124)
        let schedule = MixSchedule(manifest: manifest)
        #expect(schedule.items.count == 2)
        let incoming = schedule.items[1]
        let inTime = try #require(b.time(ofBar: manifest.transitions[0].inBar))
        let overlap = Double(manifest.transitions[0].lengthBars) * 60 / a.bpm * Double(a.beatgrid.beatsPerBar)
        let rate = 124.0 / 126.0
        #expect(abs(incoming.trackFrom - (inTime + overlap * rate - overlap)) < 1e-6)
        let stretch = try #require(incoming.stretch)
        #expect(abs(stretch.sourceFrom - inTime) < 1e-6)
        #expect(abs(stretch.sourceLength - overlap * rate) < 1e-6)
        #expect(abs(stretch.outputLength - overlap) < 1e-6)
        // After the overlap the linear mapping lands where the stretched source ended.
        #expect(abs(incoming.trackPosition(atMixTime: incoming.start + overlap) - (inTime + overlap * rate)) < 1e-6)
    }

    @Test func noTempoPlanLeavesScheduleUnchanged() throws {
        let manifest = makeManifest([makeTrack("a", bpm: 124, camelot: "8A"), makeTrack("b", bpm: 126, camelot: "9A")])
        let incoming = MixSchedule(manifest: manifest).items[1]
        #expect(incoming.stretch == nil)
    }
}
