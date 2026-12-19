package app.encore.android.ui.home

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.*
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.common.glass
import app.encore.android.ui.sets.SetsShelf
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Clock times for the party, from the event's start time and time zone (PartyClock.swift). */
object PartyClock {
    private fun start(e: Event) = runCatching {
        LocalDateTime.parse("${e.date} ${e.startTime ?: "18:00"}", DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))
            .atZone(ZoneId.of(e.timezone))
    }.getOrNull()
    fun time(e: Event, offset: Double): String = start(e)?.plusSeconds(offset.toLong())
        ?.format(DateTimeFormatter.ofPattern("h:mm a", Locale.US)) ?: ManifestSummary.clock(offset)
    fun day(e: Event): String = start(e)?.format(DateTimeFormatter.ofPattern("EEE, MMM d", Locale.US)) ?: e.date
    fun length(seconds: Double): String { val m = Math.round(seconds).toInt() / 60; return if (m >= 60) "${m / 60} hr ${m % 60} min" else "$m min" }
}

@Composable
fun LargeTitle(title: String, trailing: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, fontSize = 34.sp, fontWeight = FontWeight.Bold, color = Color.White, modifier = Modifier.weight(1f))
        trailing?.invoke()
    }
}

@Composable
fun SectionHeader(title: String) {
    Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Color.White)
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = EncoreColors.Secondary, modifier = Modifier.size(22.dp))
    }
}

@Composable
fun HomeView(store: EncoreStore, bottomPadding: androidx.compose.ui.unit.Dp) {
    val m = store.manifest
    var addNote by remember { mutableStateOf(false) }
    if (addNote) app.encore.android.ui.sets.AddSongsOnMacAlert { addNote = false }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).windowInsetsPadding(WindowInsets.statusBars)) {
        LargeTitle("Home") {
            Box(Modifier.size(36.dp).glass(CircleShape).clickable { addNote = true }, contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.Add, "Add", tint = Color.White, modifier = Modifier.size(20.dp))
            }
        }
        if (m == null) {
            Empty(Icons.Filled.QueueMusic, "No Party Yet", if (store.connection == app.encore.android.remote.RemoteConnectionState.Connected)
                "Waiting for the Mac's party…" else "Connect to your Mac in the Mac tab.")
            return@Column
        }
        val schedule = remember(m) { MixSchedule(m) }
        Column(verticalArrangement = Arrangement.spacedBy(28.dp), modifier = Modifier.padding(bottom = bottomPadding + 24.dp)) {
            TonightCard(m, store.isPlaying) {
                if (!store.isPlaying) store.requestNowPlaying()
                store.togglePlayPause()
            }
            if (store.hasSets) SetsShelf(store)
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionHeader("The Night")
                LazyRow(contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    items(m.timeline.filter { it.kind == Block.Kind.MAIN }, key = { it.id }) { block ->
                        val start = schedule.items.firstOrNull { it.blockID == block.id }?.start ?: block.plannedStart
                        Column(Modifier.width(140.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            CoverImage(store.partyFile(block.entries.firstOrNull()?.let { m.tracks[it.trackID]?.art }), Modifier.size(140.dp), RoundedCornerShape(10.dp))
                            Text(block.name, fontSize = 17.sp, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("${PartyClock.time(m.event, start)} · ${block.entries.size} songs", fontSize = 15.sp, color = EncoreColors.Secondary, maxLines = 1)
                        }
                    }
                }
            }
            if (m.moments.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                SectionHeader("Moments")
                m.moments.forEachIndexed { i, moment ->
                    val start = schedule.items.firstOrNull { it.blockID == moment.blockID }?.start ?: 0.0
                    Row(Modifier.fillMaxWidth().clickable { store.requestNowPlaying() }.padding(horizontal = 16.dp, vertical = 12.dp)) {
                        Text(moment.name, fontSize = 17.sp, color = Color.White, modifier = Modifier.weight(1f))
                        Text(PartyClock.time(m.event, start), fontSize = 17.sp, color = EncoreColors.Secondary)
                    }
                    if (i < m.moments.size - 1) HorizontalDivider(Modifier.padding(start = 16.dp), 0.5.dp, EncoreColors.Separator)
                }
            }
        }
    }
}

@Composable
fun Empty(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, message: String) {
    Column(Modifier.fillMaxWidth().padding(top = 120.dp, start = 32.dp, end = 32.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(icon, null, tint = EncoreColors.Secondary, modifier = Modifier.size(48.dp))
        Text(title, fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Color.White)
        Text(message, fontSize = 15.sp, color = EncoreColors.Secondary, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
    }
}

/** The hero card: art-like gradient, only its play button is glass. */
@Composable
private fun TonightCard(m: Manifest, isPlaying: Boolean, onPlay: () -> Unit) {
    Box(Modifier.padding(horizontal = 16.dp).fillMaxWidth().height(180.dp).clip(RoundedCornerShape(22.dp))
        .background(Brush.linearGradient(listOf(Color(0.42f, 0.2f, 0.48f), Color(0.72f, 0.22f, 0.38f), Color(0.55f, 0.3f, 0.25f)),
            Offset.Zero, Offset.Infinite))) {
        Row(Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(20.dp), verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("TONIGHT", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.75f))
                Text(m.event.name, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${PartyClock.day(m.event)} · ${PartyClock.length(ManifestSummary(m).totalDuration)}", fontSize = 17.sp, color = Color.White.copy(alpha = 0.8f))
            }
            Box(Modifier.size(60.dp).glass(CircleShape).clickable(onClick = onPlay), contentAlignment = Alignment.Center) {
                Icon(if (isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow, if (isPlaying) "Pause" else "Play", tint = Color.White, modifier = Modifier.size(28.dp))
            }
        }
    }
}
