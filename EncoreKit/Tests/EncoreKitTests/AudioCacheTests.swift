import AVFoundation
import Foundation
import Testing
@testable import EncoreKit

@Suite struct AudioCacheTests {
    func tone(seconds: Double, rate: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "encore-cache-\(UUID().uuidString).wav")
        let frames = Int(seconds * rate)
        let wave = (0..<frames).map { Float(sin(Double($0) * 2 * .pi * 440 / rate) * 0.5) }
        try AudioIO.write([wave, wave], sampleRate: rate, settings: [AVFormatIDKey: kAudioFormatLinearPCM,
                                                                      AVSampleRateKey: rate, AVNumberOfChannelsKey: 2,
                                                                      AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
                                                                      AVLinearPCMIsNonInterleaved: false], to: url)
        return url
    }

    @Test func fortyEightKilohertzIsResampledTo44100() throws {
        let url = try tone(seconds: 3, rate: 48_000)
        let audio = try AudioCache().audio(url, sampleRate: 44_100)
        #expect(audio.count == 2)
        #expect(abs(audio[0].count - 3 * 44_100) < 600)
        // Still a clean 440 Hz tone at the right level (no aliasing blow-up, no silence).
        let peak = audio[0].dropFirst(4_410).prefix(44_100).map(abs).max() ?? 0
        #expect(peak > 0.45 && peak < 0.55)
    }

    @Test func theCacheStaysUnderItsByteBudget() throws {
        let cache = AudioCache(capacity: 8, maxBytes: 3 * 44_100 * 2 * 4 + 1_000) // about 1.5 files of 2 s
        for _ in 0..<4 { _ = try cache.audio(try tone(seconds: 2, rate: 44_100), sampleRate: 44_100) }
        #expect(cache.bytes <= 3 * 44_100 * 2 * 4 + 1_000)
        #expect(cache.bytes > 0)
    }
}

@Suite struct ResampleTimingTests {
    /// Grids are in seconds from the start of the original file: resampling must not move anything.
    @Test func aClickAtOneSecondStaysAtOneSecond() throws {
        let rate = 48_000.0
        var wave = [Float](repeating: 0, count: Int(rate * 3))
        wave[Int(rate)] = 0.9 // a click at exactly 1.000 s
        let url = FileManager.default.temporaryDirectory.appending(path: "encore-click-\(UUID().uuidString).wav")
        try AudioIO.write([wave, wave], sampleRate: rate, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate,
                                                                      AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 32,
                                                                      AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false], to: url)
        let audio = try AudioIO.read(url, at: 44_100)
        let peak = audio[0].indices.max { abs(audio[0][$0]) < abs(audio[0][$1]) } ?? 0
        let seconds = Double(peak) / 44_100
        #expect(abs(seconds - 1.0) < 0.0005, "click landed at \(seconds) s")
        #expect(abs(Double(audio[0].count) / 44_100 - 3.0) < 0.002)
    }
}
