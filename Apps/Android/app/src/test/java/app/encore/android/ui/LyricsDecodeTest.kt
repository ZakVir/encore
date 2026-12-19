package app.encore.android.ui

import app.encore.android.kit.EncoreJson
import app.encore.android.ui.player.LyricsFile
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class LyricsDecodeTest {
    @Test fun decodesEveryLyricsFile() {
        val dir = File(System.getenv("HOME"), "Music/Encore/Mixes/Atiya's 16th.encore/lyrics")
        val files = dir.listFiles()?.filter { it.name.endsWith(".json") } ?: return
        var bad = 0
        for (f in files) runCatching { EncoreJson.decodeFromString(LyricsFile.serializer(), f.readText()) }
            .onFailure { bad++; if (bad < 3) println("LYR ${f.name}: $it") }
        println("LYR ${files.size} files, $bad failed")
        assertTrue(bad == 0)
    }
}
