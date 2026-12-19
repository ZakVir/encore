package app.encore.android.kit

import kotlin.math.abs
import kotlin.math.min
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** When an Emergency Skip starts in the outgoing song. */
@Serializable
enum class SkipTiming(val rawValue: String) {
    /** Next beat ("Right now"). */
    @SerialName("next_beat") NEXT_BEAT("next_beat"),
    /** Next downbeat (default). */
    @SerialName("next_bar") NEXT_BAR("next_bar"),
    /** Next phrase start (smoothest). */
    @SerialName("phrase_end") PHRASE_END("phrase_end");

    val displayName: String
        get() = when (this) {
            NEXT_BEAT -> "Right Now"
            NEXT_BAR -> "On the Next Bar"
            PHRASE_END -> "At the End of This Phrase"
        }
}

/** The plan for one live Emergency Skip, built from the manifest's skip data. */
@Serializable
data class SkipPlan(
    @SerialName("from_track_id") var fromTrackID: String,
    @SerialName("to_track_id") var toTrackID: String,
    var timing: SkipTiming,
    var technique: Technique,
    /** Seconds into the outgoing track where the transition starts (on the grid). */
    @SerialName("start_time") var startTime: Double,
    /** Length of the overlap / effect, in outgoing bars. */
    @SerialName("length_bars") var lengthBars: Double,
    /** Where the incoming track lands. */
    var landing: EntryCue,
    /** Playback rate applied to the incoming track during the transition (1 = natural tempo). */
    @SerialName("incoming_rate") var incomingRate: Double,
    /** Bars after the outgoing is gone over which the incoming ramps back to its natural tempo. */
    @SerialName("ramp_back_bars") var rampBackBars: Int,
    /** Switch the outgoing track to its instrumental stem before the overlap. */
    @SerialName("outgoing_to_instrumental") var outgoingToInstrumental: Boolean,
    /** Echo delay, in beats, for echo outs. */
    @SerialName("echo_beats") var echoBeats: Double? = null,
    @SerialName("echo_feedback") var echoFeedback: Double? = null,
    /** Human-readable reason, shown in the skip sheet. */
    var reason: String,
)

sealed class SkipPlannerError(message: String) : Exception(message) {
    data class UnknownTrack(val id: String) : SkipPlannerError("Unknown track $id.")
    data class NoBeatgrid(val id: String) : SkipPlannerError("Track $id has no beat grid.")
    data class NoEntryCue(val id: String) : SkipPlannerError("Track $id has no entry cues.")
    object PastEnd : SkipPlannerError("The current song is ending; the planned transition will play.")
}

/** The one rule table that chooses how an Emergency Skip sounds. */
data class SkipPlanner(var style: Style = Style.STANDARD) {
    @Serializable
    enum class Style(val rawValue: String) {
        @SerialName("standard") STANDARD("standard"),
        @SerialName("backspin") BACKSPIN("backspin"),
        @SerialName("brake") BRAKE("brake"),
    }

    /** Plans a skip between two tracks of a manifest (performance moments are detected from the manifest). */
    @Throws(SkipPlannerError::class)
    fun plan(
        manifest: Manifest, from: String, position: Double, to: String,
        timing: SkipTiming, landing: EntryCue? = null,
    ): SkipPlan {
        val fromTrack = manifest.tracks[from] ?: throw SkipPlannerError.UnknownTrack(from)
        val toTrack = manifest.tracks[to] ?: throw SkipPlannerError.UnknownTrack(to)
        val targetMoment = manifest.moments.firstOrNull { m -> m.audio.any { it.trackID == to } && m.kind == Moment.Kind.PERFORMANCE }
        val sourceMoment = manifest.moments.firstOrNull { m -> m.audio.any { it.trackID == from } && m.kind == Moment.Kind.PERFORMANCE }
        return plan(
            from = fromTrack, position = position, to = toTrack, timing = timing,
            intoPerformance = targetMoment != null, outOfPerformance = sourceMoment != null, planned = landing,
        )
    }

    @Throws(SkipPlannerError::class)
    fun plan(
        from: Track, position: Double, to: Track, timing: SkipTiming,
        intoPerformance: Boolean = false, outOfPerformance: Boolean = false,
        planned: EntryCue? = null,
    ): SkipPlan {
        /** Where the song comes in: its planned start in the set when there is one, else its best entry cue. */
        fun cue(preferVocalFree: Boolean): EntryCue? = planned ?: bestCue(to, preferVocalFree)
        if (from.beatgrid.beats.isEmpty()) throw SkipPlannerError.NoBeatgrid(from.id)
        if (to.beatgrid.downbeats.isEmpty()) throw SkipPlannerError.NoBeatgrid(to.id)

        val start = startTime(from, position, timing)
        val tempoGap = abs(to.bpm - from.bpm) / from.bpm * 100
        val halfDoubleGap = min(abs(to.bpm * 2 - from.bpm), abs(to.bpm / 2 - from.bpm)) / from.bpm * 100
        val tempoClose = tempoGap <= maxTempoMatchPercent
        val fromKey = Camelot.parse(from.camelot)
        val toKey = Camelot.parse(to.camelot)
        val keysCompatible = if (fromKey != null && toKey != null) fromKey.isCompatible(toKey) else false
        val startBar = from.beatgrid.bar(start + 0.001)
        val outgoingVocals = vocals(from, startBar until (startBar + 4))

        // Performances: clean fade out, then the performance plays from its start exactly as cut.
        if (intoPerformance || outOfPerformance) {
            val landing = (if (intoPerformance) performanceStart(to) else cue(true)) ?: throw SkipPlannerError.NoEntryCue(to.id)
            val bars = 2 / barDuration(from)
            return SkipPlan(
                fromTrackID = from.id, toTrackID = to.id, timing = timing, technique = Technique.FADE,
                startTime = start, lengthBars = bars, landing = landing, incomingRate = 1.0, rampBackBars = 0,
                outgoingToInstrumental = false, echoBeats = null, echoFeedback = null,
                reason = if (intoPerformance) "Fades out, then the performance plays exactly as cut."
                else "Fades the performance out over 2 s, then starts the song.",
            )
        }

        // "Right now": a 1-beat fade/cut on the beat, unless the tracks are close enough to blend fast.
        if (timing == SkipTiming.NEXT_BEAT && !(tempoClose && keysCompatible)) {
            val landing = cue(false) ?: throw SkipPlannerError.NoEntryCue(to.id)
            // Never a hard cut: a quick one-bar fade, then the new song comes in on its downbeat.
            val technique = when (style) {
                Style.BACKSPIN -> Technique.BACKSPIN
                Style.BRAKE -> Technique.BRAKE
                Style.STANDARD -> Technique.FADE
            }
            return SkipPlan(
                fromTrackID = from.id, toTrackID = to.id, timing = timing, technique = technique,
                startTime = start, lengthBars = 1.0, landing = landing,
                incomingRate = 1.0, rampBackBars = 0, outgoingToInstrumental = false, echoBeats = null,
                echoFeedback = null, reason = "A quick one-bar fade on the next beat, then the new song on its downbeat.",
            )
        }

        if (tempoClose && keysCompatible) {
            val landing = cue(outgoingVocals) ?: throw SkipPlannerError.NoEntryCue(to.id)
            val bars = if (timing == SkipTiming.PHRASE_END) 4.0 else 2.0
            return SkipPlan(
                fromTrackID = from.id, toTrackID = to.id, timing = timing, technique = Technique.QUICK_BLEND,
                startTime = start, lengthBars = bars, landing = landing, incomingRate = from.bpm / to.bpm,
                rampBackBars = if (tempoGap < 0.5) 0 else if (tempoGap > 3) 16 else 8,
                outgoingToInstrumental = outgoingVocals && from.stems?.instrumental != null,
                echoBeats = null, echoFeedback = null,
                reason = "Tempos and keys match: a ${bars.toInt()}-bar quick blend with a bass swap on the downbeat.",
            )
        }

        if (tempoClose) {
            val landing = cue(true) ?: throw SkipPlannerError.NoEntryCue(to.id)
            val bars = if (timing == SkipTiming.PHRASE_END) 2.0 else 1.0
            return SkipPlan(
                fromTrackID = from.id, toTrackID = to.id, timing = timing, technique = Technique.FILTER_SWEEP,
                startTime = start, lengthBars = bars, landing = landing, incomingRate = 1.0, rampBackBars = 0,
                outgoingToInstrumental = false, echoBeats = null, echoFeedback = null,
                reason = "Keys clash: a short filter sweep, then the new song drops in on the downbeat.",
            )
        }

        // Big tempo gap or genre jump: BPM-synced echo out, incoming enters cleanly after the tail.
        val landing = cue(true) ?: throw SkipPlannerError.NoEntryCue(to.id)
        val technique = when (style) {
            Style.BACKSPIN -> Technique.BACKSPIN
            Style.BRAKE -> Technique.BRAKE
            Style.STANDARD -> Technique.ECHO_OUT
        }
        val halfDouble = halfDoubleGap <= maxTempoMatchPercent
        return SkipPlan(
            fromTrackID = from.id, toTrackID = to.id, timing = timing, technique = technique,
            startTime = start, lengthBars = if (timing == SkipTiming.PHRASE_END) 2.0 else 1.0, landing = landing,
            incomingRate = 1.0, rampBackBars = 0, outgoingToInstrumental = false,
            echoBeats = if (from.bpm >= 115) 0.5 else 1.0, echoFeedback = 0.45,
            reason = if (halfDouble) "Half/double-time jump: a synced echo out, then a clean entry on the downbeat."
            else "Big tempo gap: a synced echo out, then a clean entry on the downbeat.",
        )
    }

    // region Rules

    /** Quantised start in the outgoing track. Never mid-beat. */
    @Throws(SkipPlannerError::class)
    fun startTime(track: Track, after: Double, timing: SkipTiming): Double {
        val grid = track.beatgrid
        val candidate: Double? = when (timing) {
            SkipTiming.NEXT_BEAT -> grid.nextBeat(after + 0.05)
            SkipTiming.NEXT_BAR -> grid.nextDownbeat(after + 0.05)
            SkipTiming.PHRASE_END -> {
                val starts = track.phrases.map { it.startBar }.sorted()
                starts.mapNotNull { track.time(it) }.firstOrNull { it >= after + 0.05 } ?: grid.nextDownbeat(after + 0.05)
            }
        }
        return candidate ?: throw SkipPlannerError.PastEnd
    }

    /** Best entry cue: rank order, optionally preferring vocal-free cues. */
    fun bestCue(track: Track, preferVocalFree: Boolean): EntryCue? {
        val ranked = track.entryCues.sortedBy { it.rank }
        if (preferVocalFree) ranked.firstOrNull { it.vocalFree }?.let { return it }
        return ranked.firstOrNull()
    }

    private fun performanceStart(track: Track): EntryCue? {
        val first = track.beatgrid.downbeats.firstOrNull() ?: return null
        return EntryCue(rank = 0, bar = 1, time = first, label = "Performance start", vocalFree = true)
    }

    private fun vocals(track: Track, bars: IntRange): Boolean =
        bars.any { bar -> track.vocalActivity.getOrNull(bar - 1)?.let { it > 0.3 } ?: false }

    private fun barDuration(track: Track): Double = 60 / track.bpm * track.beatgrid.beatsPerBar.toDouble()

    // endregion

    companion object {
        const val maxTempoMatchPercent: Double = 6.0
    }
}
