package app.encore.android.kit

import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/** The whole-set gain (`level_db`), derived from the timeline so set changes ramp instead of jumping. */
object SetGain {
    /** Fastest allowed level change. */
    const val maxDBPerSecond: Double = 12.0

    /**
     * The level the mix should be at `time`: inside an overlap between two sets' items it moves across the
     * overlap from the outgoing set's level to the incoming one; otherwise it is the sounding set's level.
     */
    fun targetDB(time: Double, items: List<MixSchedule.Item>, levels: Map<String, Double>): Double {
        fun level(item: MixSchedule.Item): Double = levels[item.setID] ?: 0.0
        val sounding = items.filter { it.start <= time && it.end > time }.sortedBy { it.start }
        val newest = sounding.lastOrNull()
            ?: return items.lastOrNull { it.start <= time }?.let(::level) ?: items.firstOrNull()?.let(::level) ?: 0.0
        val oldest = sounding.first()
        if (oldest.setID == newest.setID) return level(newest)
        val span = max(oldest.end - newest.start, 0.001)
        val progress = min(max((time - newest.start) / span, 0.0), 1.0)
        return level(oldest) + (level(newest) - level(oldest)) * progress
    }

    /** One slew-limited step from `current` towards `target` over `dt` seconds. */
    fun step(current: Double, target: Double, dt: Double): Double {
        val maxStep = maxDBPerSecond * max(dt, 0.0)
        return current + min(max(target - current, -maxStep), maxStep)
    }

    fun linear(db: Double): Float = 10.0.pow(db / 20).toFloat()
}
