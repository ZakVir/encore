package app.encore.android.kit

import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class Block(
    var id: String,
    var name: String,
    var kind: Kind = Kind.MAIN,
    /** Planned start, seconds from the start of the mix. */
    @SerialName("planned_start") var plannedStart: Double,
    /** 1-10. */
    @SerialName("energy_target") var energyTarget: Int? = null,
    var entries: List<BlockEntry>,
    /**
     * Transition ids between consecutive entries (count = entries.count - 1),
     * plus optionally the transition out of this block into the next one, last.
     */
    @SerialName("transition_ids") var transitionIDs: List<String> = emptyList(),
    /** Set when `kind == MOMENT`. */
    @SerialName("moment_id") var momentID: String? = null,
) {
    @Serializable
    enum class Kind(val rawValue: String) {
        @SerialName("main") MAIN("main"),
        @SerialName("moment") MOMENT("moment"),
    }
}

@Serializable
data class BlockEntry(
    @SerialName("track_id") var trackID: String,
    /** Seconds into the track where it starts playing (null = from the mix-in point / start). */
    @SerialName("play_from") var playFrom: Double? = null,
    /** Seconds into the track where it stops (null = to the mix-out point / end). */
    @SerialName("play_to") var playTo: Double? = null,
    /** Sections removed from the middle (playlist sets only). */
    var cuts: List<Cut>? = null,
    /** Fade over the last seconds of this song (playlist sets only; null or 0 = ends as is). */
    @SerialName("fade_out_seconds") var fadeOutSeconds: Double? = null,
    /** Moments silenced in place (track seconds), e.g. explicit words. The song keeps its length. */
    var mutes: List<Cut>? = null,
) {
    /** A section of the track left out (track seconds); playback jumps from `from` to `to`. */
    @Serializable
    data class Cut(var from: Double, var to: Double) {
        val length: Double get() = max(0.0, to - from)
    }

    /** Cuts inside `from..to`, sorted and merged, clipped to that range. */
    fun keptCuts(from: Double, to: Double): List<Cut> {
        val clipped = (cuts ?: emptyList()).map { Cut(max(from, it.from), min(to, it.to)) }
            .filter { it.length > 0.01 }.sortedBy { it.from }
        val merged = mutableListOf<Cut>()
        for (cut in clipped) {
            val last = merged.lastOrNull()
            if (last != null && cut.from <= last.to) {
                merged[merged.size - 1] = Cut(last.from, max(last.to, cut.to))
            } else {
                merged.add(cut)
            }
        }
        return merged
    }
}

@Serializable
enum class Technique(val rawValue: String) {
    @SerialName("blend") BLEND("blend"),
    @SerialName("quick_blend") QUICK_BLEND("quick_blend"),
    @SerialName("cut") CUT("cut"),
    @SerialName("echo_out") ECHO_OUT("echo_out"),
    @SerialName("filter_sweep") FILTER_SWEEP("filter_sweep"),
    @SerialName("vocal_drop") VOCAL_DROP("vocal_drop"),
    @SerialName("acapella_tease") ACAPELLA_TEASE("acapella_tease"),
    @SerialName("backspin") BACKSPIN("backspin"),
    @SerialName("brake") BRAKE("brake"),
    @SerialName("bridge_edit") BRIDGE_EDIT("bridge_edit"),
    @SerialName("fade") FADE("fade");

    val displayName: String
        get() = when (this) {
            BLEND -> "Blend"
            QUICK_BLEND -> "Quick Blend"
            CUT -> "Cut"
            ECHO_OUT -> "Echo Out"
            FILTER_SWEEP -> "Filter Sweep"
            VOCAL_DROP -> "Vocal Drop"
            ACAPELLA_TEASE -> "Acapella Tease"
            BACKSPIN -> "Backspin"
            BRAKE -> "Brake"
            BRIDGE_EDIT -> "Bridge Edit"
            FADE -> "Fade"
        }

    /** One plain sentence on what the style does (the Mac's `Technique.styleDescription`). */
    val styleDescription: String
        get() = when (this) {
            BLEND -> "Both songs play together while the bass swaps from one to the other."
            QUICK_BLEND -> "A short overlap that brings the next song in quickly."
            CUT -> "A clean cut to the next song on the downbeat."
            ECHO_OUT -> "The outgoing song trails off in an echo as the next one starts."
            FILTER_SWEEP -> "A filter sweeps the outgoing song away as the next one comes in."
            VOCAL_DROP -> "The outgoing vocals drop out before the next song arrives."
            ACAPELLA_TEASE -> "Only the vocals of the next song play first, then the full song drops in."
            BACKSPIN -> "The outgoing song spins back before the next one starts."
            BRAKE -> "The outgoing song slows to a stop before the next one starts."
            BRIDGE_EDIT -> "A short edit bridges the two songs."
            FADE -> "The outgoing song fades out as the next one fades in."
        }
}

/** Automation lane names. Values are normalised 0-1 over normalised 0-1 transition time. */
@Serializable
enum class AutomationLane(val rawValue: String) {
    @SerialName("vol_out") VOL_OUT("vol_out"),
    @SerialName("vol_in") VOL_IN("vol_in"),
    @SerialName("low_out") LOW_OUT("low_out"),
    @SerialName("low_in") LOW_IN("low_in"),
    @SerialName("mid") MID("mid"),
    @SerialName("high") HIGH("high"),
    @SerialName("hp_in") HP_IN("hp_in"),
    @SerialName("lp_out") LP_OUT("lp_out"),
    @SerialName("fx_send") FX_SEND("fx_send"),
    @SerialName("echo_feedback") ECHO_FEEDBACK("echo_feedback"),
}

@Serializable
data class CurvePoint(var t: Double, var v: Double)

@Serializable
data class TempoPlan(
    @SerialName("from_bpm") var fromBPM: Double,
    @SerialName("to_bpm") var toBPM: Double,
    var curve: Curve = Curve.S_CURVE,
    /** Bars after the outgoing track is gone over which the incoming returns to its natural tempo. */
    @SerialName("ramp_back_bars") var rampBackBars: Int = 8,
) {
    @Serializable
    enum class Curve(val rawValue: String) {
        @SerialName("none") NONE("none"),
        @SerialName("linear") LINEAR("linear"),
        @SerialName("s_curve") S_CURVE("s_curve"),
    }
}

@Serializable
data class StemChoice(
    var outgoing: Source = Source.FULL,
    var incoming: Source = Source.FULL,
) {
    @Serializable
    enum class Source(val rawValue: String) {
        @SerialName("full") FULL("full"),
        @SerialName("instrumental") INSTRUMENTAL("instrumental"),
        @SerialName("acapella") ACAPELLA("acapella"),
    }
}

@Serializable
data class QCResult(
    var status: Status = Status.UNCHECKED,
    var notes: List<String> = emptyList(),
) {
    @Serializable
    enum class Status(val rawValue: String) {
        @SerialName("PASS") PASS("PASS"),
        @SerialName("WARN") WARN("WARN"),
        @SerialName("FAIL") FAIL("FAIL"),
        @SerialName("UNCHECKED") UNCHECKED("UNCHECKED"),
    }
}

@Serializable
data class Transition(
    var id: String,
    var from: String,
    var to: String,
    var technique: Technique,
    /** 1-based bar in the outgoing track where the transition starts. */
    @SerialName("out_bar") var outBar: Int,
    /** 1-based bar in the incoming track that lines up with `outBar`. */
    @SerialName("in_bar") var inBar: Int,
    @SerialName("length_bars") var lengthBars: Int,
    @SerialName("tempo_plan") var tempoPlan: TempoPlan? = null,
    /** Lane name (see [AutomationLane.rawValue]) to curve. */
    var automation: Map<String, List<CurvePoint>> = emptyMap(),
    var stems: StemChoice = StemChoice(),
    var reason: String,
    var qc: QCResult = QCResult(),
    var locked: Boolean = false,
    @SerialName("segment_id") var segmentID: String? = null,
    var dirty: Boolean = true,
    /**
     * Which tracks' rendered audio has this transition's effects baked in ("outgoing", "incoming"). Moving the
     * matching bar strands those effects, so the app warns first.
     */
    @SerialName("baked_into") var bakedInto: List<String>? = null,
) {
    val bakedIntoOutgoing: Boolean get() = bakedInto?.contains("outgoing") ?: false
    val bakedIntoIncoming: Boolean get() = bakedInto?.contains("incoming") ?: false

    fun curve(lane: AutomationLane): List<CurvePoint>? = automation[lane.rawValue]
}

@Serializable
data class Moment(
    var id: String,
    var name: String,
    var kind: Kind,
    /** The block that holds this moment in the timeline. */
    @SerialName("block_id") var blockID: String,
    /** When true, the music fades out and waits before the moment (a hold point). */
    @SerialName("hold_before") var holdBefore: Boolean = false,
    var audio: List<MomentAudio>,
    var rules: MomentRules = MomentRules(),
    /** Group dances: e.g. garba that starts moderate and accelerates. */
    @SerialName("tempo_plan") var tempoPlan: TempoPlan? = null,
    @SerialName("cue_sheet") var cueSheet: List<CueSheetLine> = emptyList(),
    var performers: List<String> = emptyList(),
    var notes: String? = null,
) {
    @Serializable
    enum class Kind(val rawValue: String) {
        @SerialName("performance") PERFORMANCE("performance"),
        @SerialName("group_dance") GROUP_DANCE("group_dance"),
        @SerialName("couple_dance") COUPLE_DANCE("couple_dance"),
        @SerialName("entrance") ENTRANCE("entrance"),
        @SerialName("ceremony") CEREMONY("ceremony"),
        @SerialName("announcement") ANNOUNCEMENT("announcement"),
        @SerialName("slow_song") SLOW_SONG("slow_song"),
    }

    val duration: Double get() = audio.sumOf { it.outTime - it.inTime }
}

/** One piece of a moment's audio: a track region, or a pre-cut performance file. */
@Serializable
data class MomentAudio(
    @SerialName("track_id") var trackID: String? = null,
    /** Package-relative path to a pre-cut file (e.g. `segments/m-couple.flac`). */
    var file: String? = null,
    @SerialName("in") var inTime: Double,
    @SerialName("out") var outTime: Double,
)

@Serializable
data class MomentRules(
    @SerialName("no_transitions_inside") var noTransitionsInside: Boolean = true,
    @SerialName("hard_start") var hardStart: Boolean = true,
    @SerialName("pre_roll_seconds") var preRollSeconds: Double = 2.0,
    var countdown: Boolean = false,
    @SerialName("fade_out_seconds") var fadeOutSeconds: Double = 0.0,
    /** What plays after, e.g. a track id or a note. */
    var after: String? = null,
)

@Serializable
data class CueSheetLine(
    /** Seconds from the start of the moment. */
    var time: Double,
    var text: String,
)

@Serializable
data class HoldPoint(
    var id: String,
    @SerialName("after_track_id") var afterTrackID: String,
    /** 1-based bar in that track where the fade starts (null = at its end / mix-out). */
    @SerialName("at_bar") var atBar: Int? = null,
    var label: String,
    @SerialName("moment_id") var momentID: String? = null,
    @SerialName("fade_out_seconds") var fadeOutSeconds: Double = 2.0,
)
