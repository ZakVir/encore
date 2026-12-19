package app.encore.android.ui.player

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** The cover and controls: stacked on a tall screen, side by side on a wide one (PlayerLayout.swift). */
@Composable
fun PlayerLayout(art: @Composable BoxScope.() -> Unit, controls: @Composable ColumnScope.() -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = maxWidth
        if (maxWidth > maxHeight) {
            Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Box(Modifier.weight(1f).fillMaxHeight().padding(vertical = 12.dp), contentAlignment = Alignment.Center, content = art)
                Column(Modifier.width(minOf(520.dp, w * 0.5f)).fillMaxHeight().verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.Center, content = controls)
            }
        } else {
            Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.weight(1f).heightIn(min = 120.dp).fillMaxWidth(), contentAlignment = Alignment.Center, content = art)
                Column(Modifier.widthIn(max = 560.dp).fillMaxWidth(), content = controls)
            }
        }
    }
}

/** `.buttonStyle(.pressable)`: shrinks and dims while pressed. */
@Composable
fun Pressable(onClick: () -> Unit, label: String, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.88f else 1f, spring(dampingRatio = 0.6f, stiffness = 700f), label = "press")
    Box(modifier.graphicsLayer { scaleX = scale; scaleY = scale; alpha = if (pressed) 0.7f else 1f }
        .clickable(source, null, onClick = onClick).semantics { contentDescription = label },
        contentAlignment = Alignment.Center, content = content)
}

/** Previous · Play/Pause · Skip, evenly spaced with Play/Pause in the middle (no Mic button: Pause is the fade). */
@Composable
fun PlayerTransport(isPlaying: Boolean, micOn: Boolean, onPrevious: () -> Unit, onPlayPause: () -> Unit, onSkip: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val playing = isPlaying && !micOn
    Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).widthIn(max = 440.dp), verticalAlignment = Alignment.CenterVertically) {
        Side(Icons.Filled.FastRewind, "Previous, back to the start or the song before", onPrevious)
        Pressable({ haptics.performHapticFeedback(HapticFeedbackType.LongPress); onPlayPause() },
            if (playing) "Pause, fades the music out" else "Play, fades the music back in", Modifier.weight(1f).height(60.dp)) {
            Icon(if (playing) Icons.Filled.Pause else Icons.Filled.PlayArrow, null, tint = Color.White, modifier = Modifier.size(56.dp))
        }
        Side(Icons.Filled.FastForward, "Skip, choose a song to jump to", onSkip)
    }
}

@Composable
private fun RowScope.Side(icon: ImageVector, label: String, action: () -> Unit) {
    Pressable(action, label, Modifier.weight(1f).height(60.dp)) {
        Icon(icon, null, tint = Color.White, modifier = Modifier.size(40.dp))
    }
}

/** The iOS capsule bar: track at 28 % white, fill at 92 %. */
@Composable
fun CapsuleBar(fraction: Float, height: Dp, modifier: Modifier = Modifier) {
    Box(modifier.height(height).clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = 0.28f))) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(fraction.coerceIn(0f, 1f)).clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = 0.92f)))
    }
}

/** Scrubber: thickens from 6 to 10 while the finger is on it; seeks on release. */
@Composable
fun Scrubber(fraction: Float, onScrub: (Float?) -> Unit, onSeek: (Float) -> Unit, scrubbing: Boolean) {
    val h by animateDpAsState(if (scrubbing) 10.dp else 6.dp, label = "scrub")
    BoxWithConstraints(Modifier.fillMaxWidth().height(28.dp)
        .pointerInput(Unit) {
            detectTapGestures(onPress = { o -> onScrub((o.x / size.width).coerceIn(0f, 1f)); if (tryAwaitRelease()) onSeek((o.x / size.width).coerceIn(0f, 1f)); onScrub(null) })
        }
        .pointerInput(Unit) {
            var last = 0f
            detectDragGestures(onDragStart = { last = (it.x / size.width).coerceIn(0f, 1f); onScrub(last) },
                onDragEnd = { onSeek(last); onScrub(null) }, onDragCancel = { onScrub(null) }) { change, _ ->
                last = (change.position.x / size.width).coerceIn(0f, 1f); onScrub(last)
            }
        }, contentAlignment = Alignment.CenterStart) {
        CapsuleBar(fraction, h, Modifier.fillMaxWidth())
    }
}

/** Volume: drag anywhere on the bar. */
@Composable
fun VolumeRow(volume: Double, onChange: (Double) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(Icons.Filled.VolumeMute, null, tint = Color(0x99EBEBF5), modifier = Modifier.size(16.dp))
        BoxWithConstraints(Modifier.weight(1f).height(28.dp)
            .pointerInput(Unit) { detectTapGestures { onChange((it.x / size.width).toDouble().coerceIn(0.0, 1.0)) } }
            .pointerInput(Unit) { detectDragGestures { c, _ -> onChange((c.position.x / size.width).toDouble().coerceIn(0.0, 1.0)) } }
            .semantics { contentDescription = "Volume ${(volume * 100).toInt()} percent" },
            contentAlignment = Alignment.CenterStart) {
            CapsuleBar(volume.toFloat(), 6.dp, Modifier.fillMaxWidth())
        }
        Icon(Icons.Filled.VolumeUp, null, tint = Color(0x99EBEBF5), modifier = Modifier.size(16.dp))
    }
}

/** Lyrics · Audio Output · Queue. `selected` highlights one (Lyrics or Queue open). */
@Composable
fun UtilityRow(onLyrics: () -> Unit, onAirPlay: () -> Unit, onQueue: () -> Unit, selected: PlayerMode? = null) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        UtilityButton(Icons.Filled.FormatQuote, "Lyrics", selected == PlayerMode.LYRICS, onLyrics)
        UtilityButton(Icons.Filled.Airplay, "Audio Output", false, onAirPlay)
        UtilityButton(Icons.Filled.FormatListBulleted, "Playing Next Queue", selected == PlayerMode.QUEUE, onQueue)
    }
}

@Composable
private fun UtilityButton(icon: ImageVector, label: String, selected: Boolean, action: () -> Unit) {
    Pressable(action, label, Modifier.size(44.dp).clip(RoundedCornerShape(10.dp))
        .background(if (selected) Color.White.copy(alpha = 0.2f) else Color.Transparent)) {
        Icon(icon, null, tint = if (selected) Color.White else Color(0x99EBEBF5), modifier = Modifier.size(24.dp))
    }
}
