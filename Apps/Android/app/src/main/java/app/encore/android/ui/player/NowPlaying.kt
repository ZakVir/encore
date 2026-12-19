package app.encore.android.ui.player

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.MicState
import app.encore.android.kit.Track
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.*
import app.encore.android.ui.sets.SetsMenu

/** Now Playing (NowPlayingView.swift), fed from the store. */
@Composable
fun NowPlaying(store: EncoreStore, now: Track, onSkip: () -> Unit, onLyrics: () -> Unit, onAirPlay: () -> Unit,
               onQueue: () -> Unit, onMore: () -> Unit) {
    val mic = store.mic
    val hold = mic.isOn && mic.reason == MicState.Reason.HOLD_POINT
    val holdName = if (hold) mic.momentName else null
    val micBannerTitle = if (hold) (if (store.holdingForSetID != null) "Set ended" else "Hold point") else "Mic on"
    val compact = LocalConfigurationCompact.current
    fun gap(p: Int): Dp = if (compact) (p * 0.35f).dp else p.dp
    val art = store.artFile(now)
    Box(Modifier.fillMaxSize()) {
        ArtMeshBackground(art)
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom + WindowInsetsSides.Top))) {
            if (holdName != null) {
                Box(Modifier.fillMaxWidth().padding(top = 20.dp, bottom = 12.dp), contentAlignment = Alignment.Center) {
                    MicBanner(micBannerTitle, "Before $holdName · waiting")
                }
            }
            PlayerLayout(art = {
                Artwork(art, dim = mic.isOn && holdName == null,
                    Modifier.widthIn(max = 560.dp).padding(horizontal = if (holdName != null) 62.dp else 32.dp, vertical = 16.dp))
            }) {
                Column(Modifier.padding(horizontal = 30.dp).padding(bottom = gap(24))) {
                    TitleRow(store, now, onMore)
                    Spacer(Modifier.height(gap(24)))
                    ScrubberSection(store.nowElapsed, store.nowDuration) { store.seekToElapsed(it) }
                    Spacer(Modifier.height(gap(6)))
                    StatusLine(store)
                    Spacer(Modifier.height(gap(18)))
                    Box(Modifier.fillMaxWidth().height(66.dp), contentAlignment = Alignment.Center) {
                        if (holdName != null) {
                            StartPill(mic.buttonTitle) { store.toggleMic() }
                        } else {
                            PlayerTransport(store.isPlaying, mic.isOn, store::previousTrack, store::togglePlayPause, onSkip)
                        }
                    }
                    Spacer(Modifier.height(gap(24)))
                    VolumeRow(store.volume, store::changeVolume)
                    Spacer(Modifier.height(gap(28)))
                    UtilityRow(onLyrics, onAirPlay, onQueue)
                }
            }
        }
    }
}

/** Phones in landscape get the tighter gaps (verticalSizeClass == .compact). */
val LocalConfigurationCompact = compositionLocalOf { false }

@Composable
fun MicBanner(title: String, subtitle: String) {
    Row(Modifier.glass(RoundedCornerShape(50)).padding(start = 10.dp, end = 18.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.size(30.dp).background(EncoreColors.MicRed, CircleShape), contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Mic, null, tint = Color.White, modifier = Modifier.size(16.dp))
        }
        Column {
            Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
            Text(subtitle, fontSize = 12.sp, color = EncoreColors.Secondary)
        }
    }
}

/** The big red "Start <moment>" capsule at a hold point. */
@Composable
fun StartPill(title: String, onClick: () -> Unit) {
    Row(Modifier.clip(RoundedCornerShape(50)).background(EncoreColors.MicRed).clickable(onClick = onClick).padding(horizontal = 30.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(Icons.Filled.Mic, null, tint = Color.White, modifier = Modifier.size(20.dp))
        Text(title, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
    }
}


@Composable
fun Artwork(file: java.io.File?, dim: Boolean, modifier: Modifier = Modifier) {
    Box(modifier.aspectRatio(1f).alpha(if (dim) 0.55f else 1f)
        .shadow(24.dp, RoundedCornerShape(12.dp), ambientColor = Color.Black.copy(alpha = 0.38f), spotColor = Color.Black.copy(alpha = 0.38f))) {
        CoverImage(file, Modifier.fillMaxSize(), RoundedCornerShape(12.dp))
    }
}

@Composable
private fun TitleRow(store: EncoreStore, now: Track, onMore: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            if (store.hasSets) store.currentSet?.name?.let {
                Text(it.uppercase(), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = EncoreColors.Secondary, maxLines = 1)
            }
            Text(now.title, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(now.artist, fontSize = 20.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (store.hasSets) SetsMenu(store)
            Box(Modifier.size(34.dp).glass(CircleShape).clickable(onClick = onMore), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.MoreHoriz, "More Options", tint = Color.White, modifier = Modifier.size(20.dp))
            }
        }
    }
}

@Composable
fun ScrubberSection(elapsed: Double, duration: Double, onSeek: (Double) -> Unit) {
    var scrub by remember { mutableStateOf<Float?>(null) }
    val shown = scrub?.let { it * duration } ?: elapsed
    val progress = if (duration > 0) (shown / duration).toFloat().coerceIn(0f, 1f) else 0f
    Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
        Scrubber(progress, { scrub = it }, { onSeek(it * duration) }, scrub != null)
        Row {
            Text(formatTime(shown), fontSize = 12.sp, fontWeight = FontWeight.Medium, color = EncoreColors.Secondary)
            Spacer(Modifier.weight(1f))
            Text("-" + formatTime(maxOf(0.0, duration - shown)), fontSize = 12.sp, fontWeight = FontWeight.Medium, color = EncoreColors.Secondary)
        }
    }
}

@Composable
private fun StatusLine(store: EncoreStore) {
    val mic = store.mic
    val hold = mic.isOn && mic.reason == MicState.Reason.HOLD_POINT
    val style = Modifier.fillMaxWidth()
    when {
        mic.isOn -> Text(if (hold) "Music faded out as planned · talk, then tap Start"
            else "Paused at ${formatTime(store.nowElapsed)} · fades back in over 2 s",
            style, fontSize = 12.sp, color = EncoreColors.Secondary, textAlign = TextAlign.Center)
        store.setNotice != null -> Text(store.setNotice!!, style, fontSize = 12.sp, color = EncoreColors.Pink,
            textAlign = TextAlign.Center, maxLines = 1)
        store.nextTrack != null -> {
            val up = store.upcomingTransition
            val style2 = up?.style ?: if (store.nowIsPlaylist) null else store.manifest?.transitions?.firstOrNull { it.from == store.nowTrack?.id }?.technique?.displayName
            var text = "Next: ${store.nextTrack!!.title}"
            if (style2 != null && up != null) text += " · $style2 in ${formatTime(up.secondsUntil)}" else if (style2 != null) text += " · $style2"
            val options = store.transitionOptions
            if (options.isEmpty()) {
                Text(text, style, fontSize = 12.sp, color = EncoreColors.Secondary, textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis)
            } else {
                var open by remember { mutableStateOf(false) }
                Box(style, contentAlignment = Alignment.Center) {
                    Row(Modifier.clickable { open = true }, verticalAlignment = Alignment.CenterVertically) {
                        Text(text, fontSize = 12.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, false))
                        Icon(Icons.Filled.UnfoldMore, null, tint = EncoreColors.Secondary, modifier = Modifier.size(12.dp))
                    }
                    DropdownMenu(open, { open = false }, containerColor = Color(0xFF2C2C2E)) {
                        Text("Change the transition", Modifier.padding(horizontal = 16.dp, vertical = 6.dp), fontSize = 13.sp, color = EncoreColors.Secondary)
                        options.forEach { t ->
                            DropdownMenuItem({ Text(t.displayName, color = Color.White) }, { store.changeTransition(t); open = false },
                                leadingIcon = { if (t.displayName == style2) Icon(Icons.Filled.Check, null, tint = Color.White) })
                        }
                    }
                }
            }
        }
    }
}

fun formatTime(seconds: Double): String {
    val total = maxOf(0, Math.round(seconds).toInt())
    return "%d:%02d".format(total / 60, total % 60)
}
