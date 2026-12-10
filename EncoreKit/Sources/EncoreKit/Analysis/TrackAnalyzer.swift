import Accelerate
import AVFoundation
import Foundation

/// Why a dropped-in song couldn't be marked.
public enum TrackAnalyzerError: Error, LocalizedError, Equatable {
    case undecodable(String)
    case tooShort(seconds: Double)

    public var errorDescription: String? {
        switch self {
        case .undecodable(let name): "“\(name)” couldn't be read as audio."
        case .tooShort(let seconds): "This song is only \(Int(seconds.rounded())) seconds long; Encore needs at least 20 seconds to mark it."
        }
    }
}

/// Marks a song on the device so the engine can mix it: tempo, beat grid, bars, phrases, key, energy, loudness,
/// a per-bar vocal estimate, entry cues, cue points and a waveform. Steady-tempo pop, Bollywood, bhangra and EDM
/// are the target; everything is an estimate and the Mac app lets the host correct it.
public struct TrackAnalyzer: Sendable {
    public static let minimumSeconds = 20.0

    public init() {}

    /// Decodes and analyses `url`. `id` becomes the track id; title/artist come from the file's metadata or its name
    /// ("Artist - Title.mp3"). `file` is set to `tracks/<id>.<ext>`: the caller copies the audio there.
    public func analyze(url: URL, id: String) throws -> AnalyzedTrack {
        let decoded: (channels: [[Float]], sampleRate: Double)
        do {
            decoded = try AudioIO.read(url)
        } catch {
            throw TrackAnalyzerError.undecodable(url.lastPathComponent)
        }
        guard let first = decoded.channels.first, !first.isEmpty, decoded.sampleRate > 0 else {
            throw TrackAnalyzerError.undecodable(url.lastPathComponent)
        }
        let seconds = Double(first.count) / decoded.sampleRate
        guard seconds >= Self.minimumSeconds else { throw TrackAnalyzerError.tooShort(seconds: seconds) }

        let metadata = Self.readMetadata(url)
        let named = Self.nameParts(fromFileName: url.deletingPathExtension().lastPathComponent)
        let ext = url.pathExtension.lowercased()
        var result = analyze(channels: decoded.channels, sampleRate: decoded.sampleRate, id: id,
                             title: metadata.title ?? named.title, artist: metadata.artist ?? named.artist ?? "Unknown Artist",
                             file: "tracks/\(id).\(ext.isEmpty ? "audio" : ext)")
        result.track.album = metadata.album
        return result
    }

    /// Same, on already-decoded audio (`[channel][sample]`).
    public func analyze(channels: [[Float]], sampleRate: Double, id: String, title: String, artist: String,
                        file: String) -> AnalyzedTrack {
        let sr = max(sampleRate, 1_000)
        let mono = DSP.mono(channels)
        let duration = Double(mono.count) / sr

        // Low-rate mono for analysis (about 11 kHz), levelled so thresholds don't depend on the master volume.
        let factor = max(1, Int((sr / 11_025).rounded()))
        let fs = sr / Double(factor)
        var low = DSP.decimate(mono, by: factor)
        DSP.normalize(&low, rms: 0.1)

        let spectrum = Spectrogram(signal: low, fs: fs)
        let chroma = Chroma(signal: low, fs: fs)
        let onset = Rhythm.onsetEnvelope(spectrum.flux, fps: spectrum.fps)

        // Tempo, beats, downbeats.
        let tempo = Rhythm.estimateTempo(onset: onset, fps: spectrum.fps)
        var grid = Rhythm.beatGrid(onset: onset, tempo: tempo, spectrum: spectrum, signal: low, duration: duration)
        if grid.beats.count < 8 {
            grid = (Rhythm.steadyBeats(origin: 0, period: 60 / tempo.bpm, duration: duration), tempo.bpm.rounded(toPlaces: 2))
        }
        let phase = Rhythm.downbeatPhase(beats: grid.beats, bpm: grid.bpm, spectrum: spectrum, chroma: chroma)
        var beats = Array(grid.beats.dropFirst(phase))
        var downbeats = stride(from: 0, to: beats.count - 3, by: 4).map { beats[$0] }
        var bpm = grid.bpm
        if downbeats.isEmpty {
            let fallback = Beatgrid.steady(bpm: 120, duration: max(duration, 2))
            beats = fallback.beats
            downbeats = fallback.downbeats
            bpm = 120
        }
        bpm = min(220, max(40, bpm)).rounded(toPlaces: 2)
        let beatgrid = Beatgrid(beats: beats, downbeats: downbeats, beatsPerBar: 4)
        let bars = downbeats.count

        // Bars, vocals, phrases, cues.
        let stats = Structure.barStats(downbeats: downbeats, barSeconds: 240 / bpm, spectrum: spectrum)
        let vocal = Structure.vocalActivity(raw: stats.vocal)
        let phrases = Structure.phrases(bars: bars, energy: stats.energy, vocal: vocal)
        let entryCues = Structure.entryCues(phrases: phrases, vocal: vocal, downbeats: downbeats)
        let cuePoints = Structure.cuePoints(phrases: phrases, vocal: vocal, downbeats: downbeats)

        // Key, loudness, energy.
        let key = chroma.detectKey()
        let keyName = "\(key.isMajor ? Self.majorNames[key.pitchClass] : Self.minorNames[key.pitchClass]) \(key.isMajor ? "major" : "minor")"
        let rms = DSP.rms(channels)
        let rmsDB = 20 * log10(max(rms, 1e-9))
        let lufs = (rmsDB - 0.691 + 3).rounded(toPlaces: 1) // approximate, not K-weighted (same formula as the demo synth)
        let energy = Structure.energy(rmsDB: rmsDB, onset: onset, duration: duration)

        let track = Track(
            id: id, title: title, artist: artist, duration: duration.rounded(toPlaces: 3), bpm: bpm,
            bpmConfidence: (tempo.confidence * 100).rounded() / 100, key: keyName,
            camelot: Self.camelotCode(pitchClass: key.pitchClass, isMajor: key.isMajor), energy: energy, genre: "Unknown",
            language: "und", cleanStatus: .suspect, userAdded: true, mustPlay: false, loudnessLUFS: lufs, file: file,
            cuePoints: cuePoints, beatgrid: beatgrid, phrases: phrases, vocalActivity: vocal, entryCues: entryCues)
        var waveform = Waveform.make(channels: channels, mono: mono, sampleRate: sr)
        waveform.trackID = id
        return AnalyzedTrack(track: track, waveform: waveform)
    }

    // MARK: - Keys

    static let majorNames = ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    static let minorNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "G#", "A", "Bb", "B"]

    /// "A minor" → "8A", "C major" → "8B". Sharps and flats both work ("F# minor", "Gb major"). Nil if unrecognised.
    public static func camelot(forKey key: String) -> String? {
        parseKey(key).map { camelotCode(pitchClass: $0.pitchClass, isMajor: $0.isMajor) }
    }

    static func parseKey(_ key: String) -> (pitchClass: Int, isMajor: Bool)? {
        let parts = key.split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 2, let letter = parts[0].uppercased().first else { return nil }
        var pitch: Int
        switch letter {
        case "C": pitch = 0
        case "D": pitch = 2
        case "E": pitch = 4
        case "F": pitch = 5
        case "G": pitch = 7
        case "A": pitch = 9
        case "B": pitch = 11
        default: return nil
        }
        for mark in parts[0].dropFirst() {
            switch mark {
            case "#", "♯": pitch += 1
            case "b", "♭": pitch -= 1
            default: return nil
            }
        }
        let mode = parts[1].lowercased()
        let isMajor: Bool
        if mode.hasPrefix("maj") { isMajor = true } else if mode.hasPrefix("min") { isMajor = false } else { return nil }
        return (((pitch % 12) + 12) % 12, isMajor)
    }

    static func camelotCode(pitchClass: Int, isMajor: Bool) -> String {
        let majorPitch = isMajor ? pitchClass : (pitchClass + 3) % 12 // a minor key shares its relative major's number
        let number = ((majorPitch * 7) % 12 + 7) % 12 + 1
        return "\(number)\(isMajor ? "B" : "A")"
    }

    // MARK: - File names and metadata

    /// "Artist - Title" → (artist, title); anything else is just a title.
    static func nameParts(fromFileName name: String) -> (artist: String?, title: String) {
        let cleaned = name.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = cleaned.range(of: " - ") {
            let artist = String(cleaned[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let title = String(cleaned[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !artist.isEmpty, !title.isEmpty, !artist.allSatisfy(\.isNumber) { return (artist, title) }
        }
        return (nil, cleaned.isEmpty ? name : cleaned)
    }

    fileprivate struct FileMetadata: Sendable {
        var title: String?
        var artist: String?
        var album: String?
    }

    fileprivate final class MetadataBox: @unchecked Sendable {
        private let lock = NSLock()
        private var stored = FileMetadata()
        var value: FileMetadata {
            get { lock.lock(); defer { lock.unlock() }; return stored }
            set { lock.lock(); stored = newValue; lock.unlock() }
        }
    }

    /// Title, artist and album from the file's tags (AVURLAsset common metadata). The loading API is async, so this
    /// waits for it (briefly) so `analyze(url:id:)` can stay synchronous.
    fileprivate static func readMetadata(_ url: URL) -> FileMetadata {
        let box = MetadataBox()
        let done = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            box.value = await loadFileMetadata(url)
            done.signal()
        }
        _ = done.wait(timeout: .now() + 5)
        return box.value
    }
}

private func loadFileMetadata(_ url: URL) async -> TrackAnalyzer.FileMetadata {
    let asset = AVURLAsset(url: url)
    guard let items = try? await asset.load(.commonMetadata) else { return TrackAnalyzer.FileMetadata() }
    func text(_ identifier: AVMetadataIdentifier) async -> String? {
        for item in AVMetadataItem.metadataItems(from: items, filteredByIdentifier: identifier) {
            if let value = try? await item.load(.stringValue) {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }
    return TrackAnalyzer.FileMetadata(title: await text(.commonIdentifierTitle), artist: await text(.commonIdentifierArtist),
                                      album: await text(.commonIdentifierAlbumName))
}

// MARK: - Waveform

extension WaveformFile {
    /// A waveform from envelopes that are already normalised to 0…1.
    public init(peaks: [Float], low: [Float], mid: [Float], high: [Float], pointsPerSecond: Int = 100) {
        self.trackID = nil
        self.pointsPerSecond = pointsPerSecond
        self.peaks = peaks
        self.low = low
        self.mid = mid
        self.high = high
    }
}

// MARK: - Signal helpers

extension TrackAnalyzer {
    fileprivate enum DSP {
        static func hann(_ count: Int) -> [Float] {
            (0..<count).map { Float(0.5 * (1 - cos(2 * Double.pi * Double($0) / Double(count)))) }
        }

        /// Average of all channels.
        static func mono(_ channels: [[Float]]) -> [Float] {
            let count = channels.map(\.count).min() ?? 0
            guard count > 0 else { return [] }
            if channels.count == 1 { return Array(channels[0].prefix(count)) }
            var out = [Float](repeating: 0, count: count)
            out.withUnsafeMutableBufferPointer { destination in
                for channel in channels {
                    channel.withUnsafeBufferPointer { source in
                        vDSP_vadd(destination.baseAddress!, 1, source.baseAddress!, 1, destination.baseAddress!, 1, vDSP_Length(count))
                    }
                }
                var scale = 1 / Float(channels.count)
                vDSP_vsmul(destination.baseAddress!, 1, &scale, destination.baseAddress!, 1, vDSP_Length(count))
            }
            return out
        }

        /// RMS over all channels (mean power, then root).
        static func rms(_ channels: [[Float]]) -> Double {
            var total = 0.0
            var counted = 0
            for channel in channels where !channel.isEmpty {
                var meanSquare: Float = 0
                vDSP_measqv(channel, 1, &meanSquare, vDSP_Length(channel.count))
                total += Double(meanSquare)
                counted += 1
            }
            return counted > 0 ? (total / Double(counted)).squareRoot() : 0
        }

        static func normalize(_ x: inout [Float], rms target: Float) {
            guard !x.isEmpty else { return }
            var meanSquare: Float = 0
            vDSP_measqv(x, 1, &meanSquare, vDSP_Length(x.count))
            let level = meanSquare.squareRoot()
            guard level > 1e-6 else { return }
            var gain = min(target / level, 1_000)
            x.withUnsafeMutableBufferPointer { p in
                vDSP_vsmul(p.baseAddress!, 1, &gain, p.baseAddress!, 1, vDSP_Length(p.count))
            }
        }

        /// Windowed-sinc low-pass, then keep every `factor`th sample.
        static func decimate(_ x: [Float], by factor: Int) -> [Float] {
            guard factor > 1 else { return x }
            let taps = 32 * factor + 1
            let half = taps / 2
            let cutoff = 0.40 / Double(factor) // cycles per input sample; the output Nyquist is 0.5 / factor
            var filter = [Float](repeating: 0, count: taps)
            var sum: Float = 0
            for i in 0..<taps {
                let m = Double(i - half)
                let sinc = m == 0 ? 2 * cutoff : sin(2 * Double.pi * cutoff * m) / (Double.pi * m)
                let phase = 2 * Double.pi * Double(i) / Double(taps - 1)
                let blackman = 0.42 - 0.5 * cos(phase) + 0.08 * cos(2 * phase)
                filter[i] = Float(sinc * blackman)
                sum += filter[i]
            }
            for i in 0..<taps { filter[i] /= sum }
            let outCount = x.count / factor
            guard outCount > 0 else { return [] }
            var padded = [Float](repeating: 0, count: half)
            padded.append(contentsOf: x)
            padded.append(contentsOf: [Float](repeating: 0, count: half + factor + 1))
            var out = [Float](repeating: 0, count: outCount)
            padded.withUnsafeBufferPointer { input in
                filter.withUnsafeBufferPointer { taper in
                    out.withUnsafeMutableBufferPointer { output in
                        vDSP_desamp(input.baseAddress!, vDSP_Stride(factor), taper.baseAddress!, output.baseAddress!,
                                    vDSP_Length(outCount), vDSP_Length(taps))
                    }
                }
            }
            return out
        }

        static func percentile(_ sorted: [Double], _ p: Double) -> Double {
            guard !sorted.isEmpty else { return 0 }
            let position = p * Double(sorted.count - 1)
            let lower = Int(position.rounded(.down))
            let upper = min(sorted.count - 1, lower + 1)
            return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - Double(lower))
        }

        static func clamp(_ value: Double, _ low: Double = 0, _ high: Double = 1) -> Double { min(high, max(low, value)) }
    }

    /// Real FFT (vDSP): magnitudes of bins 0…size/2, scaled by 1/size.
    fileprivate final class FFT {
        let size: Int
        private let log2n: vDSP_Length
        private let setup: FFTSetup
        private var re: [Float]
        private var im: [Float]

        init(size: Int) {
            self.size = size
            log2n = vDSP_Length(Int(log2(Double(size)).rounded()))
            setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
            re = [Float](repeating: 0, count: size / 2)
            im = [Float](repeating: 0, count: size / 2)
        }

        deinit { vDSP_destroy_fftsetup(setup) }

        /// `input` holds `size` samples; `out` must hold `size / 2 + 1` values.
        func magnitudes(_ input: [Float], into out: inout [Float]) {
            let half = size / 2
            let scale = 1 / Float(size)
            let plan = setup
            let order = log2n
            input.withUnsafeBufferPointer { inPtr in
                re.withUnsafeMutableBufferPointer { rePtr in
                    im.withUnsafeMutableBufferPointer { imPtr in
                        var split = DSPSplitComplex(realp: rePtr.baseAddress!, imagp: imPtr.baseAddress!)
                        inPtr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { complex in
                            vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(half))
                        }
                        vDSP_fft_zrip(plan, &split, 1, order, FFTDirection(FFT_FORWARD))
                        let nyquist = abs(imPtr[0]) // packed: bin 0's imaginary slot holds the Nyquist bin
                        imPtr[0] = 0
                        out.withUnsafeMutableBufferPointer { outPtr in
                            vDSP_zvabs(&split, 1, outPtr.baseAddress!, 1, vDSP_Length(half))
                            outPtr[half] = nyquist
                            var s = scale
                            vDSP_vsmul(outPtr.baseAddress!, 1, &s, outPtr.baseAddress!, 1, vDSP_Length(half + 1))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Spectrogram (onsets, low end, loudness, vocal band)

extension TrackAnalyzer {
    /// STFT features at about 23 ms: Hann 1024, hop 256, on the low-rate signal.
    fileprivate struct Spectrogram {
        static let window = 1024
        static let hop = 256

        let fs: Double
        var count = 0
        /// Band-balanced, log-magnitude spectral flux (half-wave rectified).
        var flux: [Float] = []
        /// The same, below 150 Hz only.
        var lowFlux: [Float] = []
        /// Total spectral power per frame.
        var energy: [Float] = []
        /// Power in 300–3400 Hz times how tonal (non-flat) that band is.
        var vocalTonal: [Float] = []

        var fps: Double { fs / Double(Self.hop) }

        init(signal x: [Float], fs: Double) {
            self.fs = fs
            let n = Self.window, hop = Self.hop
            guard x.count >= n + hop else { return }
            let frames = (x.count - n) / hop + 1
            let fft = FFT(size: n)
            let taper = DSP.hann(n)
            let bins = n / 2 + 1
            let binHz = fs / Double(n)
            func bin(_ hz: Double) -> Int { min(bins - 1, max(1, Int((hz / binHz).rounded()))) }
            // Bands: 30–150, 150–400, 400–1000, 1000–2500 Hz, 2500 Hz–Nyquist. The kick band counts double.
            var edges = [bin(30)]
            for hz in [150.0, 400.0, 1_000.0, 2_500.0] where bin(hz) > edges[edges.count - 1] { edges.append(bin(hz)) }
            if bins - 1 > edges[edges.count - 1] { edges.append(bins - 1) }
            let bandWeights: [Float] = [2, 1, 1, 1, 1, 1]
            let voiceLow = bin(300), voiceHigh = bin(3_400)

            var frame = [Float](repeating: 0, count: n)
            var mags = [Float](repeating: 0, count: bins)
            var previous = [Float](repeating: 0, count: bins)
            var current = [Float](repeating: 0, count: bins)
            var fluxOut = [Float](repeating: 0, count: frames)
            var lowOut = fluxOut, energyOut = fluxOut, vocalOut = fluxOut

            for f in 0..<frames {
                x.withUnsafeBufferPointer { source in
                    taper.withUnsafeBufferPointer { w in
                        frame.withUnsafeMutableBufferPointer { destination in
                            vDSP_vmul(source.baseAddress! + f * hop, 1, w.baseAddress!, 1, destination.baseAddress!, 1, vDSP_Length(n))
                        }
                    }
                }
                fft.magnitudes(frame, into: &mags)

                var power: Float = 0
                mags.withUnsafeBufferPointer { p in vDSP_svesq(p.baseAddress! + 1, 1, &power, vDSP_Length(bins - 1)) }
                energyOut[f] = power

                for k in 0..<bins { current[k] = logf(1 + 1_000 * mags[k]) }
                if f > 0 {
                    var total: Float = 0
                    for b in 0..<(edges.count - 1) {
                        var sum: Float = 0
                        for k in edges[b]..<edges[b + 1] {
                            let d = current[k] - previous[k]
                            if d > 0 { sum += d }
                        }
                        let band = sum / Float(edges[b + 1] - edges[b])
                        if b == 0 { lowOut[f] = band }
                        total += band * bandWeights[min(b, bandWeights.count - 1)]
                    }
                    fluxOut[f] = total
                }
                swap(&previous, &current)

                // Vocal band: share of power that is tonal (low spectral flatness; white noise sits near 0.56).
                if voiceHigh > voiceLow {
                    let width = Float(voiceHigh - voiceLow + 1)
                    var band: Float = 0
                    for k in voiceLow...voiceHigh { band += mags[k] * mags[k] }
                    let mean = band / width
                    if mean > 1e-20 {
                        let epsilon = mean * 1e-4
                        var logSum: Float = 0
                        for k in voiceLow...voiceHigh { logSum += logf(mags[k] * mags[k] + epsilon) }
                        let flatness = expf(logSum / width) / (mean + epsilon)
                        let tonal = max(0, min(1, 1 - flatness / 0.56))
                        vocalOut[f] = band * tonal
                    }
                }
            }
            count = frames
            flux = fluxOut
            lowFlux = lowOut
            energy = energyOut
            vocalTonal = vocalOut
        }

        func centreTime(_ frame: Int) -> Double { (Double(frame * Self.hop) + Double(Self.window) / 2) / fs }

        /// Frames whose centre falls in `t0..<t1`.
        func frames(from t0: Double, to t1: Double) -> Range<Int> {
            func index(_ t: Double) -> Int {
                let value = ((t * fs - Double(Self.window) / 2) / Double(Self.hop)).rounded(.up)
                return max(0, min(count, Int(max(-1e9, min(1e9, value)))))
            }
            let lo = index(t0)
            return lo..<max(lo, index(t1))
        }

        /// Kick-band onset strength around a beat at `t` (an onset shows up in the frame whose window it fills ~65% of).
        func kickFlux(at t: Double) -> Float {
            guard count > 0 else { return 0 }
            let centre = Int(((t * fs - 0.65 * Double(Self.window)) / Double(Self.hop)).rounded())
            var best: Float = 0
            for f in (centre - 1)...(centre + 1) where f >= 0 && f < count { best = max(best, lowFlux[f]) }
            return best
        }
    }
}

// MARK: - Chroma and key

extension TrackAnalyzer {
    /// Chroma frames (Hann 4096, hop 1024, 70–2000 Hz spectral peaks folded to 12 pitch classes, tuning-corrected).
    fileprivate struct Chroma {
        static let window = 4096
        static let hop = 1024

        let fs: Double
        var count = 0
        /// Raw chroma energy per frame (to drop the quietest frames).
        var frameEnergy: [Float] = []
        /// `count × 12`, log-compressed.
        var compressed: [Float] = []
        /// `(count + 1) × 12` running sums of L1-normalised compressed frames, for range means.
        var prefix: [Float] = []

        static let majorProfile: [Double] = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
        static let minorProfile: [Double] = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]

        init(signal x: [Float], fs: Double) {
            self.fs = fs
            let n = Self.window, hop = Self.hop
            guard x.count >= n else { return }
            let frames = (x.count - n) / hop + 1
            let fft = FFT(size: n)
            let taper = DSP.hann(n)
            let bins = n / 2 + 1
            let binHz = fs / Double(n)
            let kLow = max(2, Int((70 / binHz).rounded(.up))) // above the kick's low lump, which isn't pitched
            let kHigh = min(bins - 3, Int((2_000 / binHz).rounded(.down)))
            guard kHigh > kLow else { return }

            var frame = [Float](repeating: 0, count: n)
            var mags = [Float](repeating: 0, count: bins)
            var peakPosition: [Float] = []
            var peakMagnitude: [Float] = []
            var starts = [0]
            var sinSum = 0.0, cosSum = 0.0, magnitudeSum = 0.0

            for f in 0..<frames {
                x.withUnsafeBufferPointer { source in
                    taper.withUnsafeBufferPointer { w in
                        frame.withUnsafeMutableBufferPointer { destination in
                            vDSP_vmul(source.baseAddress! + f * hop, 1, w.baseAddress!, 1, destination.baseAddress!, 1, vDSP_Length(n))
                        }
                    }
                }
                fft.magnitudes(frame, into: &mags)
                var loudest: Float = 0
                for k in kLow...kHigh { loudest = max(loudest, mags[k]) }
                let floor = max(loudest * 0.005, 1e-7)
                for k in kLow...kHigh {
                    let m = mags[k]
                    guard m > floor, m > mags[k - 1], m >= mags[k + 1] else { continue }
                    // Parabolic interpolation on log magnitude for the peak frequency.
                    let a = logf(mags[k - 1] + 1e-12), b = logf(m + 1e-12), c = logf(mags[k + 1] + 1e-12)
                    let denominator = a - 2 * b + c
                    let delta = denominator < -1e-9 ? max(-0.5, min(0.5, 0.5 * (a - c) / denominator)) : 0
                    let frequency = (Double(k) + Double(delta)) * binHz
                    let position = 12 * log2(frequency / 440) + 69 // MIDI note number
                    peakPosition.append(Float(position))
                    peakMagnitude.append(m)
                    sinSum += Double(m) * sin(2 * Double.pi * position)
                    cosSum += Double(m) * cos(2 * Double.pi * position)
                    magnitudeSum += Double(m)
                }
                starts.append(peakPosition.count)
            }

            // Tuning: circular mean of how far peaks sit from the nearest semitone.
            var tuning = 0.0
            if magnitudeSum > 0, hypot(sinSum, cosSum) / magnitudeSum > 0.2 {
                tuning = max(-0.35, min(0.35, atan2(sinSum, cosSum) / (2 * Double.pi)))
            }

            var raw = [Float](repeating: 0, count: frames * 12)
            for f in 0..<frames {
                for i in starts[f]..<starts[f + 1] {
                    let note = Int((Double(peakPosition[i]) - tuning).rounded())
                    raw[f * 12 + ((note % 12) + 12) % 12] += peakMagnitude[i]
                }
            }
            var energies = [Float](repeating: 0, count: frames)
            var compressedOut = [Float](repeating: 0, count: frames * 12)
            var prefixOut = [Float](repeating: 0, count: (frames + 1) * 12)
            for f in 0..<frames {
                var sum: Float = 0
                var normaliser: Float = 0
                for pc in 0..<12 {
                    sum += raw[f * 12 + pc]
                    let value = logf(1 + 50 * raw[f * 12 + pc])
                    compressedOut[f * 12 + pc] = value
                    normaliser += value
                }
                energies[f] = sum
                for pc in 0..<12 {
                    let share = normaliser > 1e-9 ? compressedOut[f * 12 + pc] / normaliser : 0
                    prefixOut[(f + 1) * 12 + pc] = prefixOut[f * 12 + pc] + share
                }
            }
            count = frames
            frameEnergy = energies
            compressed = compressedOut
            prefix = prefixOut
        }

        /// Krumhansl–Schmuckler over the song's average chroma, ignoring the quietest 20% of frames.
        func detectKey() -> (pitchClass: Int, isMajor: Bool) {
            guard count > 0 else { return (0, true) }
            let sorted = frameEnergy.sorted()
            let cutoff = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.2))]
            var mean = [Double](repeating: 0, count: 12)
            var used = 0
            for f in 0..<count where frameEnergy[f] >= cutoff && frameEnergy[f] > 0 {
                for pc in 0..<12 { mean[pc] += Double(compressed[f * 12 + pc]) }
                used += 1
            }
            guard used > 0 else { return (0, true) }
            for pc in 0..<12 { mean[pc] /= Double(used) }

            func correlation(_ tonic: Int, _ profile: [Double]) -> Double {
                var x = [Double](repeating: 0, count: 12)
                for i in 0..<12 { x[i] = mean[(tonic + i) % 12] }
                let mx = x.reduce(0, +) / 12, my = profile.reduce(0, +) / 12
                var cov = 0.0, vx = 0.0, vy = 0.0
                for i in 0..<12 {
                    cov += (x[i] - mx) * (profile[i] - my)
                    vx += (x[i] - mx) * (x[i] - mx)
                    vy += (profile[i] - my) * (profile[i] - my)
                }
                return vx > 1e-12 && vy > 1e-12 ? cov / (vx * vy).squareRoot() : 0
            }
            var best = (pitchClass: 0, isMajor: true, score: -2.0)
            for tonic in 0..<12 {
                let major = correlation(tonic, Self.majorProfile)
                if major > best.score { best = (tonic, true, major) }
                let minor = correlation(tonic, Self.minorProfile)
                if minor > best.score { best = (tonic, false, minor) }
            }
            return (best.pitchClass, best.isMajor)
        }

        /// Mean normalised chroma over `t0..<t1`, nil if no frame falls there.
        func meanVector(from t0: Double, to t1: Double) -> [Float]? {
            guard count > 0, t1 > t0 else { return nil }
            func index(_ t: Double) -> Int {
                let value = ((t * fs - Double(Self.window) / 2) / Double(Self.hop)).rounded(.up)
                return max(0, min(count, Int(max(-1e9, min(1e9, value)))))
            }
            let a = index(t0), b = index(t1)
            guard b > a else { return nil }
            return (0..<12).map { (prefix[b * 12 + $0] - prefix[a * 12 + $0]) / Float(b - a) }
        }

        /// How much the harmony changes at `t` (0…1): bars usually start on a new chord.
        func change(at t: Double, period: Double) -> Double {
            guard let before = meanVector(from: t - period, to: t - 0.08),
                  let after = meanVector(from: t + 0.08, to: t + period) else { return 0 }
            var difference: Float = 0
            for pc in 0..<12 { difference += abs(after[pc] - before[pc]) }
            return Double(difference) / 2
        }
    }
}

// MARK: - Tempo, beats, downbeats

extension TrackAnalyzer {
    fileprivate enum Rhythm {
        struct Tempo {
            var bpm: Double
            var confidence: Double
        }

        /// Spectral flux minus its local mean (±0.5 s), half-wave rectified, scaled to unit standard deviation.
        static func onsetEnvelope(_ flux: [Float], fps: Double) -> [Float] {
            let n = flux.count
            guard n > 4 else { return flux }
            let radius = max(2, Int((0.5 * fps).rounded()))
            var prefix = [Double](repeating: 0, count: n + 1)
            for i in 0..<n { prefix[i + 1] = prefix[i] + Double(flux[i]) }
            var out = [Float](repeating: 0, count: n)
            for i in 0..<n {
                let lo = max(0, i - radius), hi = min(n - 1, i + radius)
                let mean = (prefix[hi + 1] - prefix[lo]) / Double(hi - lo + 1)
                out[i] = max(0, flux[i] - Float(mean))
            }
            let mean = out.reduce(0, +) / Float(n)
            let variance = out.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Float(n)
            let deviation = variance.squareRoot()
            if deviation > 1e-9 { for i in 0..<n { out[i] /= deviation } }
            return out
        }

        /// Autocorrelation of the onset envelope over 70–180 BPM, weighted by a log-normal prior at 120 BPM
        /// (σ = 1 octave), refined by parabolic interpolation, then folded into 85–175 BPM.
        static func estimateTempo(onset o: [Float], fps: Double) -> Tempo {
            let n = o.count
            let lagLow = max(2, Int((fps * 60 / 180).rounded(.down)) - 1)
            let lagHigh = Int((fps * 60 / 70).rounded(.up)) + 1
            guard n > 2 * lagHigh + 8 else { return Tempo(bpm: 120, confidence: 0) }

            var mean: Float = 0
            vDSP_meanv(o, 1, &mean, vDSP_Length(n))
            var negative = -mean
            var centred = [Float](repeating: 0, count: n)
            vDSP_vsadd(o, 1, &negative, &centred, 1, vDSP_Length(n))

            let maxLag = min(n - 1, 2 * lagHigh + 2)
            var correlation = [Float](repeating: 0, count: maxLag + 1)
            centred.withUnsafeBufferPointer { p in
                for lag in 1...maxLag {
                    var dot: Float = 0
                    vDSP_dotpr(p.baseAddress!, 1, p.baseAddress! + lag, 1, &dot, vDSP_Length(n - lag))
                    correlation[lag] = dot / Float(n - lag)
                }
            }

            var score = [Double](repeating: 0, count: lagHigh + 2)
            for lag in lagLow...(lagHigh + 1) {
                let bpm = 60 * fps / Double(lag)
                let octaves = log2(bpm / 120)
                let prior = exp(-0.5 * octaves * octaves)
                let support = Double(correlation[lag]) + 0.5 * Double(correlation[min(maxLag, 2 * lag)])
                score[lag] = max(0, support) * prior
            }
            var best = lagLow + 1
            for lag in (lagLow + 1)...lagHigh where score[lag] > score[best] { best = lag }
            let ym = score[best - 1], y0 = score[best], yp = score[best + 1]
            let denominator = ym - 2 * y0 + yp
            let delta = denominator < -1e-12 ? max(-0.5, min(0.5, 0.5 * (ym - yp) / denominator)) : 0
            var bpm = 60 * fps / (Double(best) + delta)

            let average = score[lagLow...lagHigh].reduce(0, +) / Double(lagHigh - lagLow + 1)
            let confidence = average > 0 ? DSP.clamp(1 - average / max(y0, 1e-12)) : 0

            // Check the autocorrelation's pick against its related tempos with a pulse-train fit: how well evenly
            // spaced beats at that tempo land on onsets (swung or syncopated songs can fool the autocorrelation).
            let candidates = [1.0, 2, 0.5, 1.5, 2.0 / 3, 4.0 / 3, 0.75].map { bpm * $0 }.filter { (60...190).contains($0) }
            func refined(_ guess: Double) -> Double {
                var best = guess, bestScore = -Double.infinity
                for step in -12...12 {
                    let candidate = guess * (1 + Double(step) * 0.002)
                    let value = combScore(onset: o, fps: fps, bpm: candidate)
                    if value > bestScore { best = candidate; bestScore = value }
                }
                return best
            }
            func weighted(_ bpm: Double) -> Double {
                let octaves = log2(bpm / 120)
                return combScore(onset: o, fps: fps, bpm: bpm) * exp(-0.5 * octaves * octaves / (0.8 * 0.8))
            }
            let scored = candidates.map(refined).map { ($0, weighted($0)) }
            if let top = scored.max(by: { $0.1 < $1.1 }), top.1 > weighted(bpm) * 1.08 { bpm = top.0 }

            while bpm < 85 { bpm *= 2 }
            while bpm > 175 { bpm /= 2 }
            return Tempo(bpm: bpm, confidence: confidence)
        }

        /// How strongly an even pulse at `bpm` (best phase) lands on onsets, relative to the envelope's mean,
        /// with the half-beat counted a little (a real beat usually has off-beats too).
        static func combScore(onset o: [Float], fps: Double, bpm: Double) -> Double {
            let period = 60 * fps / bpm
            guard period > 2, o.count > Int(period * 8) else { return 0 }
            func value(_ x: Double) -> Double {
                let i = Int(x)
                guard i >= 0, i + 1 < o.count else { return 0 }
                let f = x - Double(i)
                return Double(o[i]) * (1 - f) + Double(o[i + 1]) * f
            }
            let mean = Double(o.reduce(0, +)) / Double(o.count)
            guard mean > 0 else { return 0 }
            let phases = max(1, Int(period.rounded()))
            var best = 0.0
            for phase in 0..<phases {
                var sum = 0.0, half = 0.0, count = 0
                var x = Double(phase)
                while x + period / 2 < Double(o.count - 1) {
                    sum += value(x)
                    half += value(x + period / 2)
                    count += 1
                    x += period
                }
                guard count > 0 else { continue }
                best = max(best, (sum + 0.25 * half) / Double(count))
            }
            return best / mean
        }

        /// Ellis-style dynamic-programming beat tracker. Returns beat frame indices.
        static func trackBeats(onset o: [Float], period: Double) -> [Int] {
            let n = o.count
            guard n > 16, period >= 4 else { return [] }
            // Onset smoothed with a narrow Gaussian.
            let radius = max(1, Int((period / 8).rounded(.up)))
            let window: [Float] = (-radius...radius).map { Float(exp(-0.5 * pow(Double($0) * 32 / period, 2))) }
            var local = [Float](repeating: 0, count: n)
            for i in 0..<n {
                var sum: Float = 0
                for j in -radius...radius {
                    let k = i + j
                    if k >= 0 && k < n { sum += o[k] * window[j + radius] }
                }
                local[i] = sum
            }

            let tightness: Float = 100
            let near = max(1, Int((period / 2).rounded(.up)))
            let far = Int((period * 2).rounded())
            let penalties: [Float] = (0...far).map { d in
                d == 0 ? -1e9 : -tightness * Float(pow(log(Double(d) / period), 2))
            }
            var cumulative = local
            var back = [Int](repeating: -1, count: n)
            for i in 0..<n {
                let lo = max(0, i - far), hi = i - near
                guard hi >= lo else { continue }
                var best: Float = 0
                var from = -1
                for j in lo...hi {
                    let value = cumulative[j] + penalties[i - j]
                    if value > best { best = value; from = j }
                }
                if from >= 0 {
                    cumulative[i] = local[i] + best
                    back[i] = from
                }
            }

            // Last beat: the final strong local maximum of the cumulative score.
            var peaks: [Int] = []
            for i in 1..<(n - 1) where cumulative[i] > cumulative[i - 1] && cumulative[i] >= cumulative[i + 1] { peaks.append(i) }
            guard !peaks.isEmpty else { return [] }
            let values = peaks.map { cumulative[$0] }.sorted()
            let threshold = 0.5 * values[values.count / 2]
            guard let last = peaks.last(where: { cumulative[$0] >= threshold }) else { return [] }
            var beats = [last]
            var cursor = last
            while back[cursor] >= 0 {
                cursor = back[cursor]
                beats.append(cursor)
            }
            beats.reverse()

            // Trim weak beats at both ends (silence, fades).
            guard beats.count > 4 else { return beats }
            let weights: [Float] = [0, 0.5, 1, 0.5, 0]
            var smooth = [Float](repeating: 0, count: beats.count)
            for i in beats.indices {
                var sum: Float = 0
                for (d, w) in weights.enumerated() {
                    let k = i + d - 2
                    if k >= 0 && k < beats.count { sum += w * local[beats[k]] }
                }
                smooth[i] = sum
            }
            let rms = (smooth.reduce(0) { $0 + $1 * $1 } / Float(smooth.count)).squareRoot()
            var lo = 0, hi = beats.count - 1
            while lo < hi, smooth[lo] < 0.5 * rms { lo += 1 }
            while hi > lo, smooth[hi] < 0.5 * rms { hi -= 1 }
            return Array(beats[lo...hi])
        }

        /// Sharp energy-rise envelope at ~3 ms resolution, used to snap beats onto the actual transient.
        static let fineHop = 32
        static let fineBlock = 64

        static func fineOnsets(_ x: [Float]) -> [Float] {
            let blocks = (x.count - fineBlock) / fineHop + 1
            guard blocks > 3 else { return [] }
            var level = [Float](repeating: 0, count: blocks)
            x.withUnsafeBufferPointer { p in
                for i in 0..<blocks {
                    var meanSquare: Float = 0
                    vDSP_measqv(p.baseAddress! + i * fineHop, 1, &meanSquare, vDSP_Length(fineBlock))
                    level[i] = meanSquare.squareRoot()
                }
            }
            var rise = [Float](repeating: 0, count: blocks)
            for i in 0..<(blocks - 2) { rise[i] = max(0, level[i + 2] - level[i]) }
            return rise
        }

        /// The strongest rise within `radius` seconds of `t` (mildly preferring the closest); `t` if nothing is there.
        static func snap(_ t: Double, in rise: [Float], fs: Double, radius: Double) -> Double {
            guard !rise.isEmpty else { return t }
            let hop = Double(fineHop), block = Double(fineBlock)
            let lo = max(0, Int((((t - radius) * fs - block) / hop).rounded(.up)))
            let hi = min(rise.count - 1, Int((((t + radius) * fs - block) / hop).rounded(.down)))
            guard hi >= lo else { return t }
            var best = -1
            var bestScore: Float = 0
            for m in lo...hi {
                let time = (Double(m) * hop + block) / fs
                let score = rise[m] * Float(1 - 0.4 * abs(time - t) / radius)
                if score > bestScore { bestScore = score; best = m }
            }
            return best >= 0 ? (Double(best) * hop + block) / fs : t
        }

        struct Line {
            var origin: Double
            var period: Double
            var rms: Double
            var kept: Int
            /// 90th percentile of |residual| over every tracked beat, outliers included: catches slow drift
            /// (live bands) that the outlier-trimmed rms hides.
            var p90: Double
        }

        static func leastSquares(_ x: [Double], _ y: [Double], _ keep: [Bool]) -> (a: Double, b: Double)? {
            var n = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0
            for i in x.indices where keep[i] {
                n += 1; sx += x[i]; sy += y[i]; sxx += x[i] * x[i]; sxy += x[i] * y[i]
            }
            let denominator = n * sxx - sx * sx
            guard n >= 2, abs(denominator) > 1e-9 else { return nil }
            let b = (n * sxy - sx * sy) / denominator
            return ((sy - b * sx) / n, b)
        }

        /// Straight line `time = origin + period × beatIndex` through the beat times, dropping outliers.
        static func robustLine(times: [Double], period: Double) -> Line {
            let n = times.count
            var index = [Double](repeating: 0, count: n)
            var k = 0.0
            for i in 1..<n {
                k += max(1, ((times[i] - times[i - 1]) / period).rounded())
                index[i] = k
            }
            var keep = [Bool](repeating: true, count: n)
            var a = times[0], b = period
            for threshold in [0.30, 0.15, 0.08] {
                if let fit = leastSquares(index, times, keep), fit.b > 0.1 { a = fit.a; b = fit.b }
                let next = (0..<n).map { abs(times[$0] - (a + b * index[$0])) <= threshold * period }
                if next.filter({ $0 }).count >= 8 { keep = next }
            }
            if let fit = leastSquares(index, times, keep), fit.b > 0.1 { a = fit.a; b = fit.b }
            var sumSquares = 0.0
            var kept = 0
            for i in 0..<n where keep[i] {
                let residual = times[i] - (a + b * index[i])
                sumSquares += residual * residual
                kept += 1
            }
            let all = (0..<n).map { abs(times[$0] - (a + b * index[$0])) }.sorted()
            let p90 = all[min(n - 1, Int(Double(n) * 0.9))]
            return Line(origin: a, period: b, rms: (sumSquares / Double(max(kept, 1))).squareRoot(), kept: kept, p90: p90)
        }

        /// A perfectly steady grid over the whole song, starting at the first beat at or after 0 (−40 ms of slack, clamped).
        static func steadyBeats(origin: Double, period: Double, duration: Double) -> [Double] {
            guard period > 0.05 else { return [] }
            let first = Int(((-0.04 - origin) / period).rounded(.up))
            let last = Int(((duration - 0.1 - origin) / period).rounded(.down))
            guard last >= first else { return [] }
            var beats: [Double] = []
            beats.reserveCapacity(last - first + 1)
            for k in first...last {
                let t = (max(0, origin + Double(k) * period) * 1_000).rounded() / 1_000
                if let previous = beats.last, t <= previous { continue }
                beats.append(t)
            }
            return beats
        }

        /// Beats and their BPM: DP tracking at the estimated tempo, snapped onto transients, then a straight-line fit.
        /// Steady material gets an exactly steady grid; anything else keeps the tracked beats.
        static func beatGrid(onset: [Float], tempo: Tempo, spectrum: Spectrogram, signal: [Float],
                             duration: Double) -> (beats: [Double], bpm: Double) {
            let periodSeconds = 60 / tempo.bpm
            let frames = trackBeats(onset: onset, period: periodSeconds * spectrum.fps)
            guard frames.count >= 8 else { return ([], tempo.bpm.rounded(toPlaces: 2)) }
            let rise = fineOnsets(signal)
            let radius = min(0.06, periodSeconds / 3)
            var times: [Double] = []
            for frame in frames {
                let estimate = (Double(frame * Spectrogram.hop) + 0.65 * Double(Spectrogram.window)) / spectrum.fs
                let t = snap(estimate, in: rise, fs: spectrum.fs, radius: radius)
                if let previous = times.last, t <= previous + 0.05 { continue }
                times.append(t)
            }
            guard times.count >= 8 else { return ([], tempo.bpm.rounded(toPlaces: 2)) }

            let line = robustLine(times: times, period: periodSeconds)
            if line.rms <= 0.05 * line.period, Double(line.kept) >= 0.9 * Double(times.count), line.p90 <= 0.08 * line.period {
                return (steadyBeats(origin: line.origin, period: line.period, duration: duration), (60 / line.period).rounded(toPlaces: 2))
            }
            let beats = times.map { ($0 * 1_000).rounded() / 1_000 }
            let span = beats[beats.count - 1] - beats[0]
            return (beats, span > 0 ? (60 * Double(beats.count - 1) / span).rounded(toPlaces: 2) : tempo.bpm.rounded(toPlaces: 2))
        }

        /// Which of the 4 beat phases starts the bars: the one whose beats carry the most kick-band onset energy
        /// plus harmonic change.
        static func downbeatPhase(beats: [Double], bpm: Double, spectrum: Spectrogram, chroma: Chroma) -> Int {
            guard beats.count >= 8 else { return 0 }
            let period = 60 / bpm
            let lows = beats.map { Double(spectrum.kickFlux(at: $0)) }
            let changes = beats.map { chroma.change(at: $0, period: period) }
            let lowMean = max(lows.reduce(0, +) / Double(lows.count), 1e-9)
            let changeMean = max(changes.reduce(0, +) / Double(changes.count), 1e-9)
            var score = [Double](repeating: 0, count: 4)
            var count = [Double](repeating: 0, count: 4)
            for i in beats.indices {
                score[i % 4] += lows[i] / lowMean + changes[i] / changeMean
                count[i % 4] += 1
            }
            var best = 0
            var bestScore = -Double.infinity
            for p in 0..<4 {
                let value = score[p] / max(count[p], 1)
                if value > bestScore + 1e-9 { best = p; bestScore = value }
            }
            return best
        }
    }
}

// MARK: - Song structure

extension TrackAnalyzer {
    fileprivate enum Structure {
        /// Mean spectral power and the tonal share of the vocal band (0…1) for each bar.
        static func barStats(downbeats: [Double], barSeconds: Double, spectrum: Spectrogram) -> (energy: [Double], vocal: [Double]) {
            var energy: [Double] = []
            var vocal: [Double] = []
            for (i, start) in downbeats.enumerated() {
                let end = i + 1 < downbeats.count ? downbeats[i + 1] : start + barSeconds
                let range = spectrum.frames(from: start, to: end)
                var total = 0.0, voice = 0.0
                for f in range {
                    total += Double(spectrum.energy[f])
                    voice += Double(spectrum.vocalTonal[f])
                }
                energy.append(total / Double(max(range.count, 1)))
                vocal.append(total > 1e-12 ? voice / total : 0)
            }
            return (energy, vocal)
        }

        /// Scales the raw per-bar vocal share to 0…1 relative to the song (10th–90th percentile), smooths it over
        /// about 2 bars, rounds to 2 decimals.
        static func vocalActivity(raw: [Double]) -> [Double] {
            guard !raw.isEmpty else { return [] }
            let sorted = raw.sorted()
            let high = DSP.percentile(sorted, 0.9)
            let low = min(DSP.percentile(sorted, 0.1), 0.5 * high)
            let span = max(high - low, 1e-9)
            let scaled = raw.map { DSP.clamp(($0 - low) / span) }
            return scaled.indices.map { i in
                let before = scaled[max(0, i - 1)], after = scaled[min(scaled.count - 1, i + 1)]
                return ((0.25 * before + 0.5 * scaled[i] + 0.25 * after) * 100).rounded() / 100
            }
        }

        /// 8-bar phrases from bar 1 (4, 2 or 1 bars if the song is too short for three). First is the intro, last the
        /// outro; the rest by loudness (top third chorus, others verse; nearly vocal-free ones instrumental).
        static func phrases(bars: Int, energy: [Double], vocal: [Double]) -> [Phrase] {
            guard bars > 0 else { return [] }
            var length = 8
            while length > 1 && (bars + length - 1) / length < 3 { length /= 2 }
            var spans: [(start: Int, count: Int)] = []
            var start = 1
            while start <= bars {
                spans.append((start, min(length, bars - start + 1)))
                start += length
            }
            func mean(_ values: [Double], _ span: (start: Int, count: Int)) -> Double {
                let lo = span.start - 1, hi = min(values.count, lo + span.count)
                guard hi > lo else { return 0 }
                return values[lo..<hi].reduce(0, +) / Double(hi - lo)
            }
            let energies = spans.map { mean(energy, $0) }
            let vocals = spans.map { mean(vocal, $0) }
            var labels = [Phrase.Label](repeating: .verse, count: spans.count)
            labels[0] = .intro
            if spans.count >= 3 {
                labels[spans.count - 1] = .outro
                let middle = Array(1..<(spans.count - 1))
                let choruses = max(1, Int((Double(middle.count) / 3).rounded()))
                for i in middle.sorted(by: { energies[$0] > energies[$1] }).prefix(choruses) { labels[i] = .chorus }
                for i in middle where vocals[i] < 0.12 { labels[i] = .instrumental }
            }
            return zip(spans, labels).map { Phrase(startBar: $0.0.start, bars: $0.0.count, label: $0.1) }
        }

        /// 3–5 phrase starts, best first: vocal-free ones (intro, instrumental, others), the first chorus, then the rest.
        static func entryCues(phrases: [Phrase], vocal: [Double], downbeats: [Double]) -> [EntryCue] {
            func vocalAt(_ bar: Int) -> Double { vocal.indices.contains(bar - 1) ? vocal[bar - 1] : 0 }
            func priority(_ phrase: Phrase) -> Int {
                switch phrase.label {
                case .intro: 0
                case .instrumental: 1
                case .outro: 3
                default: 2
                }
            }
            let free = phrases.filter { vocalAt($0.startBar) < 0.3 }
                .sorted { (priority($0), $0.startBar) < (priority($1), $1.startBar) }
            var ordered = Array(free.prefix(3))
            if let chorus = phrases.first(where: { $0.label == .chorus }), !ordered.contains(where: { $0.startBar == chorus.startBar }) {
                ordered.append(chorus)
            }
            let chosen = Set(ordered.map(\.startBar))
            ordered.append(contentsOf: free.dropFirst(3).filter { !chosen.contains($0.startBar) })
            let taken = Set(ordered.map(\.startBar))
            let rest = phrases.filter { !taken.contains($0.startBar) }
                .sorted { (vocalAt($0.startBar), $0.startBar) < (vocalAt($1.startBar), $1.startBar) }
            ordered.append(contentsOf: rest)
            return ordered.prefix(5).enumerated().map { rank, phrase in
                EntryCue(rank: rank + 1, bar: phrase.startBar, time: downbeats[phrase.startBar - 1],
                         label: phrase.label.rawValue.capitalized, vocalFree: vocalAt(phrase.startBar) < 0.3)
            }
        }

        /// `mix_in` (bar 1), `mix_out` (last phrase start leaving at least 8 bars, else the last phrase start) and
        /// `vocal_start` (first bar over 0.5).
        static func cuePoints(phrases: [Phrase], vocal: [Double], downbeats: [Double]) -> [CuePoint] {
            var cues = [CuePoint(name: "mix_in", time: downbeats[0], bar: 1)]
            let bars = downbeats.count
            let starts = phrases.map(\.startBar)
            if let out = starts.last(where: { bars - $0 + 1 >= 8 }) ?? starts.last, out > 1 {
                cues.append(CuePoint(name: "mix_out", time: downbeats[out - 1], bar: out))
            }
            if let index = vocal.firstIndex(where: { $0 > 0.5 }), index < bars {
                cues.append(CuePoint(name: "vocal_start", time: downbeats[index], bar: index + 1))
            }
            return cues.sorted { $0.time < $1.time }
        }

        /// 1–10 from the mean level (−30 dBFS → 1, −8 dBFS → 10), blended 70/30 with onset density.
        static func energy(rmsDB: Double, onset: [Float], duration: Double) -> Int {
            let level = DSP.clamp((rmsDB + 30) / 22)
            var peaks = 0
            if onset.count > 2 {
                for i in 1..<(onset.count - 1) where onset[i] > 1 && onset[i] >= onset[i - 1] && onset[i] > onset[i + 1] { peaks += 1 }
            }
            let busy = DSP.clamp((Double(peaks) / max(duration, 1) - 1) / 5)
            return min(10, max(1, Int((1 + 9 * (0.7 * level + 0.3 * busy)).rounded())))
        }
    }
}

// MARK: - Waveform

extension TrackAnalyzer {
    fileprivate enum Waveform {
        static let pointsPerSecond = 100

        /// 100 points per second at the original rate: peak of the loudest channel, plus low (< 250 Hz), mid and high
        /// (> 2 kHz) band envelopes from one-pole filters. All 0…1.
        static func make(channels: [[Float]], mono: [Float], sampleRate: Double) -> WaveformFile {
            let count = mono.count
            let hop = sampleRate / Double(pointsPerSecond)
            let points = max(1, Int((Double(count) / hop).rounded(.up)))
            var peaks = [Float](repeating: 0, count: points)
            var lows = peaks, mids = peaks, highs = peaks
            let lowRate = Float(1 - exp(-2 * Double.pi * 250 / sampleRate))
            let highRate = Float(1 - exp(-2 * Double.pi * 2_000 / sampleRate))
            var lowState: Float = 0, highState: Float = 0
            mono.withUnsafeBufferPointer { x in
                for i in 0..<points {
                    let start = min(count, Int(Double(i) * hop))
                    let end = min(count, Int(Double(i + 1) * hop))
                    var lo: Float = 0, mi: Float = 0, hi: Float = 0
                    var j = start
                    while j < end {
                        let v = x[j]
                        lowState += lowRate * (v - lowState)
                        highState += highRate * (v - highState)
                        lo = max(lo, abs(lowState))
                        mi = max(mi, abs(highState - lowState))
                        hi = max(hi, abs(v - highState))
                        j += 1
                    }
                    lows[i] = lo
                    mids[i] = mi
                    highs[i] = hi
                }
            }
            for channel in channels where channel.count >= count {
                channel.withUnsafeBufferPointer { p in
                    for i in 0..<points {
                        let start = min(count, Int(Double(i) * hop))
                        let end = min(count, Int(Double(i + 1) * hop))
                        guard end > start else { continue }
                        var peak: Float = 0
                        vDSP_maxmgv(p.baseAddress! + start, 1, &peak, vDSP_Length(end - start))
                        peaks[i] = max(peaks[i], peak)
                    }
                }
            }
            let peakMax = max(peaks.max() ?? 0, 1e-9)
            let bandMax = max(lows.max() ?? 0, mids.max() ?? 0, highs.max() ?? 0, 1e-9)
            func scaled(_ values: [Float], _ divisor: Float) -> [Float] {
                values.map { min(1, max(0, ($0 / divisor * 1_000).rounded() / 1_000)) }
            }
            return WaveformFile(peaks: scaled(peaks, peakMax), low: scaled(lows, bandMax), mid: scaled(mids, bandMax),
                                high: scaled(highs, bandMax), pointsPerSecond: pointsPerSecond)
        }
    }
}
