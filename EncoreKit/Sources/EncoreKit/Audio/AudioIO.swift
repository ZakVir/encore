import AVFoundation
import Foundation

/// Reading and writing audio files as `[channel][sample]` float buffers.
public enum AudioIO {
    public static func writeFLAC(_ channels: [[Float]], sampleRate: Double, to url: URL) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatFLAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels.count,
            AVLinearPCMBitDepthKey: 24,
        ]
        try write(channels, sampleRate: sampleRate, settings: settings, to: url)
    }

    public static func writeAAC(_ channels: [[Float]], sampleRate: Double, to url: URL) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels.count,
            AVEncoderBitRateKey: 256_000,
        ]
        try write(channels, sampleRate: sampleRate, settings: settings, to: url)
    }

    static func write(_ channels: [[Float]], sampleRate: Double, settings: [String: Any], to url: URL) throws {
        guard let first = channels.first,
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels.count)) else {
            throw EncoreError.archive("No audio to write")
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let chunk = 65_536
        var offset = 0
        while offset < first.count {
            let count = min(chunk, first.count - offset)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { break }
            buffer.frameLength = AVAudioFrameCount(count)
            for (channel, samples) in channels.enumerated() {
                samples.withUnsafeBufferPointer { source in
                    buffer.floatChannelData![channel].update(from: source.baseAddress! + offset, count: count)
                }
            }
            try file.write(from: buffer)
            offset += count
        }
    }

    public static func read(_ url: URL) throws -> (channels: [[Float]], sampleRate: Double) {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            return ([], format.sampleRate)
        }
        try file.read(into: buffer)
        let frames = Int(buffer.frameLength)
        let channels = (0..<Int(format.channelCount)).map { channel in
            Array(UnsafeBufferPointer(start: buffer.floatChannelData![channel], count: frames))
        }
        return (channels, format.sampleRate)
    }

    public static func slice(_ channels: [[Float]], from: Double, to: Double, sampleRate: Double) -> [[Float]] {
        channels.map { samples in
            let start = max(0, min(samples.count, Int(from * sampleRate)))
            let end = max(start, min(samples.count, Int(to * sampleRate)))
            return Array(samples[start..<end])
        }
    }

    /// Joins pieces with short equal-power crossfades (no clicks).
    public static func concatenate(_ pieces: [[[Float]]], crossfadeSeconds: Double, sampleRate: Double) -> [[Float]] {
        guard var output = pieces.first else { return [] }
        let fade = Int(crossfadeSeconds * sampleRate)
        for piece in pieces.dropFirst() {
            for channel in output.indices {
                let overlap = min(fade, output[channel].count, piece[channel].count)
                let base = output[channel].count - overlap
                for i in 0..<overlap {
                    let x = Double(i) / Double(max(overlap, 1)) * .pi / 2
                    output[channel][base + i] = output[channel][base + i] * Float(cos(x)) + piece[channel][i] * Float(sin(x))
                }
                output[channel].append(contentsOf: piece[channel][overlap...])
            }
        }
        return output
    }
}
