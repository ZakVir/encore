import AVFoundation
import Foundation

/// Pitch-preserving tempo change, rendered offline through `AVAudioUnitTimePitch`.
public enum TimeStretch {
    /// Plays `channels` at `rate` (1.05 = 5% faster) without changing pitch.
    /// The result is about `input length / rate` frames long. A rate within 0.0005 of 1 returns the input unchanged.
    public static func stretch(_ channels: [[Float]], rate: Double, sampleRate: Double) throws -> [[Float]] {
        guard let first = channels.first, !first.isEmpty else { return channels }
        if abs(rate - 1) < 0.0005 { return channels }
        guard rate.isFinite, rate >= 1.0 / 32, rate <= 32 else {
            throw EncoreError.invalidManifest("time-stretch rate \(rate) is out of range")
        }
        let inputFrames = first.count
        guard channels.allSatisfy({ $0.count == inputFrames }) else {
            throw EncoreError.archive("time-stretch input channels differ in length")
        }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels.count)),
              let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(inputFrames)) else {
            throw EncoreError.archive("Couldn't create the time-stretch audio format")
        }
        input.frameLength = AVAudioFrameCount(inputFrames)
        for (channel, samples) in channels.enumerated() {
            samples.withUnsafeBufferPointer { source in
                input.floatChannelData![channel].update(from: source.baseAddress!, count: inputFrames)
            }
        }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let timePitch = AVAudioUnitTimePitch()
        timePitch.rate = Float(rate)
        timePitch.pitch = 0
        engine.attach(player)
        engine.attach(timePitch)
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        let maxFrames: AVAudioFrameCount = 4096
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: maxFrames)
        try engine.start()
        defer {
            player.stop()
            engine.stop()
        }
        player.scheduleBuffer(input, completionHandler: nil)
        player.play()

        // The unit delays its output a little; drop that so beats stay where the caller expects them.
        let latencyFrames = min(max(0, Int((timePitch.latency * sampleRate).rounded())), Int(sampleRate / 2))
        let expected = max(1, Int((Double(inputFrames) / rate).rounded()))
        let wanted = expected + latencyFrames
        guard let output = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: maxFrames) else {
            throw EncoreError.archive("Couldn't create the time-stretch output buffer")
        }
        var result = [[Float]](repeating: [], count: channels.count)
        for index in result.indices { result[index].reserveCapacity(wanted) }
        var produced = 0
        var iterations = 0
        let maxIterations = wanted / Int(maxFrames) + 64
        while produced < wanted && iterations < maxIterations {
            iterations += 1
            let request = AVAudioFrameCount(min(Int(maxFrames), wanted - produced))
            let status = try engine.renderOffline(request, to: output)
            switch status {
            case .success, .insufficientDataFromInputNode:
                let count = Int(output.frameLength)
                guard count > 0 else { continue }
                for channel in result.indices {
                    result[channel].append(contentsOf: UnsafeBufferPointer(start: output.floatChannelData![channel], count: count))
                }
                produced += count
            case .cannotDoInCurrentContext:
                continue
            case .error:
                throw EncoreError.archive("Time-stretch rendering failed")
            @unknown default:
                throw EncoreError.archive("Time-stretch rendering failed")
            }
        }

        // Drop the latency, then trim or zero-pad to the expected length.
        return result.map { samples in
            var trimmed = samples.count > latencyFrames ? Array(samples.dropFirst(latencyFrames)) : []
            if trimmed.count > expected { trimmed.removeLast(trimmed.count - expected) }
            if trimmed.count < expected { trimmed.append(contentsOf: [Float](repeating: 0, count: expected - trimmed.count)) }
            return trimmed
        }
    }
}
