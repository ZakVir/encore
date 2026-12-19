package app.encore.android.kit

import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** Decodes real party files the Mac sends, and checks the night order and skip plans work on them. */
class RealPartyTest {
    private fun parties(): List<File> = listOfNotNull(
        System.getenv("HOME")?.let { File(it, "Music/Encore/Mixes") }
    ).flatMap { it.listFiles()?.toList() ?: emptyList() }.map { File(it, "manifest.json") }.filter { it.exists() }

    @Test fun decodesEveryPartyAndPlansTheNight() {
        val files = parties()
        assertTrue("no parties found", files.isNotEmpty())
        for (f in files) {
            val m = EncoreJson.decodeFromString(Manifest.serializer(), f.readText())
            val order = MixSchedule.nightOrder(m)
            println("PARTY ${f.parentFile.name}: ${m.tracks.size} tracks, ${m.sets.size} sets, ${order.size} items in night order, " +
                "${ManifestSummary(m).totalDuration.toInt()} s")
            assertTrue(m.tracks.isNotEmpty())
            assertTrue(order.isNotEmpty())
            // Every queue item resolves to something showable.
            assertTrue(order.all { m.displayTrack(it.momentID ?: it.trackID) != null })
            // Skip plans from the first song to a few others.
            val first = order.first()
            val planner = SkipPlanner()
            var planned = 0
            for (target in order.drop(1).take(5)) {
                for (timing in SkipTiming.entries) {
                    runCatching { planner.plan(m, first.trackID, 10.0, target.trackID, timing, MixSchedule.plannedEntry(m, target.trackID, first.setID)) }
                        .onSuccess { planned++ }
                }
            }
            println("  skip plans made: $planned")
            assertTrue(planned > 0)
        }
    }
}
