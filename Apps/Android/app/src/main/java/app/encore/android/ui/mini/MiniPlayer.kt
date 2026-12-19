package app.encore.android.ui.mini

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.Mic
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.ManifestSummary
import app.encore.android.kit.MicState
import app.encore.android.model.EncoreStore
import app.encore.android.model.MiniPhase
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.common.glass
import app.encore.android.ui.player.MixBarSegments
import app.encore.android.ui.player.Pressable
import app.encore.android.ui.player.formatTime
import kotlin.math.roundToInt

/** The mini player above the tab bar: MiniPlayerView, or MiniPlayerTransitionView while a mix nears or runs. */
@Composable
fun MiniPlayer(store: EncoreStore, onTap: () -> Unit, modifier: Modifier = Modifier) {
    val now = store.nowTrack ?: return
    val next = store.nextTrack
    val phase = store.miniPlayerPhase
    val mic = store.mic
    val hold = mic.isOn && mic.reason == MicState.Reason.HOLD_POINT
    val radius = if (phase == MiniPhase.MIXING || phase == MiniPhase.UNFOLDING) 24.dp else 28.dp
    Box(modifier.fillMaxWidth().animateContentSize(spring(dampingRatio = 0.8f, stiffness = 400f))
        .shadow(12.dp, RoundedCornerShape(radius)).glass(RoundedCornerShape(radius), strong = true)
        .background(Color(0xCC1C1C1E), RoundedCornerShape(radius)).clickable(onClick = onTap)) {
        when {
            phase == MiniPhase.UNFOLDING && next != null -> Unfolding(store, now.title, next.title,
                store.upcomingTransition?.style ?: "", (store.upcomingTransition?.secondsUntil ?: 0.0).roundToInt())
            phase == MiniPhase.MIXING && next != null -> Mixing(store, now.title, next.title, store.upcomingTransition?.style ?: "")
            else -> {
                val subtitle = when {
                    hold -> "Waiting · Start ${mic.momentName ?: "next moment"}"
                    mic.isOn -> "Mic on · music paused · ${ManifestSummary.clock(store.micSeconds)}"
                    phase == MiniPhase.COUNTDOWN -> store.upcomingTransition?.let { "Up Next in ${ManifestSummary.clock(it.secondsUntil)}" }
                    else -> null
                }
                Row(Modifier.padding(horizontal = 8.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(11.dp)) {
                    CoverImage(store.artFile(now), Modifier.size(40.dp), CircleShape)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        Text(now.title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (!subtitle.isNullOrEmpty()) Text(subtitle, fontSize = 12.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Pressable(store::togglePlayPause, if (store.isPlaying && !mic.isOn) "Pause" else "Play", Modifier.size(36.dp)) {
                        Icon(if (store.isPlaying && !mic.isOn) Icons.Filled.Pause else Icons.Filled.PlayArrow, null, tint = Color.White, modifier = Modifier.size(24.dp))
                    }
                    Pressable(store::toggleMic, if (hold) "Start ${mic.momentName ?: ""}" else if (mic.isOn) "Mic On, Resume Music" else "Mic, Fade Music Out for an Announcement",
                        Modifier.size(36.dp).background(if (mic.isOn) (if (hold) EncoreColors.Pink else EncoreColors.MicRed) else Color.Transparent, CircleShape)) {
                        Icon(if (hold) Icons.Filled.PlayArrow else if (mic.isOn) Icons.Filled.Mic else Icons.Outlined.Mic, null, tint = Color.White, modifier = Modifier.size(20.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun Unfolding(store: EncoreStore, outTitle: String, inTitle: String, style: String, seconds: Int) {
    Column(Modifier.padding(horizontal = 14.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            CoverImage(store.artFile(store.nowTrack), Modifier.size(40.dp), CircleShape)
            Column(Modifier.weight(1f)) {
                Text(outTitle, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${formatTime(seconds.toDouble())} left", fontSize = 12.sp, color = EncoreColors.Secondary)
            }
            Pressable(store::togglePlayPause, "Play or pause", Modifier.size(32.dp)) {
                Icon(if (store.isPlaying && !store.mic.isOn) Icons.Filled.Pause else Icons.Filled.PlayArrow, null, tint = Color.White)
            }
        }
        HorizontalDivider(color = EncoreColors.Separator, thickness = 0.5.dp)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            CoverImage(store.artFile(store.nextTrack), Modifier.size(24.dp), RoundedCornerShape(6.dp))
            Text("Up Next · $inTitle", Modifier.weight(1f), fontSize = 12.sp, fontWeight = FontWeight.Medium, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(style, fontSize = 12.sp, color = EncoreColors.Secondary, maxLines = 1)
        }
    }
}

@Composable
private fun Mixing(store: EncoreStore, outTitle: String, inTitle: String, style: String) {
    val p = store.mixProgress
    Row(Modifier.padding(horizontal = 14.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(82.dp, 78.dp)) {
            CoverImage(store.artFile(store.nowTrack), Modifier.size(44.dp).alpha(0.75f), RoundedCornerShape(9.dp))
            CoverImage(store.artFile(store.nextTrack), Modifier.offset(24.dp, 20.dp).size(56.dp).shadow(8.dp, RoundedCornerShape(11.dp)), RoundedCornerShape(11.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(Icons.Filled.GraphicEq, null, tint = Color.White, modifier = Modifier.size(12.dp))
                Text(style, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1)
                Text(formatTime(store.mixSecondsRemaining.toDouble()), fontSize = 12.sp, color = EncoreColors.Secondary)
            }
            MixBarSegments(p?.barPosition ?: 0.0, p?.totalBars ?: 8, store.beatFraction)
            Text(inTitle, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("mixing from $outTitle", fontSize = 12.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}
