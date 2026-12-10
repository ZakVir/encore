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

    /// Reads `url` as stereo (mono is doubled) at `sampleRate`, resampling with the system's best converter when
    /// the file differs (most MP3s from the web are 48 kHz; the engine runs at 44.1 kHz).
    public static func read(_ url: URL, at sampleRate: Double) throws -> [[Float]] {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let source = file.processingFormat
        guard let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(file.length)) else { return [[], []] }
        try file.read(into: input)
        func stereo(_ buffer: AVAudioPCMBuffer) -> [[Float]] {
            let frames = Int(buffer.frameLength)
            let channels = (0..<Int(buffer.format.channelCount)).map { channel in
                Array(UnsafeBufferPointer(start: buffer.floatChannelData![channel], count: frames))
            }
            return channels.count == 1 ? [channels[0], channels[0]] : Array(channels.prefix(2))
        }
        guard abs(source.sampleRate - sampleRate) >= 1 else { return stereo(input) }
        guard let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                         channels: source.channelCount, interleaved: false),
              let converter = AVAudioConverter(from: source, to: target) else {
            throw EncoreError.invalidManifest("\(url.lastPathComponent) can't be converted to \(Int(sampleRate)) Hz")
        }
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
        let capacity = AVAudioFrameCount(Double(input.frameLength) * sampleRate / source.sampleRate) + 4_096
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return [[], []] }
        nonisolated(unsafe) var supplied = false
        nonisolated(unsafe) let feed = input
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if supplied { inputStatus.pointee = .endOfStream; return nil }
            supplied = true
            inputStatus.pointee = .haveData
            return feed
        }
        if status == .error { throw error ?? EncoreError.invalidManifest("\(url.lastPathComponent) couldn't be resampled") }
        return stereo(output)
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
