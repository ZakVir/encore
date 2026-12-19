package app.encore.android.ui.sets

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.MixSet
import app.encore.android.kit.SkipTiming
import app.encore.android.model.EncoreStore
import app.encore.android.model.SetStatus
import app.encore.android.remote.SetSummary
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.common.glass
import app.encore.android.ui.home.SectionHeader

val SetStatus.label: String?
    get() = when (this) {
        SetStatus.PLAYING -> "Playing"; SetStatus.STARTING -> "Starting"; SetStatus.UP_NEXT -> "Up Next"
        SetStatus.DONE -> "Done"; SetStatus.LATER -> null
    }

/** A content card's press: a small dip (CardPressStyle). */
@Composable
fun Modifier.cardPress(onClick: () -> Unit): Modifier {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val s by animateFloatAsState(if (pressed) 0.97f else 1f, label = "card")
    return this.graphicsLayer { scaleX = s; scaleY = s; alpha = if (pressed) 0.75f else 1f }.clickable(source, null, onClick = onClick)
}

/** "Sets" shelf on Home: a card per set. Tap one to go to it. */
@Composable
fun SetsShelf(store: EncoreStore) {
    var target by remember { mutableStateOf<SetSummary?>(null) }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionHeader("Sets")
        LazyRow(contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            items(store.sets, key = { it.id }) { set ->
                SetCard(set, store.setArtFile(set.id), store.setStatus(set.id), Modifier.cardPress {
                    if (store.setStatus(set.id) == SetStatus.PLAYING) store.requestNowPlaying() else target = set
                })
            }
        }
    }
    target?.let { set ->
        GoToSetDialog(store, set, onDismiss = { target = null }) { timing ->
            val wasPlaying = store.isPlaying
            store.goToSet(set.id, timing)
            if (!wasPlaying) store.requestNowPlaying()
            target = null
        }
    }
}

/** The "Go to <set>" action sheet (confirmationDialog). */
@Composable
fun GoToSetDialog(store: EncoreStore, set: SetSummary, onDismiss: () -> Unit, onGo: (SkipTiming) -> Unit) {
    val holding = store.holdingForSetID == set.id
    ActionSheet(title = "Go to ${set.name}",
        message = if (holding) "The music is waiting for you." else "${set.kindName} · ${set.startDescription}",
        actions = if (holding) listOf("Start ${set.name}" to { onGo(SkipTiming.NEXT_BAR) })
        else MixSet.Entry.Timing.entries.map { t -> t.displayName to { onGo(t.skipTiming) } },
        onDismiss = onDismiss)
}

/** One set on the shelf: art with a status badge. */
@Composable
fun SetCard(set: SetSummary, art: java.io.File?, status: SetStatus, modifier: Modifier = Modifier) {
    Column(modifier.width(140.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(140.dp).alpha(if (status == SetStatus.DONE) 0.6f else 1f)) {
            CoverImage(art, Modifier.fillMaxSize(), RoundedCornerShape(10.dp))
            status.label?.let { l ->
                Text(l, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White,
                    modifier = Modifier.padding(8.dp).background(
                        if (status == SetStatus.PLAYING || status == SetStatus.STARTING) EncoreColors.Pink else Color.Black.copy(alpha = 0.6f),
                        CircleShape).padding(horizontal = 8.dp, vertical = 3.dp))
            }
        }
        Text(set.name, fontSize = 17.sp, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text("${set.kindName} · ${set.startDescription}", fontSize = 15.sp, color = EncoreColors.Secondary, maxLines = 2,
            minLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

/** The Sets button on Now Playing: a glass circle opening the set menu. */
@Composable
fun SetsMenu(store: EncoreStore) {
    var open by remember { mutableStateOf(false) }
    var timingsFor by remember { mutableStateOf<String?>(null) }
    Box {
        Box(Modifier.size(34.dp).glass(CircleShape).clickable { open = true }, contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Layers, "Sets", tint = Color.White, modifier = Modifier.size(18.dp))
        }
        DropdownMenu(open, { open = false; timingsFor = null }, containerColor = Color(0xFF2C2C2E)) {
            for (s in store.sets) {
                val holding = s.id == store.holdingForSetID
                val current = s.id == store.currentSetID && store.holdingForSetID == null
                when {
                    holding -> DropdownMenuItem({ Text("Start ${s.name}", color = Color.White) },
                        { store.goToSet(s.id, SkipTiming.NEXT_BAR); open = false }, leadingIcon = { Icon(Icons.Filled.PlayArrow, null, tint = Color.White) })
                    current -> DropdownMenuItem({ Text(s.name, color = EncoreColors.Secondary) }, {}, enabled = false,
                        leadingIcon = { Icon(Icons.Filled.Check, null, tint = EncoreColors.Secondary) })
                    timingsFor == s.id -> MixSet.Entry.Timing.entries.forEach { t ->
                        DropdownMenuItem({ Text("    ${t.displayName}", color = Color.White) }, { store.goToSet(s.id, t.skipTiming); open = false; timingsFor = null })
                    }
                    else -> DropdownMenuItem({ Text("Go to ${s.name}", color = Color.White) }, { timingsFor = s.id },
                        leadingIcon = { Icon(Icons.AutoMirrored.Filled.ArrowForward, null, tint = Color.White) })
                }
            }
            if (store.pendingSetID != null || store.scheduledSetID != null) {
                HorizontalDivider()
                DropdownMenuItem({ Text("Cancel Set Change", color = EncoreColors.MicRed) }, { store.cancelSetChange(); open = false },
                    leadingIcon = { Icon(Icons.Filled.Cancel, null, tint = EncoreColors.MicRed) })
            }
        }
    }
}

/** The set picker the player can open as a sheet (the same choices as the menu). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SetsSheet(store: EncoreStore, onDismiss: () -> Unit) {
    var target by remember { mutableStateOf<SetSummary?>(null) }
    ModalBottomSheet(onDismiss, containerColor = Color(0xFF1C1C1E)) {
        Column(Modifier.padding(bottom = 24.dp)) {
            for (s in store.sets) {
                Row(Modifier.fillMaxWidth().clickable { target = s }.padding(horizontal = 20.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    CoverImage(store.setArtFile(s.id), Modifier.size(44.dp), RoundedCornerShape(6.dp))
                    Column(Modifier.padding(start = 12.dp).weight(1f)) {
                        Text(s.name, color = Color.White, fontSize = 17.sp)
                        Text("${s.kindName} · ${s.startDescription}", color = EncoreColors.Secondary, fontSize = 13.sp)
                    }
                    store.setStatus(s.id).label?.let { Text(it, color = EncoreColors.Pink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold) }
                }
            }
        }
    }
    target?.let { s -> GoToSetDialog(store, s, { target = null }) { t -> store.goToSet(s.id, t); target = null; onDismiss() } }
}

/** iOS confirmationDialog: a title, message, the actions and Cancel. */
@Composable
fun ActionSheet(title: String, message: String?, actions: List<Pair<String, () -> Unit>>, onDismiss: () -> Unit) {
    AlertDialog(onDismissRequest = onDismiss, containerColor = Color(0xFF2C2C2E),
        title = { Text(title, color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.SemiBold) },
        text = {
            Column {
                message?.let { Text(it, color = EncoreColors.Secondary, fontSize = 13.sp) }
                Spacer(Modifier.height(8.dp))
                actions.forEach { (label, act) ->
                    HorizontalDivider(color = EncoreColors.Separator)
                    TextButton(onClick = { act() }, Modifier.fillMaxWidth()) { Text(label, color = EncoreColors.Pink, fontSize = 17.sp) }
                }
            }
        },
        confirmButton = {},
        dismissButton = { TextButton(onDismiss) { Text("Cancel", color = EncoreColors.Pink, fontWeight = FontWeight.SemiBold) } })
}

/** The iPhone's remote-mode answer to Add Song / Add from Bench. */
@Composable
fun AddSongsOnMacAlert(onDismiss: () -> Unit) {
    AlertDialog(onDismissRequest = onDismiss, containerColor = Color(0xFF2C2C2E),
        title = { Text("Add songs on the Mac", color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.SemiBold) },
        text = { Text("The Mac plays the party in Remote for Mac mode, so songs are added there.", color = EncoreColors.Secondary, fontSize = 13.sp) },
        confirmButton = { TextButton(onDismiss) { Text("OK", color = EncoreColors.Pink, fontWeight = FontWeight.SemiBold) } })
}
