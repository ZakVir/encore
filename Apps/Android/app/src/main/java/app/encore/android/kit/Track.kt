package app.encore.android.kit

import kotlin.math.max
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
enum class CleanStatus(val rawValue: String) {
    @SerialName("CLEAN") CLEAN("CLEAN"),
    @SerialName("SUSPECT") SUSPECT("SUSPECT"),
    @SerialName("EXPLICIT") EXPLICIT("EXPLICIT"),
}

@Serializable
data class Track(
    var id: String,
    var title: String,
    var artist: String,
    var album: String? = null,
    /** Seconds. */
    var duration: Double,
    var bpm: Double,
    @SerialName("bpm_confidence") var bpmConfidence: Double = 1.0,
    /** Musical key, e.g. "A minor". */
    var key: String,
    /** Camelot code, e.g. "8A". */
    var camelot: String,
    /** 1-10. */
    var energy: Int,
    var genre: String,
    var language: String = "en",
    @SerialName("clean_status") var cleanStatus: CleanStatus = CleanStatus.CLEAN,
    @SerialName("user_added") var userAdded: Boolean = false,
    @SerialName("must_play") var mustPlay: Boolean = false,
    /** Integrated loudness of `file`, LUFS. */
    @SerialName("loudness_lufs") var loudnessLUFS: Double? = null,

    // Package-relative paths.
    var file: String,
    var stems: Stems? = null,
    var analysis: String? = null,
    var lyrics: String? = null,
    var waveform: String? = null,
    var art: String? = null,

    @SerialName("cue_points") var cuePoints: List<CuePoint> = emptyList(),

    // Skip data for Emergency Skip.
    var beatgrid: Beatgrid,
    var phrases: List<Phrase> = emptyList(),
    /** One value per bar, 0 (no vocals) ... 1 (lead vocal), from the vocal stem. */
    @SerialName("vocal_activity") var vocalActivity: List<Double> = emptyList(),
    /** 3-5 ranked places a skip may land, best first. */
    @SerialName("entry_cues") var entryCues: List<EntryCue> = emptyList(),
) {
    fun cue(name: String): CuePoint? = cuePoints.firstOrNull { it.name == name }

    /** Time in seconds of the start of a 1-based bar, from the downbeat grid. */
    fun time(ofBar: Int): Double? = beatgrid.downbeats.getOrNull(ofBar - 1)

    val barCount: Int get() = beatgrid.downbeats.size
}

@Serializable
data class Stems(
    var vocals: String? = null,
    var drums: String? = null,
    var bass: String? = null,
    var other: String? = null,
    /** Everything except vocals. Needed to drop vocals out instantly during a skip. */
    var instrumental: String? = null,
) {
    val allPaths: List<String> get() = listOfNotNull(vocals, drums, bass, other, instrumental)
}

@Serializable
data class CuePoint(
    /** `mix_in`, `mix_out`, `drop`, `vocal_start`, `hook`, ... */
    var name: String,
    var time: Double,
    var bar: Int? = null,
)

@Serializable
data class Beatgrid(
    /** Every beat, seconds, ascending. */
    var beats: List<Double>,
    /** Every downbeat (bar start), seconds, ascending. Bar 1 = `downbeats[0]`. */
    var downbeats: List<Double>,
    @SerialName("beats_per_bar") var beatsPerBar: Int = 4,
) {
    fun nextBeat(after: Double): Double? = beats.firstOrNull { it >= after }
    fun nextDownbeat(after: Double): Double? = downbeats.firstOrNull { it >= after }

    /** 1-based bar containing `time`. */
    fun bar(at: Double): Int {
        var low = 0
        var high = downbeats.size
        while (low < high) {
            val mid = (low + high) / 2
            if (downbeats[mid] <= at) low = mid + 1 else high = mid
        }
        return max(1, low)
    }

    companion object {
        /** A steady grid, for synthetic or perfectly quantised material. */
        fun steady(bpm: Double, duration: Double, firstBeat: Double = 0.0, beatsPerBar: Int = 4): Beatgrid {
            val period = 60 / bpm
            val beats = mutableListOf<Double>()
            var time = firstBeat
            while (time < duration) {
                beats.add(swiftRound(time * 1000) / 1000)
                time += period
            }
            val downbeats = (0 until beats.size step beatsPerBar).map { beats[it] }
            return Beatgrid(beats, downbeats, beatsPerBar)
        }
    }
}

@Serializable
data class Phrase(
    /** 1-based bar where the phrase starts. */
    @SerialName("start_bar") var startBar: Int,
    var bars: Int,
    var label: Label,
) {
    @Serializable
    enum class Label(val rawValue: String) {
        @SerialName("intro") INTRO("intro"),
        @SerialName("verse") VERSE("verse"),
        @SerialName("pre_chorus") PRECHORUS("pre_chorus"),
        @SerialName("chorus") CHORUS("chorus"),
        @SerialName("drop") DROP("drop"),
        @SerialName("breakdown") BREAKDOWN("breakdown"),
        @SerialName("build") BUILD("build"),
        @SerialName("bridge") BRIDGE("bridge"),
        @SerialName("outro") OUTRO("outro"),
        @SerialName("instrumental") INSTRUMENTAL("instrumental"),
    }
}

@Serializable
data class EntryCue(
    var rank: Int,
    var bar: Int,
    var time: Double,
    var label: String,
    @SerialName("vocal_free") var vocalFree: Boolean,
)
