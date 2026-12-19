package app.encore.android.ui.player

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.Track
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.ArtMeshBackground
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors

/** One row of the queue (QueueItem). */
data class QueueItem(val position: Int, val track: Track, val transitionLabel: String?, val setID: String?, val setName: String?,
                     val isPlayed: Boolean = false, val isCurrent: Boolean = false) {
    val id: String get() = "$position/${track.id}"
}

/** The whole queue: played (dimmed), the one playing (highlighted), then what's coming (RootTabView.fullQueueItems). */
fun fullQueueItems(store: EncoreStore, now: Track): List<QueueItem> {
    val m = store.manifest ?: return emptyList()
    val withSets = m.hasSets
    val setID = store.currentSet?.id ?: m.setIDForTrack(now.id)
    val items = store.playedQueueEntries.mapIndexed { i, e ->
        QueueItem(-1000 + i, e.track, null, e.setID, e.setID?.let { m.set(it)?.name }, isPlayed = true)
    }.toMutableList()
    items += QueueItem(-1, now, null, if (withSets) setID else null, if (withSets) setID?.let { m.set(it)?.name } else null, isCurrent = true)
    var previous = now.id
    store.upcomingQueueEntries.forEachIndexed { i, e ->
        val inPlaylist = (e.setID ?: m.setIDForTrack(e.track.id))?.let { m.set(it) }?.isPlaylist == true
        val t = if (inPlaylist) null else m.transitions.firstOrNull { it.from == previous && it.to == e.track.id }
        previous = e.track.id
        val label = t?.let { if (it.lengthBars > 0) "${it.technique.displayName} · ${it.lengthBars} bars" else it.technique.displayName }
        items += QueueItem(i, e.track, label, e.setID, e.setID?.let { m.set(it)?.name })
    }
    return items
}

@Composable
fun QueueView(store: EncoreStore, now: Track, blockName: String, onSkipHere: (Track) -> Unit, onLyrics: () -> Unit,
              onAirPlay: () -> Unit, onCloseQueue: () -> Unit) {
    val items = fullQueueItems(store, now)
    val compact = LocalConfigurationCompact.current
    val list = rememberLazyListState()
    val currentIndex = items.indexOfFirst { it.isCurrent }
    // Flatten with set headers: a header before each run of one set.
    val rows = remember(items) {
        val out = mutableListOf<Any>()
        var lastSet: String? = "\u0000"
        val withHeaders = items.any { it.setName != null }
        items.forEach { if (withHeaders && it.setName != lastSet) { it.setName?.let { n -> out += n }; lastSet = it.setName }; out += it }
        out
    }
    LaunchedEffect(now.id) {
        val idx = rows.indexOfFirst { it is QueueItem && it.isCurrent }
        if (idx >= 0) list.animateScrollToItem(maxOf(0, idx - 3))
    }
    Box(Modifier.fillMaxSize()) {
        ArtMeshBackground(store.artFile(now))
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom + WindowInsetsSides.Top))) {
            if (!compact) {
                Row(Modifier.padding(start = 24.dp, end = 24.dp, top = 24.dp, bottom = 18.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    CoverImage(store.artFile(now), Modifier.size(64.dp), RoundedCornerShape(8.dp))
                    Column {
                        Text(now.title, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(now.artist, fontSize = 15.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            Row(Modifier.padding(horizontal = 24.dp).padding(bottom = 6.dp), verticalAlignment = Alignment.Bottom) {
                Text("Queue", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Color.White)
                Spacer(Modifier.weight(1f))
                Text(blockName, fontSize = 15.sp, color = EncoreColors.Secondary)
            }
            LazyColumn(Modifier.weight(1f), state = list) {
                itemsIndexed(rows) { _, row ->
                    if (row is String) {
                        Text(row.uppercase(), Modifier.padding(start = 24.dp, end = 24.dp, top = 16.dp), fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold, color = EncoreColors.Secondary)
                    } else if (row is QueueItem) {
                        QueueRow(store, row) { onSkipHere(row.track) }
                    }
                }
            }
            Box(Modifier.padding(horizontal = 30.dp).padding(top = 10.dp, bottom = if (compact) 4.dp else 24.dp)) {
                UtilityRow(onLyrics, onAirPlay, onCloseQueue, selected = PlayerMode.QUEUE)
            }
        }
    }
}

@Composable
private fun QueueRow(store: EncoreStore, item: QueueItem, onTap: () -> Unit) {
    Column(Modifier.alpha(if (item.isPlayed) 0.5f else 1f)
        .then(if (item.isCurrent) Modifier.padding(horizontal = 12.dp).background(Color.White.copy(alpha = 0.14f), RoundedCornerShape(12.dp)).padding(horizontal = 12.dp)
        else Modifier.padding(horizontal = 24.dp))) {
        item.transitionLabel?.let {
            Row(Modifier.height(26.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(Icons.Filled.GraphicEq, null, tint = EncoreColors.Tertiary, modifier = Modifier.size(11.dp))
                Text(it, fontSize = 12.sp, color = EncoreColors.Tertiary)
            }
        }
        Box(Modifier.height(56.dp).fillMaxWidth().clickable(onClick = onTap)) {
            Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                CoverImage(store.artFile(item.track), Modifier.size(48.dp), RoundedCornerShape(6.dp))
                Column(Modifier.weight(1f)) {
                    Text(item.track.title, fontSize = 17.sp, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(item.track.artist, fontSize = 13.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (item.isCurrent) Icon(Icons.Filled.GraphicEq, "Playing now", tint = EncoreColors.Pink)
            }
            HorizontalDivider(Modifier.align(Alignment.BottomStart).padding(start = 60.dp), 0.5.dp, EncoreColors.Separator)
        }
    }
}
