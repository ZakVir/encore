package app.encore.android.kit

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * One mix inside an event (format v2): dinner background, the dance party, a performance, cake cutting...
 * Tracks, transitions, moments and hold points are shared at the manifest's top level; a set has its own
 * timeline of blocks and says how it starts, ends, how loud it plays and how the night enters it.
 *
 * Decoding defaults follow the Swift `init(from:)` (so `kind` defaults to CUSTOM when the key is missing).
 */
@Serializable
data class MixSet(
    var id: String,
    var name: String,
    var kind: Kind = Kind.CUSTOM,
    var art: String? = null,
    var timeline: List<Block> = emptyList(),
    /** Hold point ids that belong to this set (null = any hold point after a track this set plays). */
    @SerialName("hold_points") var holdPoints: List<String>? = null,
    /** Moment ids that belong to this set. */
    var moments: List<String>? = null,
    var start: Start = Start(),
    var end: End = End(),
    /** Gain offset for the whole set, -18...0 dB. */
    @SerialName("level_db") var levelDB: Double = 0.0,
    var entry: Entry = Entry(),
    var style: Style = Style.MIX,
    /** Playlist sets: silence between songs, seconds. */
    @SerialName("gap_seconds") var gapSeconds: Double? = null,
) {
    @Serializable
    enum class Kind(val rawValue: String) {
        @SerialName("background") BACKGROUND("background"),
        @SerialName("dance") DANCE("dance"),
        @SerialName("performance") PERFORMANCE("performance"),
        @SerialName("ceremony") CEREMONY("ceremony"),
        @SerialName("entrance") ENTRANCE("entrance"),
        @SerialName("group_dance") GROUP_DANCE("group_dance"),
        @SerialName("slow") SLOW("slow"),
        @SerialName("custom") CUSTOM("custom");

        val displayName: String
            get() = when (this) {
                BACKGROUND -> "Background"
                DANCE -> "Dance"
                PERFORMANCE -> "Performance"
                CEREMONY -> "Ceremony"
                ENTRANCE -> "Entrance"
                GROUP_DANCE -> "Group Dance"
                SLOW -> "Slow Dance"
                CUSTOM -> "Set"
            }
    }

    @Serializable
    data class Start(
        var mode: Mode = Mode.MANUAL,
        /** Local `HH:mm` in `event.timezone`; only with `AT_TIME`. */
        var time: String? = null,
    ) {
        @Serializable
        enum class Mode(val rawValue: String) {
            @SerialName("manual") MANUAL("manual"),
            @SerialName("at_time") AT_TIME("at_time"),
            @SerialName("after_previous") AFTER_PREVIOUS("after_previous"),
        }
    }

    @Serializable
    data class End(
        var mode: Mode = Mode.STOP,
        /** `LOOP`: transition from the set's last song back to one of its first songs. */
        @SerialName("loop_transition_id") var loopTransitionID: String? = null,
        /** `NEXT_SET`: transition from the set's last song into the next set's first song. */
        @SerialName("exit_transition_id") var exitTransitionID: String? = null,
        /**
         * The set that follows (`NEXT_SET`, `HOLD`, or `STOP` into an `AFTER_PREVIOUS` set).
         * Defaults to the next set in `default_set_order`.
         */
        @SerialName("next_set_id") var nextSetID: String? = null,
        /** Fade length for `STOP` and `HOLD`, seconds. */
        @SerialName("fade_out_seconds") var fadeOutSeconds: Double? = null,
    ) {
        @Serializable
        enum class Mode(val rawValue: String) {
            @SerialName("loop") LOOP("loop"),
            @SerialName("next_set") NEXT_SET("next_set"),
            @SerialName("stop") STOP("stop"),
            @SerialName("hold") HOLD("hold"),
        }

        val fadeSeconds: Double get() = fadeOutSeconds ?: 2.0
    }

    /** How the night enters this set when the host starts it while something else is playing. */
    @Serializable
    data class Entry(
        var technique: Technique = Technique.QUICK_BLEND,
        var timing: Timing = Timing.NEXT_BAR,
        @SerialName("length_bars") var lengthBars: Int = 2,
        /** Which entry cue of the set's first song to land on (1 = best). */
        @SerialName("entry_cue_rank") var entryCueRank: Int = 1,
    ) {
        @Serializable
        enum class Timing(val rawValue: String) {
            @SerialName("next_bar") NEXT_BAR("next_bar"),
            @SerialName("phrase_end") PHRASE_END("phrase_end"),
            @SerialName("now") NOW("now");

            val skipTiming: SkipTiming
                get() = when (this) {
                    NEXT_BAR -> SkipTiming.NEXT_BAR
                    PHRASE_END -> SkipTiming.PHRASE_END
                    NOW -> SkipTiming.NEXT_BEAT
                }

            val displayName: String
                get() = when (this) {
                    NEXT_BAR -> "Next Bar"
                    PHRASE_END -> "End of Phrase"
                    NOW -> "Now"
                }
        }

        companion object {
            /** Allowed: echo_out, filter_sweep, fade, quick_blend, cut. */
            val allowedTechniques: List<Technique> =
                listOf(Technique.ECHO_OUT, Technique.FILTER_SWEEP, Technique.FADE, Technique.QUICK_BLEND, Technique.CUT)
        }
    }

    /**
     * `MIX`: songs blend through planned transitions. `PLAYLIST`: each song plays on its own (trims, cuts and
     * fades from its entry), one after another, in the order the host sets.
     */
    @Serializable
    enum class Style(val rawValue: String) {
        @SerialName("mix") MIX("mix"),
        @SerialName("playlist") PLAYLIST("playlist");

        val displayName: String get() = if (this == MIX) "Mix" else "Playlist"
    }

    val isPlaylist: Boolean get() = style == Style.PLAYLIST

    /** Track ids in planned order. */
    val playOrder: List<String> get() = timeline.flatMap { block -> block.entries.map { it.trackID } }
    val firstTrackID: String? get() = playOrder.firstOrNull()
    val lastTrackID: String? get() = playOrder.lastOrNull()
    val isEmpty: Boolean get() = timeline.all { it.entries.isEmpty() && it.momentID == null }

    /** "At 8:15 PM", "When you tap", "After Dinner". */
    fun startDescription(previous: MixSet?): String = when (start.mode) {
        Start.Mode.MANUAL -> "When you tap"
        Start.Mode.AFTER_PREVIOUS -> previous?.let { "After ${it.name}" } ?: "After the previous set"
        Start.Mode.AT_TIME -> start.time?.let { "At ${clockLabel(it)}" } ?: "At a set time"
    }

    /** "-8 dB" style label for this set's level (see [dbLabel]). */
    val levelLabel: String get() = dbLabel(levelDB)

    companion object {
        val levelRange: ClosedFloatingPointRange<Double> = -18.0..0.0

        /** The id a v1 file's top-level timeline gets as its one set. */
        const val legacyID: String = "main"

        /** A v1 file's timeline as one set ("Main"): plays exactly as before. */
        fun legacy(timeline: List<Block>): MixSet =
            MixSet(id = legacyID, name = "Main", kind = Kind.DANCE, timeline = timeline)

        /** "20:15" -> "8:15 PM". */
        fun clockLabel(hhmm: String): String {
            val parts = hhmm.split(":").filter { it.isNotEmpty() }.mapNotNull { it.toIntOrNull() }
            if (parts.size != 2) return hhmm
            val hour = if (parts[0] % 12 == 0) 12 else parts[0] % 12
            return fmt("%d:%02d %s", hour, parts[1], if (parts[0] < 12) "AM" else "PM")
        }

        /** "−8 dB" (a real minus sign), "0 dB", "+3 dB". */
        fun dbLabel(level: Double): String {
            val rounded = swiftRound(level).toInt()
            return if (rounded == 0) "0 dB" else "${if (rounded < 0) "\u2212" else "+"}${kotlin.math.abs(rounded)} dB"
        }
    }
}
