import Foundation

/// A tiny deterministic arranger/synth for demo tracks. 32 bars:
/// intro 1–8 (instrumental), verse 9–16, chorus 17–24 (lead "vocal" line), outro 25–32 (instrumental).
struct Synth {
    struct Rendered {
        /// Each buffer is `[channel][sample]`, stereo.
        var mix: [[Float]]
        var vocals: [[Float]]
        var drums: [[Float]]
        var bass: [[Float]]
        var other: [[Float]]
        var instrumental: [[Float]]
        var loudnessLUFS: Double
    }

    let spec: DemoBuilder.Spec
    let bars: Int
    let sampleRate: Double

    var beatSeconds: Double { 60 / spec.bpm }
    var duration: Double { Double(bars * 4) * beatSeconds }
    var frameCount: Int { Int((duration * sampleRate).rounded()) }

    static let vocalBars = 9...24

    func render() -> Rendered {
        let n = frameCount
        var drums = [Float](repeating: 0, count: n)
        var hats = [Float](repeating: 0, count: n)
        var bass = [Float](repeating: 0, count: n)
        var pad = [Float](repeating: 0, count: n)
        var vocal = [Float](repeating: 0, count: n)
        var noise = Noise(seed: stableHash(spec.id))
        let sr = sampleRate

        func index(_ seconds: Double) -> Int { Int(seconds * sr) }

        // Drums: kick every beat; clap on 2 and 4 from bar 5; offbeat hats from bar 3.
        for beat in 0..<(bars * 4) {
            let start = Double(beat) * beatSeconds
            let bar = beat / 4 + 1
            addKick(&drums, at: index(start))
            if bar >= 5, beat % 4 == 1 || beat % 4 == 3 { addNoiseBurst(&drums, at: index(start), length: 0.12, gain: 0.35, decay: 25, noise: &noise) }
            if bar >= 3 { addNoiseBurst(&hats, at: index(start + beatSeconds / 2), length: 0.04, gain: 0.18, decay: 90, noise: &noise) }
        }
        // Bass: offbeat root notes from bar 5, a fifth on every 4th bar.
        let progression = [1.0, 1.0, 4.0 / 3.0, 3.0 / 2.0]
        for bar in 5...bars {
            let ratio = progression[(bar - 1) % 4]
            for eighth in stride(from: 1, to: 8, by: 2) {
                let start = Double((bar - 1) * 4) * beatSeconds + Double(eighth) * beatSeconds / 2
                addTone(&bass, at: index(start), length: beatSeconds * 0.45, freq: spec.rootHz * 2 * ratio, gain: 0.32, shape: .softSaw)
            }
        }
        // Pad: sustained triad per bar, whole track.
        for bar in 1...bars {
            let ratio = progression[(bar - 1) % 4]
            let start = Double((bar - 1) * 4) * beatSeconds
            for harmonic in [4.0, 5.0, 6.0] {
                addTone(&pad, at: index(start), length: beatSeconds * 4, freq: spec.rootHz * harmonic * ratio, gain: 0.05, shape: .sine, attack: 0.3)
            }
        }
        // "Vocal": pentatonic melody with vibrato, bars 9–24 only.
        let scale = [1.0, 9.0 / 8.0, 5.0 / 4.0, 3.0 / 2.0, 5.0 / 3.0, 2.0]
        var step = Int(stableHash(spec.id) % UInt64(scale.count))
        for bar in Self.vocalBars {
            for beat in 0..<4 where !(beat == 3 && bar % 2 == 0) {
                step = (step + [1, 2, scale.count - 1, 3][(bar + beat) % 4]) % scale.count
                let start = Double((bar - 1) * 4 + beat) * beatSeconds
                addTone(&vocal, at: index(start), length: beatSeconds * 0.9, freq: spec.rootHz * 16 * scale[step],
                        gain: bar >= 17 ? 0.16 : 0.12, shape: .vocal, attack: 0.03)
            }
        }

        var mixMono = [Float](repeating: 0, count: n)
        for i in 0..<n { mixMono[i] = drums[i] + hats[i] + bass[i] + pad[i] + vocal[i] }
        let peak = mixMono.reduce(Float(0)) { max($0, abs($1)) }
        let gain: Float = peak > 0 ? 0.89 / peak : 1 // −1 dBFS sample peak
        func stereo(_ mono: [Float], pan: Float = 0) -> [[Float]] {
            let left = mono.map { $0 * gain * (1 - max(pan, 0)) }
            let right = mono.map { $0 * gain * (1 + min(pan, 0)) }
            return [left, right]
        }
        let drumsWithHats = zip(drums, hats).map(+)
        let instrumental = (0..<n).map { drums[$0] + hats[$0] + bass[$0] + pad[$0] }
        let mix = stereo(mixMono)
        var sumSquares = 0.0
        for sample in mix[0] { sumSquares += Double(sample * sample) }
        let rms = sqrt(sumSquares / Double(max(n, 1)))
        let lufs = (20 * log10(max(rms, 1e-9)) - 0.691 + 3).rounded(toPlaces: 1) // approximate, not K-weighted
        return Rendered(mix: mix, vocals: stereo(vocal), drums: stereo(drumsWithHats), bass: stereo(bass),
                        other: stereo(pad), instrumental: stereo(instrumental),
                        loudnessLUFS: lufs)
    }

    func track(loudness: Double) -> Track {
        let id = spec.id
        let grid = Beatgrid.steady(bpm: spec.bpm, duration: duration)
        let phrases = [
            Phrase(startBar: 1, bars: 8, label: .intro), Phrase(startBar: 9, bars: 8, label: .verse),
            Phrase(startBar: 17, bars: 8, label: .chorus), Phrase(startBar: 25, bars: 8, label: .outro),
        ]
        let vocalActivity = (1...bars).map { Self.vocalBars.contains($0) ? 1.0 : 0.0 }
        func t(_ bar: Int) -> Double { grid.downbeats[bar - 1] }
        return Track(
            id: id, title: spec.title, artist: spec.artist, album: "Encore Demo", duration: duration.rounded(toPlaces: 3),
            bpm: spec.bpm, bpmConfidence: 1, key: spec.key, camelot: spec.camelot, energy: spec.energy, genre: spec.genre,
            language: spec.language, cleanStatus: spec.clean, userAdded: spec.userAdded, mustPlay: spec.userAdded,
            loudnessLUFS: loudness, file: "tracks/\(id).flac",
            stems: Stems(vocals: "stems/\(id)/vocals.flac", drums: "stems/\(id)/drums.flac", bass: "stems/\(id)/bass.flac",
                         other: "stems/\(id)/other.flac", instrumental: "stems/\(id)/instrumental.flac"),
            analysis: "analysis/\(id).json", lyrics: "lyrics/\(id).json", waveform: "waveforms/\(id).json", art: "art/\(id).jpg",
            cuePoints: [CuePoint(name: "mix_in", time: t(1), bar: 1), CuePoint(name: "vocal_start", time: t(9), bar: 9),
                        CuePoint(name: "hook", time: t(17), bar: 17), CuePoint(name: "mix_out", time: t(25), bar: 25)],
            beatgrid: grid, phrases: phrases, vocalActivity: vocalActivity,
            entryCues: [EntryCue(rank: 1, bar: 1, time: t(1), label: "Intro", vocalFree: true),
                        EntryCue(rank: 2, bar: 17, time: t(17), label: "Hook", vocalFree: false),
                        EntryCue(rank: 3, bar: 9, time: t(9), label: "Verse", vocalFree: false),
                        EntryCue(rank: 4, bar: 25, time: t(25), label: "Outro", vocalFree: true)])
    }

    // MARK: Voices

    enum Shape { case sine, softSaw, vocal }

    private func addKick(_ buffer: inout [Float], at start: Int) {
        let length = Int(0.28 * sampleRate)
        var phase = 0.0
        for i in 0..<length where start + i < buffer.count {
            let t = Double(i) / sampleRate
            let freq = 45 + 75 * exp(-t * 30)
            phase += 2 * .pi * freq / sampleRate
            buffer[start + i] += Float(sin(phase) * exp(-t * 9) * 0.9)
        }
    }

    private func addNoiseBurst(_ buffer: inout [Float], at start: Int, length: Double, gain: Float, decay: Double, noise: inout Noise) {
        let count = Int(length * sampleRate)
        var previous: Float = 0
        for i in 0..<count where start + i < buffer.count {
            let white = noise.next()
            let highPassed = white - previous
            previous = white
            buffer[start + i] += highPassed * gain * Float(exp(-Double(i) / sampleRate * decay))
        }
    }

    private func addTone(_ buffer: inout [Float], at start: Int, length: Double, freq: Double, gain: Float,
                         shape: Shape, attack: Double = 0.005) {
        let count = Int(length * sampleRate)
        let release = min(0.08, length / 3)
        for i in 0..<count where start + i < buffer.count {
            let t = Double(i) / sampleRate
            let envelope = min(1, t / attack) * min(1, (length - t) / release)
            let value: Double
            switch shape {
            case .sine: value = sin(2 * .pi * freq * t)
            case .softSaw: value = (1...4).reduce(0.0) { $0 + sin(2 * .pi * freq * Double($1) * t) / Double($1) } * 0.6
            case .vocal:
                let vibrato = 1 + 0.006 * sin(2 * .pi * 5.5 * t)
                let f = freq * vibrato
                value = sin(2 * .pi * f * t) * 0.7 + sin(4 * .pi * f * t) * 0.2 + sin(6 * .pi * f * t) * 0.1
            }
            buffer[start + i] += Float(value * envelope) * gain
        }
    }
}

/// FNV-1a: stable across runs (unlike `hashValue`).
func stableHash(_ string: String) -> UInt64 {
    string.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
}

struct Noise {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 6_364_136_223_846_793_005 &+ 1 }
    mutating func next() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(Int64(bitPattern: state >> 1) % 2_000_000) / 1_000_000 - 1
    }
}

extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let factor = pow(10, Double(places))
        return (self * factor).rounded() / factor
    }
}
