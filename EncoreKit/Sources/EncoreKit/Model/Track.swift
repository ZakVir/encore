import Foundation

public enum CleanStatus: String, Codable, Sendable, CaseIterable {
    case clean = "CLEAN"
    case suspect = "SUSPECT"
    case explicit = "EXPLICIT"
}

public struct Track: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var artist: String
    public var album: String?
    /// Seconds.
    public var duration: Double
    public var bpm: Double
    public var bpmConfidence: Double
    /// Musical key, e.g. "A minor".
    public var key: String
    /// Camelot code, e.g. "8A".
    public var camelot: String
    /// 1–10.
    public var energy: Int
    public var genre: String
    public var language: String
    public var cleanStatus: CleanStatus
    public var userAdded: Bool
    public var mustPlay: Bool
    /// Integrated loudness of `file`, LUFS.
    public var loudnessLUFS: Double?

    // Package-relative paths.
    public var file: String
    public var stems: Stems?
    public var analysis: String?
    public var lyrics: String?
    public var waveform: String?
    public var art: String?

    public var cuePoints: [CuePoint]

    // Skip data for Emergency Skip (B5).
    public var beatgrid: Beatgrid
    public var phrases: [Phrase]
    /// One value per bar, 0 (no vocals) … 1 (lead vocal), from the vocal stem.
    public var vocalActivity: [Double]
    /// 3–5 ranked places a skip may land, best first.
    public var entryCues: [EntryCue]

    enum CodingKeys: String, CodingKey {
        case id, title, artist, album, duration, bpm, key, camelot, energy, genre, language, file, stems
        case analysis, lyrics, waveform, art, beatgrid, phrases
        case bpmConfidence = "bpm_confidence"
        case cleanStatus = "clean_status"
        case userAdded = "user_added"
        case mustPlay = "must_play"
        case loudnessLUFS = "loudness_lufs"
        case cuePoints = "cue_points"
        case vocalActivity = "vocal_activity"
        case entryCues = "entry_cues"
    }

    public init(id: String, title: String, artist: String, album: String? = nil, duration: Double, bpm: Double,
                bpmConfidence: Double = 1, key: String, camelot: String, energy: Int, genre: String,
                language: String = "en", cleanStatus: CleanStatus = .clean, userAdded: Bool = false,
                mustPlay: Bool = false, loudnessLUFS: Double? = nil, file: String, stems: Stems? = nil,
                analysis: String? = nil, lyrics: String? = nil, waveform: String? = nil, art: String? = nil,
                cuePoints: [CuePoint] = [], beatgrid: Beatgrid, phrases: [Phrase] = [],
                vocalActivity: [Double] = [], entryCues: [EntryCue] = []) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.bpm = bpm
        self.bpmConfidence = bpmConfidence
        self.key = key
        self.camelot = camelot
        self.energy = energy
        self.genre = genre
        self.language = language
        self.cleanStatus = cleanStatus
        self.userAdded = userAdded
        self.mustPlay = mustPlay
        self.loudnessLUFS = loudnessLUFS
        self.file = file
        self.stems = stems
        self.analysis = analysis
        self.lyrics = lyrics
        self.waveform = waveform
        self.art = art
        self.cuePoints = cuePoints
        self.beatgrid = beatgrid
        self.phrases = phrases
        self.vocalActivity = vocalActivity
        self.entryCues = entryCues
    }

    public func cue(_ name: String) -> CuePoint? { cuePoints.first { $0.name == name } }

    /// Time in seconds of the start of a 1-based bar, from the downbeat grid.
    public func time(ofBar bar: Int) -> Double? {
        let index = bar - 1
        guard beatgrid.downbeats.indices.contains(index) else { return nil }
        return beatgrid.downbeats[index]
    }

    public var barCount: Int { beatgrid.downbeats.count }
}

public struct Stems: Codable, Sendable, Equatable {
    public var vocals: String?
    public var drums: String?
    public var bass: String?
    public var other: String?
    /// Everything except vocals. Needed to drop vocals out instantly during a skip.
    public var instrumental: String?

    public init(vocals: String? = nil, drums: String? = nil, bass: String? = nil, other: String? = nil,
                instrumental: String? = nil) {
        self.vocals = vocals
        self.drums = drums
        self.bass = bass
        self.other = other
        self.instrumental = instrumental
    }

    var allPaths: [String] { [vocals, drums, bass, other, instrumental].compactMap { $0 } }
}

public struct CuePoint: Codable, Sendable, Equatable {
    /// `mix_in`, `mix_out`, `drop`, `vocal_start`, `hook`, …
    public var name: String
    public var time: Double
    public var bar: Int?

    public init(name: String, time: Double, bar: Int? = nil) {
        self.name = name
        self.time = time
        self.bar = bar
    }
}

public struct Beatgrid: Codable, Sendable, Equatable {
    /// Every beat, seconds, ascending.
    public var beats: [Double]
    /// Every downbeat (bar start), seconds, ascending. Bar 1 = `downbeats[0]`.
    public var downbeats: [Double]
    public var beatsPerBar: Int

    enum CodingKeys: String, CodingKey {
        case beats, downbeats
        case beatsPerBar = "beats_per_bar"
    }

    public init(beats: [Double], downbeats: [Double], beatsPerBar: Int = 4) {
        self.beats = beats
        self.downbeats = downbeats
        self.beatsPerBar = beatsPerBar
    }

    /// A steady grid, for synthetic or perfectly quantised material.
    public static func steady(bpm: Double, duration: Double, firstBeat: Double = 0, beatsPerBar: Int = 4) -> Beatgrid {
        let period = 60 / bpm
        var beats: [Double] = []
        var time = firstBeat
        while time < duration {
            beats.append((time * 1000).rounded() / 1000)
            time += period
        }
        let downbeats = stride(from: 0, to: beats.count, by: beatsPerBar).map { beats[$0] }
        return Beatgrid(beats: beats, downbeats: downbeats, beatsPerBar: beatsPerBar)
    }

    public func nextBeat(after time: Double) -> Double? { beats.first { $0 >= time } }
    public func nextDownbeat(after time: Double) -> Double? { downbeats.first { $0 >= time } }

    /// 1-based bar containing `time`.
    public func bar(at time: Double) -> Int {
        var low = 0, high = downbeats.count
        while low < high {
            let mid = (low + high) / 2
            if downbeats[mid] <= time { low = mid + 1 } else { high = mid }
        }
        return max(1, low)
    }
}

public struct Phrase: Codable, Sendable, Equatable {
    public enum Label: String, Codable, Sendable {
        case intro, verse, prechorus = "pre_chorus", chorus, drop, breakdown, build, bridge, outro, instrumental
    }

    /// 1-based bar where the phrase starts.
    public var startBar: Int
    public var bars: Int
    public var label: Label

    enum CodingKeys: String, CodingKey {
        case bars, label
        case startBar = "start_bar"
    }

    public init(startBar: Int, bars: Int, label: Label) {
        self.startBar = startBar
        self.bars = bars
        self.label = label
    }
}

public struct EntryCue: Codable, Sendable, Equatable {
    public var rank: Int
    public var bar: Int
    public var time: Double
    public var label: String
    public var vocalFree: Bool

    enum CodingKeys: String, CodingKey {
        case rank, bar, time, label
        case vocalFree = "vocal_free"
    }

    public init(rank: Int, bar: Int, time: Double, label: String, vocalFree: Bool) {
        self.rank = rank
        self.bar = bar
        self.time = time
        self.label = label
        self.vocalFree = vocalFree
    }
}
