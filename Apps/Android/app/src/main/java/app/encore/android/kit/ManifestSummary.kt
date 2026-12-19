package app.encore.android.kit

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Planned timing of the mix, derived from blocks and transitions.
 * Build one with `MixSchedule(manifest)` or `MixSchedule(manifest, setID, startAt, chain)`.
 */
class MixSchedule(val items: List<Item>, val totalDuration: Double) {

    data class Item(
        /** Track id, or the moment's first track id (else the moment id) for a moment. */
        var trackID: String,
        var blockID: String,
        /** Set when this item is a moment (played exactly as cut). */
        var momentID: String? = null,
        /** Seconds from mix start when this item starts sounding. */
        var start: Double,
        var end: Double,
        /** Position in the track (seconds) at `start`. */
        var trackFrom: Double,
        /** Mix time where a hold point's fade ends and playback waits (if any). */
        var holdAt: Double? = null,
        var holdPointID: String? = null,
        /** Set when a tempo plan time-stretches the start of this item (the transition overlap). */
        var stretch: Stretch? = null,
        /** The set this item belongs to. */
        var setID: String = MixSet.legacyID,
        /** Baked fade at the end of the item (a set that ends with `hold` or `stop`). */
        var endFadeSeconds: Double? = null,
        /** A set-end hold: the set the host starts next ("Start <set>"). */
        var holdNextSetID: String? = null,
        /** The last item of a looping set's pass: the engine appends another pass. */
        var loopSetID: String? = null,
        /** The set ends with `stop` here: playback stops at `end`. */
        var stopsAfter: Boolean = false,
        /** A playlist-set song: no planned transitions in or out. */
        var standalone: Boolean = false,
        /** Sections of the track skipped over (track seconds, sorted, inside the played range). */
        var cuts: List<BlockEntry.Cut> = emptyList(),
        /** Moments silenced in place (track seconds). */
        var mutes: List<BlockEntry.Cut> = emptyList(),
    ) {
        /**
         * The incoming track's tempo-matched overlap: `sourceLength` seconds of the track starting at `sourceFrom`
         * play over `outputLength` mix seconds (rate = sourceLength / outputLength). After it the track plays at
         * natural tempo.
         */
        data class Stretch(var sourceFrom: Double, var sourceLength: Double, var outputLength: Double) {
            val rate: Double get() = sourceLength / max(outputLength, Double.MIN_VALUE)
        }

        val id: String get() = "$blockID/$trackID/${(start * 1000).toLong()}"
        val duration: Double get() = end - start

        /** Seconds of playing between two spots in the song: sections cut out of it don't count. */
        fun playedSeconds(from: Double, to: Double): Double {
            if (to <= from) return 0.0
            return max(0.0, (to - from) - cuts.fold(0.0) { acc, c -> acc + max(0.0, min(to, c.to) - max(from, c.from)) })
        }

        /** Which entry of the night this is, whatever its time: the set and the song or moment. */
        val queueID: String get() = "$setID/${momentID ?: trackID}"

        /**
         * Track position at a mix time inside this item.
         * Exact after a stretched overlap (`start + stretch.outputLength`); inside it the track plays at the stretch rate.
         * With cuts, the position jumps over each removed section.
         */
        fun trackPosition(atMixTime: Double): Double {
            var position = trackFrom + (atMixTime - start)
            for (cut in cuts) if (position >= cut.from) position += cut.length
            return position
        }

        /** Mix time of a track position inside this item (null if it falls in a cut). */
        fun mixTime(ofTrackPosition: Double): Double? {
            var removed = 0.0
            for (cut in cuts) {
                if (ofTrackPosition >= cut.to) removed += cut.length
                else if (ofTrackPosition > cut.from) return null
            }
            return start + (ofTrackPosition - trackFrom - removed)
        }

        /** Track seconds this item covers (its played length plus the sections cut out). */
        val trackSpan: Double get() = duration + cuts.fold(0.0) { acc, c -> acc + c.length }

        /** Shifted by `delta` seconds on the mix clock. */
        fun shifted(by: Double): Item = copy(start = start + by, end = end + by, holdAt = holdAt?.let { it + by })
    }

    /** Result of [loopPass]: the last item (its end moved to the overlap) and the new pass. */
    data class LoopPass(val last: Item, val pass: List<Item>)

    internal data class PreviousTrack(val id: String, val mixStart: Double, val trackFrom: Double)

    internal data class EntryResult(val start: Double, val trackFrom: Double, val stretch: Item.Stretch?, val overlap: Double)

    companion object {
        /**
         * Lays a set out from mix time `startAt` (null `setID` = the start set), then follows its end mode:
         * `next_set` appends the next set (the exit transition overlaps them), `hold` fades and waits before it,
         * `stop` fades and ends (unless the next set starts `after_previous`), and `loop` ends after one pass
         * (the engine extends loops live). `chain = false` lays out just this one set.
         */
        operator fun invoke(manifest: Manifest, setID: String? = null, startAt: Double = 0.0, chain: Boolean = true): MixSchedule {
            val builder = Builder(manifest, startAt)
            val visited = mutableSetOf<String>()
            var current: MixSet? = setID?.let { manifest.set(it) } ?: manifest.startSet
            while (current != null && current.id !in visited) {
                val set: MixSet = current
                visited.add(set.id)
                val next = manifest.nextSet(set.id)
                builder.layout(set)
                val last = builder.items.lastIndex
                if (last < 0 || builder.items[last].setID != set.id) {
                    current = if (chain) next else null
                    continue
                }
                when (set.end.mode) {
                    MixSet.End.Mode.LOOP -> {
                        builder.items[last] = builder.items[last].copy(loopSetID = set.id)
                        current = null
                    }
                    MixSet.End.Mode.NEXT_SET -> {
                        current = if (chain) next else null
                        if (current == null) builder.endWithFade(set, stop = true)
                    }
                    MixSet.End.Mode.HOLD -> {
                        builder.endWithFade(set, stop = next == null)
                        if (next != null) {
                            val i = builder.items.lastIndex
                            builder.items[i] = builder.items[i].copy(holdNextSetID = next.id)
                        }
                        current = if (chain) next else null
                    }
                    MixSet.End.Mode.STOP -> {
                        if (!manifest.hasSets) {
                            // One set (every v1 file): the night simply ends with its last song, exactly as before.
                            current = null
                        } else {
                            val continues = chain && next?.start?.mode == MixSet.Start.Mode.AFTER_PREVIOUS
                            builder.endWithFade(set, stop = !continues)
                            current = if (continues) next else null
                        }
                    }
                }
            }
            val items = builder.items.toList()
            return MixSchedule(items, items.maxOfOrNull { it.end } ?: 0.0)
        }

        /**
         * Where `trackID` is planned to come in, in its set (the transition's in_bar, or play_from for a set's first
         * song), as an entry cue. Null if the song isn't in a set.
         */
        fun plannedEntry(manifest: Manifest, trackID: String, preferring: String?): EntryCue? {
            val track = manifest.tracks[trackID] ?: return null
            val set = manifest.setIDForTrack(trackID, preferring) ?: return null
            val base = MixSchedule(manifest, setID = set, chain = false).items
            val item = base.firstOrNull { it.trackID == trackID && it.momentID == null } ?: return null
            return EntryCue(rank = 0, bar = track.beatgrid.bar(item.trackFrom + 0.001), time = item.trackFrom, label = "Planned start", vocalFree = false)
        }

        /** Every song and moment of the night once, in planned order: each set in turn (its own layout, not its clock). */
        fun nightOrder(manifest: Manifest): List<Item> {
            val seen = mutableSetOf<String>()
            val sets = manifest.orderedSets
            val all = if (sets.isEmpty()) MixSchedule(manifest).items
            else sets.flatMap { MixSchedule(manifest, setID = it.id, chain = false).items }
            // A song planned in two sets is two entries, one in each.
            return all.filter { seen.add(it.queueID) }
        }

        /**
         * Another pass of a looping set after its current last item: the loop transition (from the last song back
         * to the set's first song) overlaps them. Returns the last item (its end moves to the overlap) and the pass,
         * whose own last item is flagged to loop again. Empty pass if the set has nothing to play.
         */
        fun loopPass(manifest: Manifest, setID: String, after: Item, overlap: Boolean = true): LoopPass {
            val set = manifest.set(setID) ?: return LoopPass(after, emptyList())
            val builder = Builder(manifest, after.end)
            val tail = after.copy(loopSetID = null)
            builder.previous = if (overlap && after.momentID == null) PreviousTrack(after.trackID, after.start, after.trackFrom) else null
            builder.items.add(tail)
            builder.layout(set)
            if (builder.items.size <= 1) return LoopPass(after, emptyList())
            val i = builder.items.lastIndex
            builder.items[i] = builder.items[i].copy(loopSetID = set.id)
            return LoopPass(builder.items[0], builder.items.drop(1))
        }

        /**
         * Where `trackID` enters after `previous` through their planned transition (null if there is none): its mix
         * start, the track position it plays from, the tempo-matched stretch, and the overlap (the previous item
         * ends `overlap` after `start`).
         */
        internal fun entry(
            manifest: Manifest, previous: PreviousTrack, trackID: String, trackTo: Double,
            previousCuts: List<BlockEntry.Cut> = emptyList(),
        ): EntryResult? {
            val track = manifest.tracks[trackID] ?: return null
            val transition = manifest.transitions.firstOrNull { it.from == previous.id && it.to == trackID } ?: return null
            val prevTrack = manifest.tracks[previous.id] ?: return null
            val outTime = prevTrack.time(transition.outBar) ?: return null
            val inTime = track.time(transition.inBar) ?: return null
            // The incoming track enters at the transition start, from its in_bar.
            // Sections cut out of the previous song before its mix-out point bring the mix in earlier.
            val removed = previousCuts.fold(0.0) { acc, c -> acc + max(0.0, min(outTime, c.to) - max(c.from, previous.trackFrom)) }
            val start = previous.mixStart + (outTime - previous.trackFrom) - removed
            var trackFrom = inTime
            var stretch: Item.Stretch? = null
            val overlap = transition.lengthBars.toDouble() * 60 / prevTrack.bpm * prevTrack.beatgrid.beatsPerBar.toDouble()
            // A tempo plan plays the incoming track at toBPM / its own BPM for the overlap, so it consumes
            // overlap * r seconds of source; after that it returns to natural tempo. Keep the linear mapping
            // trackPosition(t) = trackFrom + (t - start) right for t >= start + overlap.
            val plan = transition.tempoPlan
            if (plan != null && track.bpm > 0 && plan.toBPM > 0 && overlap > 0) {
                val rate = plan.toBPM / track.bpm
                val shifted = inTime + overlap * rate - overlap
                if (abs(rate - 1) >= 0.001 && shifted < trackTo) {
                    stretch = Item.Stretch(sourceFrom = inTime, sourceLength = overlap * rate, outputLength = overlap)
                    trackFrom = shifted
                }
            }
            return EntryResult(start, trackFrom, stretch, overlap)
        }
    }

    internal class Builder(val manifest: Manifest, var cursor: Double) {
        val items = mutableListOf<Item>()
        /** The previous track: its mix start and the track position it started from. */
        var previous: PreviousTrack? = null
        var previousCuts: List<BlockEntry.Cut> = emptyList()

        /** Ends the set's last track with a fade (a set-end `hold` or `stop`). */
        fun endWithFade(set: MixSet, stop: Boolean) {
            val last = items.lastIndex
            if (last < 0 || items[last].momentID != null || items[last].holdAt != null) {
                if (last >= 0) items[last] = items[last].copy(stopsAfter = stop)
                previous = null
                return
            }
            val fade = set.end.fadeSeconds
            var item = items[last]
            if (set.end.mode == MixSet.End.Mode.HOLD) item = item.copy(holdAt = item.end)
            item = item.copy(endFadeSeconds = min(max(fade, item.endFadeSeconds ?: 0.0), item.duration))
            item = item.copy(stopsAfter = stop && set.end.mode != MixSet.End.Mode.HOLD)
            items[last] = item
            cursor = item.end
            previous = null
        }

        fun layout(set: MixSet) {
            val allowedHolds: Set<String>? = set.holdPoints?.toSet()
            for (block in set.timeline) {
                val moment = if (block.kind == Block.Kind.MOMENT) block.momentID?.let { manifest.moment(it) } else null
                if (moment != null && block.entries.isEmpty()) {
                    val length = moment.duration + moment.rules.preRollSeconds
                    items.add(
                        Item(
                            trackID = moment.audio.firstOrNull()?.trackID ?: moment.id, blockID = block.id, momentID = moment.id,
                            start = cursor, end = cursor + length, trackFrom = moment.audio.firstOrNull()?.inTime ?: 0.0, setID = set.id,
                        ),
                    )
                    cursor += length
                    previous = null
                    continue
                }
                for (entry in block.entries) {
                    val track = manifest.tracks[entry.trackID] ?: continue
                    if (set.isPlaylist) {
                        layoutStandalone(entry, track, block, set, allowedHolds)
                        continue
                    }
                    var trackFrom = entry.playFrom ?: 0.0
                    var trackTo = entry.playTo ?: track.duration
                    var start = cursor
                    var stretch: Item.Stretch? = null
                    val prev = previous
                    val entered = if (prev != null) MixSchedule.entry(manifest, prev, entry.trackID, trackTo, previousCuts) else null
                    if (entered != null) {
                        start = entered.start
                        trackFrom = entered.trackFrom
                        stretch = entered.stretch
                        if (items.isNotEmpty()) items[items.lastIndex] = items.last().copy(end = start + entered.overlap)
                    }
                    var holdAt: Double? = null
                    var holdID: String? = null
                    val hold = manifest.holdPoints.firstOrNull { it.afterTrackID == entry.trackID && (allowedHolds?.contains(it.id) ?: true) }
                    if (hold != null) {
                        val holdStart = hold.atBar?.let { track.time(it) } ?: (trackTo - hold.fadeOutSeconds)
                        trackTo = min(trackTo, holdStart + hold.fadeOutSeconds)
                        holdAt = start + (trackTo - trackFrom)
                        holdID = hold.id
                    }
                    // Cuts after the tempo-matched entry (a cut inside the overlap would break the blend).
                    val cutFloor = stretch?.let { it.sourceFrom + it.sourceLength } ?: trackFrom
                    val cuts = entry.keptCuts(max(trackFrom, cutFloor), trackTo)
                    val cutTotal = cuts.fold(0.0) { acc, c -> acc + c.length }
                    if (holdAt != null) holdAt -= cutTotal
                    val end = start + (trackTo - trackFrom) - cutTotal
                    var item = Item(
                        trackID = entry.trackID, blockID = block.id, momentID = null, start = start, end = end,
                        trackFrom = trackFrom, holdAt = holdAt, holdPointID = holdID, stretch = stretch, setID = set.id,
                    )
                    item = item.copy(mutes = entry.mutes ?: emptyList(), cuts = cuts)
                    val fade = entry.fadeOutSeconds
                    if (fade != null && fade > 0 && holdAt == null) item = item.copy(endFadeSeconds = min(fade, end - start))
                    items.add(item)
                    previousCuts = cuts
                    cursor = end
                    val fades = (entry.fadeOutSeconds ?: 0.0) > 0
                    previous = if (holdAt == null && !fades) PreviousTrack(entry.trackID, start, trackFrom) else null
                }
            }
        }

        /** A playlist song: its own trims, cuts and fade, no transitions, then the set's gap. */
        fun layoutStandalone(entry: BlockEntry, track: Track, block: Block, set: MixSet, allowedHolds: Set<String>?) {
            val trackFrom = max(0.0, min(entry.playFrom ?: 0.0, track.duration))
            var trackTo = min(entry.playTo ?: track.duration, track.duration)
            if (trackTo <= trackFrom) return
            val lastItem = items.lastOrNull()
            if (lastItem != null && lastItem.setID == set.id && lastItem.momentID == null) {
                cursor = lastItem.end + max(0.0, set.gapSeconds ?: 0.0)
            }
            var holdID: String? = null
            val hold = manifest.holdPoints.firstOrNull { it.afterTrackID == entry.trackID && (allowedHolds?.contains(it.id) ?: true) }
            if (hold != null) {
                holdID = hold.id
                val at = hold.atBar?.let { track.time(it) }
                if (at != null) trackTo = min(trackTo, at + hold.fadeOutSeconds)
            }
            val cuts = entry.keptCuts(trackFrom, trackTo)
            val length = (trackTo - trackFrom) - cuts.fold(0.0) { acc, c -> acc + c.length }
            if (length <= 0.05) return
            var item = Item(
                trackID = entry.trackID, blockID = block.id, start = cursor, end = cursor + length, trackFrom = trackFrom,
                holdAt = if (holdID == null) null else cursor + length, holdPointID = holdID, setID = set.id,
            )
            item = item.copy(standalone = true, cuts = cuts, mutes = entry.mutes ?: emptyList())
            val fade = entry.fadeOutSeconds
            if (fade != null && fade > 0) item = item.copy(endFadeSeconds = min(fade, length))
            items.add(item)
            cursor = item.end
            previous = null
            previousCuts = emptyList()
        }
    }
}

class ManifestSummary(var manifest: Manifest) {
    val trackCount: Int get() = manifest.playOrder.toSet().size

    /** Run time: the whole night for one set; with sets, every set's one pass added up (loops count once). */
    val totalDuration: Double
        get() {
            if (!manifest.hasSets) return MixSchedule(manifest).totalDuration
            return manifest.sets.fold(0.0) { acc, s -> acc + MixSchedule(manifest, setID = s.id, chain = false).totalDuration }
        }

    /** Short line for the import toast, e.g. "Cousin's Party \u2014 186 songs, 4:02 \u2014 ready". */
    val toastLine: String
        get() = "${manifest.event.name} \u2014 $trackCount songs, ${hoursMinutes(totalDuration)} \u2014 ready"

    val text: String
        get() {
            val schedule = MixSchedule(manifest)
            val lines = mutableListOf<String>()
            lines.add("${manifest.event.name} \u00B7 ${manifest.event.date}${manifest.event.venue?.let { " \u00B7 $it" } ?: ""}")
            lines.add("Format encore v${manifest.version}, made by ${manifest.createdBy.tool}${manifest.createdBy.model?.let { " ($it)" } ?: ""}")
            lines.add("${manifest.tracks.size} tracks ($trackCount in the mix), ${manifest.transitions.size} transitions, ${manifest.moments.size} moments, ${manifest.holdPoints.size} hold points")
            lines.add("Run time ${clock(totalDuration)}")
            lines.add("")
            lines.add("The Night")
            for (block in manifest.timeline) {
                val start = schedule.items.firstOrNull { it.blockID == block.id }?.start ?: block.plannedStart
                val kind = if (block.kind == Block.Kind.MOMENT) " (moment)" else ""
                lines.add("  ${clock(start)}  ${block.name}$kind \u00B7 ${block.entries.size} tracks")
            }
            if (manifest.moments.isNotEmpty()) {
                lines.add("")
                lines.add("Moments")
                for (moment in manifest.moments) {
                    val hold = if (moment.holdBefore) " \u00B7 hold before" else ""
                    lines.add("  ${moment.name} \u00B7 ${moment.kind.rawValue} \u00B7 ${clock(moment.duration)}$hold")
                }
            }
            val missing = manifest.recommendations.count { it.status == Recommendation.Status.MISSING }
            if (manifest.recommendations.isNotEmpty()) {
                lines.add("")
                lines.add("Shopping list: ${manifest.recommendations.size} songs, $missing missing")
            }
            return lines.joinToString("\n")
        }

    companion object {
        /** "1:02:03" or "4:05". */
        fun clock(seconds: Double): String {
            val total = swiftRound(seconds).toInt()
            val hours = total / 3600
            val minutes = (total % 3600) / 60
            val secs = total % 60
            return if (hours > 0) fmt("%d:%02d:%02d", hours, minutes, secs) else fmt("%d:%02d", minutes, secs)
        }

        /** "4:02" (hours:minutes). */
        fun hoursMinutes(seconds: Double): String {
            val total = swiftRound(seconds).toInt() / 60
            return fmt("%d:%02d", total / 60, total % 60)
        }
    }
}

/** What changed between two manifests (for "what changed" and undo). Build with `ManifestDiff(old, new)`. */
data class ManifestDiff(
    var addedTracks: List<String> = emptyList(),
    var removedTracks: List<String> = emptyList(),
    var changedTracks: List<String> = emptyList(),
    var addedTransitions: List<String> = emptyList(),
    var removedTransitions: List<String> = emptyList(),
    var changedTransitions: List<String> = emptyList(),
    var orderChanged: Boolean = false,
    var changedMoments: List<String> = emptyList(),
) {
    val isEmpty: Boolean
        get() = addedTracks.isEmpty() && removedTracks.isEmpty() && changedTracks.isEmpty() && addedTransitions.isEmpty() &&
            removedTransitions.isEmpty() && changedTransitions.isEmpty() && !orderChanged && changedMoments.isEmpty()

    /** Transitions that must be re-rendered. */
    val dirtyTransitions: List<String> get() = (addedTransitions + changedTransitions).sorted()

    companion object {
        operator fun invoke(old: Manifest, new: Manifest): ManifestDiff {
            val oldTracks = old.tracks.keys
            val newTracks = new.tracks.keys
            val oldT = LinkedHashMap<String, Transition>().also { m -> old.transitions.forEach { m.putIfAbsent(it.id, it) } }
            val newT = LinkedHashMap<String, Transition>().also { m -> new.transitions.forEach { m.putIfAbsent(it.id, it) } }
            val oldM = LinkedHashMap<String, Moment>().also { m -> old.moments.forEach { m.putIfAbsent(it.id, it) } }
            return ManifestDiff(
                addedTracks = (newTracks - oldTracks).sorted(),
                removedTracks = (oldTracks - newTracks).sorted(),
                changedTracks = oldTracks.intersect(newTracks).filter { old.tracks[it] != new.tracks[it] }.sorted(),
                addedTransitions = (newT.keys - oldT.keys).sorted(),
                removedTransitions = (oldT.keys - newT.keys).sorted(),
                changedTransitions = oldT.keys.intersect(newT.keys).filter { oldT[it] != newT[it] }.sorted(),
                orderChanged = old.playOrder != new.playOrder,
                changedMoments = new.moments.filter { oldM[it.id] != it }.map { it.id },
            )
        }
    }
}
