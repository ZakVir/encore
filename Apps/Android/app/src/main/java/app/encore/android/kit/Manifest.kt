package app.encore.android.kit

import kotlin.math.floor
import kotlin.math.max
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

/**
 * The single source of truth inside a `.encore` package (`manifest.json`).
 * Field names on disk are snake_case. v1 files (a top-level `timeline`, no `sets`) decode into one set, "Main",
 * and a v1 file that still has just that set is written back as v1 (see [ManifestSerializer]).
 */
@Serializable(with = ManifestSerializer::class)
data class Manifest(
    var format: String = formatName,
    var version: Int = currentVersion,
    var createdBy: CreatedBy,
    /** Epoch seconds (ISO 8601 on the wire). Whole seconds only. */
    var createdAt: Double = floor(System.currentTimeMillis() / 1000.0),
    var event: Event,
    var tracks: Map<String, Track> = emptyMap(),
    /** The event's mixes, in run-of-show order. A v1 file has one, `main`. */
    var sets: List<MixSet>,
    /** Set ids in the order the night moves through them (null = `sets` order). */
    var defaultSetOrder: List<String>? = null,
    /** The set the night starts with (null = the first in order). */
    var startSetID: String? = null,
    var transitions: List<Transition> = emptyList(),
    var moments: List<Moment> = emptyList(),
    var holdPoints: List<HoldPoint> = emptyList(),
    var rules: Rules = Rules(),
    var recommendations: List<Recommendation> = emptyList(),
    var render: RenderInfo = RenderInfo(),
) {
    init {
        // Whole seconds, so a manifest equals itself after an ISO 8601 round trip.
        createdAt = floor(createdAt)
    }

    /** A v1 file that still has just its one `main` set is written back exactly as v1. */
    val isLegacyShape: Boolean
        get() = version < 2 && sets.size == 1 && sets[0] == MixSet.legacy(sets[0].timeline)

    // region Sets

    /** Every set's blocks in run-of-show order (read-only views use this; set-aware code uses `sets`). */
    val timeline: List<Block> get() = orderedSets.flatMap { it.timeline }

    /**
     * Swift's `timeline` setter: writes blocks back to their sets by id; new blocks join the last set.
     * Returns the updated manifest (this one is unchanged).
     */
    fun withTimeline(newValue: List<Block>): Manifest {
        var remaining = newValue
        val updated = sets.map { set ->
            val ids = set.timeline.map { it.id }.toSet()
            val kept = remaining.filter { it.id in ids }
            remaining = remaining.filter { it.id !in ids }
            set.copy(timeline = kept)
        }.toMutableList()
        if (remaining.isNotEmpty() && updated.isNotEmpty()) {
            val last = updated.last()
            updated[updated.size - 1] = last.copy(timeline = last.timeline + remaining)
        }
        return copy(sets = updated)
    }

    /** Sets in the order the night moves through them. */
    val orderedSets: List<MixSet>
        get() {
            val order = defaultSetOrder
            if (order.isNullOrEmpty()) return sets
            val byID = LinkedHashMap<String, MixSet>()
            for (set in sets) byID.putIfAbsent(set.id, set)
            val listed = order.mapNotNull { byID[it] }
            return listed + sets.filter { it.id !in order }
        }

    fun set(id: String): MixSet? = sets.firstOrNull { it.id == id }

    val startSet: MixSet? get() = startSetID?.let { set(it) } ?: orderedSets.firstOrNull()

    /** The set after `id`: its `end.nextSetID`, else the next one in order. */
    fun nextSet(after: String): MixSet? {
        set(after)?.end?.nextSetID?.let { return set(it) }
        val order = orderedSets
        val index = order.indexOfFirst { it.id == after }
        if (index < 0 || index + 1 >= order.size) return null
        return order[index + 1]
    }

    fun previousSet(before: String): MixSet? {
        val order = orderedSets
        val index = order.indexOfFirst { it.id == before }
        if (index <= 0) return null
        return order[index - 1]
    }

    /** The set a block belongs to (Swift `setID(forBlock:)`). */
    fun setIDForBlock(blockID: String): String? =
        sets.firstOrNull { set -> set.timeline.any { it.id == blockID } }?.id

    /** The set that plays a track; `preferring` wins if it plays it too (Swift `setID(forTrack:preferring:)`). */
    fun setIDForTrack(trackID: String, preferring: String? = null): String? {
        if (preferring != null && set(preferring)?.playOrder?.contains(trackID) == true) return preferring
        return orderedSets.firstOrNull { set ->
            set.playOrder.contains(trackID) || set.timeline.any { it.momentID == trackID }
        }?.id
    }

    /** True when the event has more than one set (UI shows set controls). */
    val hasSets: Boolean get() = sets.size > 1

    // endregion

    fun transition(id: String): Transition? = transitions.firstOrNull { it.id == id }
    fun moment(id: String): Moment? = moments.firstOrNull { it.id == id }

    /**
     * A track to show for a schedule id: the track itself, or, for a moment (e.g. a performance edit waiting
     * at a hold point), a stand-in with the moment's name, length and the first piece's cover art.
     */
    fun displayTrack(forID: String): Track? {
        tracks[forID]?.let { return it }
        val moment = moment(forID) ?: moments.firstOrNull { it.audio.firstOrNull()?.trackID == forID } ?: return null
        val source = moment.audio.firstNotNullOfOrNull { it.trackID }?.let { tracks[it] }
        val subtitle = if (moment.kind == Moment.Kind.PERFORMANCE) "Performance \u00B7 plays exactly as cut"
        else moment.kind.rawValue.replace("_", " ").capitalizedWords()
        return Track(
            id = moment.id, title = moment.name, artist = subtitle,
            duration = moment.duration + moment.rules.preRollSeconds,
            bpm = source?.bpm ?: 120.0, key = source?.key ?: "", camelot = source?.camelot ?: "8A",
            energy = source?.energy ?: 5, genre = source?.genre ?: "Moment",
            file = moment.audio.firstOrNull()?.file ?: source?.file ?: "",
            art = source?.art ?: tracks[playOrder.firstOrNull() ?: ""]?.art,
            beatgrid = source?.beatgrid ?: Beatgrid(beats = emptyList(), downbeats = emptyList()),
        )
    }

    /** Every track id in planned play order (all sets, in run-of-show order). */
    val playOrder: List<String> get() = timeline.flatMap { block -> block.entries.map { it.trackID } }

    companion object {
        const val formatName: String = "encore"

        /** v2 adds song sets. v1 files still load (their timeline becomes one set, "Main"). */
        const val currentVersion: Int = 2
        val supportedVersions: IntRange = 1..2
    }
}

/** The on-disk shape of a manifest: both the v1 `timeline` and the v2 `sets` keys. */
@Serializable
private class ManifestWire(
    val format: String = Manifest.formatName,
    val version: Int,
    @SerialName("created_by") val createdBy: CreatedBy,
    @SerialName("created_at") @Serializable(with = IsoDateSerializer::class) val createdAt: Double,
    val event: Event,
    val tracks: Map<String, Track> = emptyMap(),
    val timeline: List<Block>? = null,
    val sets: List<MixSet>? = null,
    @SerialName("default_set_order") val defaultSetOrder: List<String>? = null,
    @SerialName("start_set_id") val startSetID: String? = null,
    val transitions: List<Transition> = emptyList(),
    val moments: List<Moment> = emptyList(),
    @SerialName("hold_points") val holdPoints: List<HoldPoint> = emptyList(),
    val rules: Rules = Rules(),
    val recommendations: List<Recommendation> = emptyList(),
    val render: RenderInfo = RenderInfo(),
)

/** Mirrors Swift's custom `init(from:)` / `encode(to:)`: v1 `timeline` <-> one legacy set. */
object ManifestSerializer : KSerializer<Manifest> {
    private val wire = ManifestWire.serializer()

    override val descriptor: SerialDescriptor get() = wire.descriptor

    override fun deserialize(decoder: Decoder): Manifest {
        val w = decoder.decodeSerializableValue(wire)
        // v1: the top-level timeline is the night's only set.
        val sets = w.sets ?: listOf(MixSet.legacy(w.timeline ?: emptyList()))
        return Manifest(
            format = w.format, version = w.version, createdBy = w.createdBy, createdAt = w.createdAt,
            event = w.event, tracks = w.tracks, sets = sets, defaultSetOrder = w.defaultSetOrder,
            startSetID = w.startSetID, transitions = w.transitions, moments = w.moments,
            holdPoints = w.holdPoints, rules = w.rules, recommendations = w.recommendations, render = w.render,
        )
    }

    override fun serialize(encoder: Encoder, value: Manifest) {
        val legacy = value.isLegacyShape
        encoder.encodeSerializableValue(
            wire,
            ManifestWire(
                format = value.format,
                // A v1 file that gained sets is saved as v2 (sets need it).
                version = if (legacy) value.version else max(value.version, 2),
                createdBy = value.createdBy, createdAt = value.createdAt, event = value.event, tracks = value.tracks,
                timeline = if (legacy) value.sets[0].timeline else null,
                sets = if (legacy) null else value.sets,
                defaultSetOrder = if (legacy) null else value.defaultSetOrder,
                startSetID = if (legacy) null else value.startSetID,
                transitions = value.transitions, moments = value.moments, holdPoints = value.holdPoints,
                rules = value.rules, recommendations = value.recommendations, render = value.render,
            ),
        )
    }
}

@Serializable
data class CreatedBy(
    var tool: String,
    var model: String? = null,
    @SerialName("tool_version") var toolVersion: String? = null,
)

@Serializable
data class Event(
    var name: String,
    /** ISO date, `yyyy-MM-dd`. */
    var date: String,
    /** IANA identifier, e.g. `America/Chicago`. */
    var timezone: String,
    var venue: String? = null,
    /** Local start time of the mix, `HH:mm`. */
    @SerialName("start_time") var startTime: String? = null,
    @SerialName("run_of_show") var runOfShow: List<RunOfShowItem> = emptyList(),
)

@Serializable
data class RunOfShowItem(
    /** Local time, `HH:mm`. */
    var time: String,
    var label: String,
)

@Serializable
data class Rules(
    /** Songs the user picked are always kept, even if explicit. */
    @SerialName("user_picks_always_allowed") var userPicksAlwaysAllowed: Boolean = true,
    /** Anything the AI DJ adds must be CLEAN. */
    @SerialName("additions_must_be_clean") var additionsMustBeClean: Boolean = true,
    @SerialName("lyric_blur") var lyricBlur: Boolean = true,
    @SerialName("no_same_artist_back_to_back") var noSameArtistBackToBack: Boolean = true,
    @SerialName("max_stretch_percent") var maxStretchPercent: Double = 6.0,
)

@Serializable
data class Recommendation(
    var id: String,
    var title: String,
    var artist: String,
    /** The exact version to get, e.g. "Clean / Radio Edit". */
    var version: String,
    @SerialName("bpm_low") var bpmLow: Double? = null,
    @SerialName("bpm_high") var bpmHigh: Double? = null,
    var why: String,
    var star: Boolean = false,
    var status: Status = Status.MISSING,
    @SerialName("block_id") var blockID: String? = null,
) {
    @Serializable
    enum class Status(val rawValue: String) {
        @SerialName("in_folder") IN_FOLDER("in_folder"),
        @SerialName("missing") MISSING("missing"),
    }
}

@Serializable
data class RenderInfo(
    @SerialName("loudness_target_lufs") var loudnessTargetLUFS: Double = -9.0,
    @SerialName("true_peak_ceiling_dbtp") var truePeakCeilingDBTP: Double = -1.0,
    @SerialName("sample_rate") var sampleRate: Int = 44_100,
    /** Segment ids under `segments/` that match the current manifest. Anything else is dirty. */
    @SerialName("valid_segments") var validSegments: List<String> = emptyList(),
    /** Ordered segment chain for gapless playback of the main path. */
    @SerialName("segment_chain") var segmentChain: List<Segment> = emptyList(),
)

/** A pre-rendered audio piece (`segments/<id>.flac`). A cache: rebuildable from the manifest. */
@Serializable
data class Segment(
    var id: String,
    var kind: Kind,
    var file: String,
    /** Start of this segment on the mix timeline, in seconds. */
    @SerialName("mix_start") var mixStart: Double,
    var duration: Double,
    /** Track or transition or moment id this segment renders. */
    var source: String,
) {
    @Serializable
    enum class Kind(val rawValue: String) {
        @SerialName("body") BODY("body"),
        @SerialName("transition") TRANSITION("transition"),
        @SerialName("moment") MOMENT("moment"),
    }
}
