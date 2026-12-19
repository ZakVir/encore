package app.encore.android.ui.player

import android.content.Intent
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import app.encore.android.kit.Track
import app.encore.android.model.EncoreStore
import app.encore.android.ui.sets.ActionSheet
import kotlinx.coroutines.launch

enum class PlayerMode { PLAYER, LYRICS, QUEUE }

/** The full-screen player (RootTabView.nowPlayingSheet): Now Playing, the mix animation, Lyrics or Queue. */
@Composable
fun FullPlayer(store: EncoreStore, initialMode: PlayerMode, onClose: () -> Unit, onConnectToMac: () -> Unit = {}) {
    var mode by remember { mutableStateOf(initialMode) }
    var showMore by remember { mutableStateOf(false) }
    var skipTarget by remember { mutableStateOf<Track?>(null) }
    var addNote by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val config = LocalConfiguration.current
    val drag = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    BackHandler { if (mode != PlayerMode.PLAYER) mode = PlayerMode.PLAYER else onClose() }

    // The Mac reports no song for a moment while it changes songs (Previous, a skip): keep showing the last one,
    // and close only if nothing is playing for 3 s.
    var lastNow by remember { mutableStateOf(store.nowTrack) }
    store.nowTrack?.let { lastNow = it }
    val missing = store.nowTrack == null
    LaunchedEffect(missing) { if (missing) { kotlinx.coroutines.delay(3000); if (store.nowTrack == null) onClose() } }
    val now = lastNow ?: run { LaunchedEffect(Unit) { onClose() }; return }
    val next = store.nextTrack
    val blockName = store.manifest?.timeline?.firstOrNull { b -> b.entries.any { it.trackID == now.id } }?.name ?: "Tonight"
    val onAirPlay = {
        val panel = Intent("android.settings.panel.action.MEDIA_OUTPUT")
        runCatching { context.startActivity(panel) }.onFailure { runCatching { context.startActivity(Intent(Settings.ACTION_SOUND_SETTINGS)) } }
        Unit
    }

    CompositionLocalProvider(LocalConfigurationCompact provides (config.screenWidthDp > config.screenHeightDp && config.screenHeightDp < 500)) {
        Box(Modifier.fillMaxSize().graphicsLayer { translationY = drag.value }.background(Color.Black)
            .pointerInput(Unit) {
                // Pull down near the top to close, like the iOS sheet.
                detectVerticalDragGestures(onDragEnd = {
                    scope.launch { if (drag.value > 220f) onClose() else drag.animateTo(0f) }
                }) { change, dy ->
                    if (change.position.y < 260f || drag.value > 0f) scope.launch { drag.snapTo((drag.value + dy).coerceAtLeast(0f)) }
                }
            }) {
            val mixingSoon = next != null && (store.mixProgress != null || (store.isPlaying && (store.upcomingTransition?.secondsUntil ?: Double.MAX_VALUE) <= 24))
            when {
                mode == PlayerMode.PLAYER && mixingSoon -> MixTransition(store, now, next!!, { mode = PlayerMode.QUEUE },
                    { mode = PlayerMode.LYRICS }, onAirPlay, { mode = PlayerMode.QUEUE }, { showMore = true })
                mode == PlayerMode.PLAYER -> NowPlaying(store, now, { mode = PlayerMode.QUEUE }, { mode = PlayerMode.LYRICS }, onAirPlay,
                    { mode = PlayerMode.QUEUE }, { showMore = true })
                mode == PlayerMode.LYRICS -> LyricsView(store, now, { mode = PlayerMode.PLAYER }, onAirPlay, { mode = PlayerMode.QUEUE }, { showMore = true })
                else -> QueueView(store, now, blockName, { skipTarget = it }, { mode = PlayerMode.LYRICS }, onAirPlay, { mode = PlayerMode.PLAYER })
            }
            // Grab handle.
            Box(Modifier.align(Alignment.TopCenter).windowInsetsPadding(WindowInsets.statusBars).padding(top = 6.dp)
                .size(36.dp, 5.dp).background(Color.White.copy(alpha = 0.35f), RoundedCornerShape(50)))
        }
    }

    if (showMore) {
        ActionSheet(now.title, null, listOf(
            "Skip To…" to { mode = PlayerMode.QUEUE; showMore = false },
            "Add Song…" to { addNote = true; showMore = false },
            (if (mode == PlayerMode.LYRICS) "Hide Lyrics" else "Lyrics") to { mode = if (mode == PlayerMode.LYRICS) PlayerMode.PLAYER else PlayerMode.LYRICS; showMore = false },
            (if (store.mic.isOn) store.mic.buttonTitle else "Mic On") to { store.toggleMic(); showMore = false },
            "Connect to Mac" to { showMore = false; onClose(); onConnectToMac() },
        ), onDismiss = { showMore = false })
    }
    skipTarget?.let { SkipSheet(store, it) { skipTarget = null } }
    if (addNote) app.encore.android.ui.sets.AddSongsOnMacAlert { addNote = false }
}
