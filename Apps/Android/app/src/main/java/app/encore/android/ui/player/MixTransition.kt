package app.encore.android.ui.player

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.layout
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.Track
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.common.glass
import java.io.File
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.roundToInt

private enum class MixPhase { PRE_MIX, STEP_BACK, MIXING, SETTLED }

/** The signature mix animation (MixTransitionView.swift): step back, two covers crossing, settle. */
@Composable
fun MixTransition(store: EncoreStore, now: Track, next: Track, onSkip: () -> Unit, onLyrics: () -> Unit, onAirPlay: () -> Unit,
                  onQueue: () -> Unit, onMore: () -> Unit) {
    val mixing = store.mixProgress
    val barPosition = mixing?.barPosition ?: -0.5
    val totalBars = mixing?.totalBars ?: 8
    val styleName = store.upcomingTransition?.style ?: ""
    val remaining = if (mixing != null) store.mixSecondsRemaining else (store.upcomingTransition?.secondsUntil ?: 0.0).roundToInt()
    val elapsed = if (mixing != null) store.incomingPosition else store.nowElapsed
    val duration = if (mixing != null) next.duration else store.nowDuration
    val phase = when { barPosition < -1 -> MixPhase.PRE_MIX; barPosition < 0 -> MixPhase.STEP_BACK; barPosition < totalBars -> MixPhase.MIXING; else -> MixPhase.SETTLED }
    val progress = if (totalBars > 0) (barPosition / totalBars).coerceIn(0.0, 1.0) else 0.0
    val compact = LocalConfigurationCompact.current
    fun gap(p: Int): Dp = if (compact) (p * 0.4f).dp else p.dp
    val outArt = store.artFile(now)
    val inArt = store.artFile(next)

    Box(Modifier.fillMaxSize()) {
        MixBackground(phase == MixPhase.SETTLED)
        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom + WindowInsetsSides.Top))) {
            PlayerLayout(art = {
                ScaledStage(353.dp, 360.dp, Modifier.padding(horizontal = 20.dp)) {
                    Stage(phase, progress, outArt, inArt, styleName, remaining, barPosition, totalBars, store.beatFraction, now.title)
                }
            }) {
                Column {
                    Column(Modifier.padding(horizontal = 26.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                Text(if (phase == MixPhase.MIXING || phase == MixPhase.SETTLED) next.title else now.title,
                                    fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(when (phase) {
                                    MixPhase.PRE_MIX, MixPhase.STEP_BACK -> now.artist
                                    MixPhase.MIXING -> "${next.artist} · mixing from ${now.title}"
                                    MixPhase.SETTLED -> next.artist
                                }, fontSize = 15.sp, color = Color.White.copy(alpha = 0.72f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                            Box(Modifier.size(34.dp).glass(CircleShape).clickable(onClick = onMore), contentAlignment = Alignment.Center) {
                                Icon(Icons.Filled.MoreHoriz, "More Options", tint = Color.White, modifier = Modifier.size(20.dp))
                            }
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            CapsuleBarSolid((elapsed / maxOf(duration, 1.0)).toFloat())
                            Row {
                                Text(formatTime(elapsed), fontSize = 11.sp, color = Color.White.copy(alpha = 0.62f))
                                Spacer(Modifier.weight(1f))
                                Text("-" + formatTime(maxOf(0.0, duration - elapsed)), fontSize = 11.sp, color = Color.White.copy(alpha = 0.62f))
                            }
                        }
                        if (phase == MixPhase.STEP_BACK) Text("${next.title} is coming in", Modifier.fillMaxWidth(), fontSize = 12.sp,
                            color = Color.White.copy(alpha = 0.72f), textAlign = TextAlign.Center)
                        else if (phase == MixPhase.PRE_MIX) Text("Next: ${next.title} · $styleName in ${formatTime(remaining.toDouble())}",
                            Modifier.fillMaxWidth(), fontSize = 12.sp, color = Color.White.copy(alpha = 0.72f), textAlign = TextAlign.Center)
                    }
                    Spacer(Modifier.height(gap(22)))
                    Box(Modifier.padding(horizontal = 26.dp)) {
                        PlayerTransport(store.isPlaying, store.mic.isOn, store::previousTrack, store::togglePlayPause, onSkip)
                    }
                    Spacer(Modifier.height(gap(22)))
                    Box(Modifier.padding(horizontal = 26.dp)) { VolumeRow(store.volume, store::changeVolume) }
                    Spacer(Modifier.height(gap(24)))
                    UtilityRow(onLyrics, onAirPlay, onQueue)
                    Spacer(Modifier.height(gap(16)))
                }
            }
        }
    }
}

@Composable
private fun CapsuleBarSolid(fraction: Float) {
    Box(Modifier.fillMaxWidth().height(5.dp).clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = 0.25f))) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(fraction.coerceIn(0f, 1f)).background(Color.White))
    }
}

/** Fixed-size choreography drawn at its design size and scaled to fit (ScaledStage). */
@Composable
private fun ScaledStage(w: Dp, h: Dp, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    BoxWithConstraints(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        val scale = minOf(maxWidth / w, maxHeight / h, 1.7f).coerceAtLeast(0.2f)
        Box(Modifier.layout { m, c ->
            val p = m.measure(androidx.compose.ui.unit.Constraints.fixed(w.roundToPx(), h.roundToPx()))
            layout((p.width * scale).roundToInt(), (p.height * scale).roundToInt()) {
                p.placeWithLayer(((p.width * scale - p.width) / 2).roundToInt(), ((p.height * scale - p.height) / 2).roundToInt()) {
                    scaleX = scale; scaleY = scale
                }
            }
        }) { Box(Modifier.size(w, h), content = content) }
    }
}

@Composable
private fun Stage(phase: MixPhase, progress: Double, outArt: File?, inArt: File?, style: String, remaining: Int, bar: Double,
                  total: Int, beat: Double, outTitle: String) {
    val spec = spring<Dp>(dampingRatio = 0.75f, stiffness = 300f)
    // Outgoing cover: full (pre-mix) → stepped back → small top-left (mixing) → gone (settled).
    val outSize by animateDpAsState(when (phase) { MixPhase.PRE_MIX -> 320.dp; MixPhase.STEP_BACK -> 248.dp; else -> 172.dp }, spec, label = "os")
    val outX by animateDpAsState(when (phase) { MixPhase.PRE_MIX -> 16.dp; else -> 4.dp }, spec, label = "ox")
    val outY by animateDpAsState(if (phase == MixPhase.MIXING) 4.dp else 0.dp, spec, label = "oy")
    val outAlpha by animateFloatAsState(when (phase) { MixPhase.SETTLED -> 0f; MixPhase.MIXING -> maxOf(0.35f, 1f - progress.toFloat() * 0.45f); else -> 1f }, label = "oa")
    // Incoming cover: peeking off the right edge → big bottom-right (mixing) → full (settled).
    val inSize by animateDpAsState(when (phase) { MixPhase.PRE_MIX, MixPhase.STEP_BACK -> 170.dp; MixPhase.MIXING -> 226.dp; MixPhase.SETTLED -> 320.dp }, spec, label = "is")
    val inX by animateDpAsState(when (phase) { MixPhase.PRE_MIX -> 420.dp; MixPhase.STEP_BACK -> 294.dp; MixPhase.MIXING -> 126.dp; MixPhase.SETTLED -> 16.dp }, spec, label = "ix")
    val inY by animateDpAsState(when (phase) { MixPhase.PRE_MIX, MixPhase.STEP_BACK -> 84.dp; MixPhase.MIXING -> 118.dp; MixPhase.SETTLED -> 0.dp }, spec, label = "iy")
    val cardX by animateDpAsState(if (phase == MixPhase.STEP_BACK) 61.dp else 184.dp, spec, label = "cx")
    val cardY by animateDpAsState(if (phase == MixPhase.STEP_BACK) 274.dp else 8.dp, spec, label = "cy")
    Box(Modifier.fillMaxSize()) {
        Cover(outArt, outSize, outX, outY, outAlpha, if (phase == MixPhase.PRE_MIX) 18.dp else 16.dp)
        if (phase == MixPhase.STEP_BACK || phase == MixPhase.MIXING) {
            TransitionCard(style, remaining, bar, total, beat,
                if (phase == MixPhase.STEP_BACK) (if (remaining > 2) "Starts in $remaining seconds" else "Starting now") else "$outTitle fades out",
                Modifier.offset(cardX, cardY).width(if (phase == MixPhase.STEP_BACK) 230.dp else 172.dp))
        }
        Cover(inArt, inSize, inX, inY, if (phase == MixPhase.STEP_BACK) 0.95f else 1f, 16.dp)
    }
}

@Composable
private fun Cover(file: File?, size: Dp, x: Dp, y: Dp, alpha: Float, radius: Dp) {
    if (alpha <= 0.01f) return
    Box(Modifier.offset(x, y).size(size).alpha(alpha).shadow(26.dp, RoundedCornerShape(radius))) {
        CoverImage(file, Modifier.fillMaxSize(), RoundedCornerShape(radius))
    }
}

@Composable
fun TransitionCard(style: String, remaining: Int, bar: Double, total: Int, beat: Double, footer: String, modifier: Modifier = Modifier) {
    Column(modifier.glass(RoundedCornerShape(18.dp)).padding(horizontal = 14.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(Icons.Filled.GraphicEq, null, tint = Color.White, modifier = Modifier.size(12.dp))
            Text(style, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1, modifier = Modifier.weight(1f))
            Text(formatTime(remaining.toDouble()), fontSize = 12.sp, color = Color.White.copy(alpha = 0.75f))
        }
        MixBarSegments(maxOf(0.0, bar), total, beat)
        Text(footer, fontSize = 12.sp, color = Color.White.copy(alpha = 0.72f), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** Per-bar segments: done bars bright, the current one pulsing on the beat, the rest dim. */
@Composable
fun MixBarSegments(barPosition: Double, totalBars: Int, beatFraction: Double, modifier: Modifier = Modifier) {
    val count = maxOf(1, totalBars)
    val current = floor(barPosition).toInt()
    val pulse = (0.65 + 0.35 * cos(beatFraction * Math.PI * 2)).toFloat()
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        repeat(count) { i ->
            val c = when { i < current -> Color.White; i == current -> Color.White.copy(alpha = pulse); else -> Color.White.copy(alpha = 0.25f) }
            Box(Modifier.weight(1f).height(3.5.dp).clip(RoundedCornerShape(50)).background(c))
        }
    }
}

@Composable
private fun MixBackground(settled: Boolean) {
    val a = listOf(Color(0.26f, 0.12f, 0.24f), Color(0.16f, 0.10f, 0.24f), Color(0.08f, 0.06f, 0.10f))
    val b = listOf(Color(0.34f, 0.16f, 0.22f), Color(0.24f, 0.12f, 0.22f), Color(0.08f, 0.05f, 0.09f))
    val c0 by animateColorAsState(if (settled) b[0] else a[0], tween(1500), label = "m0")
    val c1 by animateColorAsState(if (settled) b[1] else a[1], tween(1500), label = "m1")
    val c2 by animateColorAsState(if (settled) b[2] else a[2], tween(1500), label = "m2")
    Canvas(Modifier.fillMaxSize()) {
        drawRect(Brush.linearGradient(listOf(c0, c1, c2), Offset.Zero, Offset(size.width, size.height)))
    }
}
