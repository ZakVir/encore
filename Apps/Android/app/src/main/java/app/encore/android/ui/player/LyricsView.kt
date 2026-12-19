package app.encore.android.ui.player

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.EncoreJson
import app.encore.android.kit.Track
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.ArtMeshBackground
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.common.glass
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class LyricsFile(@SerialName("track_id") val trackID: String = "", val language: String = "en", val lines: List<Line> = emptyList()) {
    @Serializable data class Line(val start: Double, val end: Double = 0.0, val text: String, val profanity: List<Span> = emptyList())
    @Serializable data class Span(val location: Int, val length: Int)
}

fun loadLyrics(store: EncoreStore, track: Track): LyricsFile {
    val path = track.lyrics ?: "lyrics/${track.id}.json"
    val file = store.partyFile(path)
    val result = file?.let { f -> runCatching { EncoreJson.decodeFromString(LyricsFile.serializer(), f.readText()) }
        .onFailure { android.util.Log.w("EncoreLyrics", "can't read $path", it) }.getOrNull() } ?: LyricsFile(track.id)
    return result
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LyricsView(store: EncoreStore, now: Track, onCloseLyrics: () -> Unit, onAirPlay: () -> Unit, onQueue: () -> Unit, onMore: () -> Unit) {
    val lyrics = remember(now.id, store.artRevision) { loadLyrics(store, now) }
    val time = store.position
    val active = lyrics.lines.indexOfLast { time >= it.start }.takeIf { it >= 0 }
    val blur = store.manifest?.rules?.lyricBlur ?: true
    val list = rememberLazyListState()
    LaunchedEffect(active) { active?.let { list.animateScrollToItem(maxOf(0, it - 2)) } }
    Box(Modifier.fillMaxSize()) {
        ArtMeshBackground(store.artFile(now))
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom + WindowInsetsSides.Top))) {
            Row(Modifier.padding(start = 28.dp, end = 28.dp, top = 24.dp, bottom = 16.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                CoverImage(store.artFile(now), Modifier.size(54.dp), RoundedCornerShape(6.dp))
                Column(Modifier.weight(1f)) {
                    Text(now.title, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(now.artist, fontSize = 15.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Box(Modifier.size(34.dp).glass(CircleShape).clickable(onClick = onMore), contentAlignment = Alignment.Center) {
                    Icon(Icons.Filled.MoreHoriz, "More Options", tint = Color.White, modifier = Modifier.size(20.dp))
                }
            }
            LazyColumn(Modifier.weight(1f).graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen).drawWithContent {
                drawContent()
                // Fade the last 15 % out (the iOS mask): keep the content, scaled by this alpha.
                drawRect(Brush.verticalGradient(0f to Color.Black, 0.85f to Color.Black, 1f to Color.Transparent,
                    startY = 0f, endY = size.height), blendMode = BlendMode.DstIn)
            }, state = list, contentPadding = PaddingValues(horizontal = 28.dp, vertical = 32.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                itemsIndexed(lyrics.lines) { i, line ->
                    val opacity = when { i == active -> 1f; active != null && i < active -> 0.3f; else -> 0.25f }
                    Box(Modifier.fillMaxWidth().alpha(opacity).clickable { store.seekToTrack(line.start) }) {
                        if (blur && line.profanity.isNotEmpty()) {
                            FlowRow { segments(line).forEach { (t, bad) ->
                                Text(t, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Color.White, lineHeight = 34.sp,
                                    modifier = if (bad) Modifier.blur(6.dp) else Modifier)
                            } }
                        } else {
                            Text(line.text, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Color.White, lineHeight = 34.sp)
                        }
                    }
                }
            }
            Box(Modifier.padding(horizontal = 30.dp).padding(top = 10.dp, bottom = 24.dp)) {
                UtilityRow(onCloseLyrics, onAirPlay, onQueue, selected = PlayerMode.LYRICS)
            }
        }
    }
}

/** The line cut into words, profane spans marked (splitSegments, word by word so a FlowRow can wrap it). */
private fun segments(line: LyricsFile.Line): List<Pair<String, Boolean>> {
    val text = line.text
    val bad = BooleanArray(text.length)
    line.profanity.forEach { s -> for (i in s.location until minOf(text.length, s.location + s.length)) if (i >= 0) bad[i] = true }
    val out = mutableListOf<Pair<String, Boolean>>()
    var start = 0
    for (i in 1..text.length) {
        if (i == text.length || bad[i] != bad[start] || text[i - 1] == ' ') {
            out += text.substring(start, i) to bad[start]
            start = i
        }
    }
    return out
}
