package app.encore.android.ui

import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import app.encore.android.kit.Track
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.common.glass
import app.encore.android.ui.connect.ConnectView
import app.encore.android.ui.connect.PairingSheet
import app.encore.android.ui.home.Empty
import app.encore.android.ui.home.HomeView
import app.encore.android.ui.home.LargeTitle
import app.encore.android.ui.home.PartyClock
import app.encore.android.ui.mini.MiniPlayer
import app.encore.android.ui.moments.Group
import app.encore.android.ui.moments.MomentsList
import app.encore.android.ui.player.FullPlayer
import app.encore.android.ui.player.PlayerMode
import app.encore.android.ui.player.SkipSheet

/** The shell (RootTabView): tabs, the mini player, the full-screen player, notices and pairing. */
@Composable
fun EncoreApp(store: EncoreStore) {
    var tab by rememberSaveable { mutableIntStateOf(0) }
    var player by remember { mutableStateOf<PlayerMode?>(null) }
    var searchSkip by remember { mutableStateOf<Track?>(null) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { store.appBecameActive() }
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) { store.appWentToBackground() }
    LaunchedEffect(store.nowPlayingRequested) {
        if (store.nowPlayingRequested) { store.nowPlayingRequested = false; if (store.nowTrack != null) player = PlayerMode.PLAYER }
    }
    val bottom = 150.dp
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        when (tab) {
            0 -> HomeView(store, bottom)
            1 -> LibraryTab(store, bottom)
            2 -> MomentsList(store, bottom)
            3 -> ConnectView(store, bottom)
            else -> SearchTab(store, bottom) { searchSkip = it }
        }
        Column(Modifier.align(Alignment.BottomCenter).windowInsetsPadding(WindowInsets.navigationBars).padding(horizontal = 16.dp).padding(bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (store.nowTrack != null) MiniPlayer(store, onTap = { player = PlayerMode.PLAYER })
            TabBar(tab) { tab = it }
        }
        store.notice?.let { Notice(it, Modifier.align(Alignment.TopCenter)) }
        AnimatedVisibility(player != null, enter = slideInVertically(tween(350)) { it }, exit = slideOutVertically(tween(300)) { it }) {
            FullPlayer(store, player ?: PlayerMode.PLAYER, onClose = { player = null }, onConnectToMac = { tab = 3 })
        }
        if (player != null) store.notice?.let { Notice(it, Modifier.align(Alignment.TopCenter).padding(top = 24.dp)) }
    }
    store.pairingRequest?.let { r -> PairingSheet(r, { store.pair(r.macName, it) }, { store.pairingRequest = null }) }
    searchSkip?.let { SkipSheet(store, it) { searchSkip = null } }
}

@Composable
private fun Notice(text: String, modifier: Modifier) {
    Text(text, modifier.windowInsetsPadding(WindowInsets.statusBars).padding(top = 8.dp).shadow(10.dp, RoundedCornerShape(50))
        .glass(RoundedCornerShape(50), strong = true).background(Color(0xCC1C1C1E), RoundedCornerShape(50)).padding(horizontal = 18.dp, vertical = 10.dp),
        color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
}

/** iOS 26's floating glass tab bar, with the search circle beside it. */
@Composable
private fun TabBar(selected: Int, onSelect: (Int) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.weight(1f).height(62.dp).shadow(12.dp, RoundedCornerShape(50)).glass(RoundedCornerShape(50), strong = true)
            .background(Color(0xCC1C1C1E), RoundedCornerShape(50)).padding(4.dp)) {
            TabItem(Icons.Filled.Home, "Home", selected == 0) { onSelect(0) }
            TabItem(Icons.Outlined.GridView, "Library", selected == 1) { onSelect(1) }
            TabItem(Icons.Outlined.StarOutline, "Moments", selected == 2) { onSelect(2) }
            TabItem(Icons.Outlined.DesktopMac, "Mac", selected == 3) { onSelect(3) }
        }
        Box(Modifier.size(62.dp).shadow(12.dp, CircleShape).glass(CircleShape, strong = true).background(Color(0xCC1C1C1E), CircleShape)
            .clickable { onSelect(4) }, contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Search, "Search", tint = if (selected == 4) EncoreColors.Pink else Color.White, modifier = Modifier.size(24.dp))
        }
    }
}

@Composable
private fun RowScope.TabItem(icon: ImageVector, label: String, selected: Boolean, onClick: () -> Unit) {
    Column(Modifier.weight(1f).fillMaxHeight().background(if (selected) Color.White.copy(alpha = 0.12f) else Color.Transparent, RoundedCornerShape(50))
        .clickable(onClick = onClick), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Icon(icon, label, tint = if (selected) EncoreColors.Pink else Color.White, modifier = Modifier.size(24.dp))
        Text(label, fontSize = 10.sp, fontWeight = FontWeight.Medium, color = if (selected) EncoreColors.Pink else Color.White)
    }
}

@Composable
private fun LibraryTab(store: EncoreStore, bottom: androidx.compose.ui.unit.Dp) {
    val m = store.manifest
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars)) {
        LargeTitle("Library")
        if (m == null) { Empty(Icons.Outlined.Layers, "No Mixes", "The Mac's party shows here once you're connected."); return }
        Group {
            Column(Modifier.padding(16.dp)) {
                Text(store.partyName ?: m.event.name, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                Text("${m.tracks.size} songs · ${PartyClock.length(app.encore.android.kit.ManifestSummary(m).totalDuration)}", fontSize = 15.sp, color = EncoreColors.Secondary)
            }
        }
    }
}

/** Search: songs, artists and moments in tonight's party. Tapping a song offers Skip Here. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SearchTab(store: EncoreStore, bottom: androidx.compose.ui.unit.Dp, onSkip: (Track) -> Unit) {
    var query by rememberSaveable { mutableStateOf("") }
    val m = store.manifest
    val tracks = m?.playOrder?.mapNotNull { m.tracks[it] } ?: emptyList()
    val needle = query.trim()
    val songs = if (needle.isEmpty()) tracks else tracks.filter { it.title.contains(needle, true) || it.artist.contains(needle, true) }
    val moments = m?.moments?.filter { needle.isEmpty() || it.name.contains(needle, true) } ?: emptyList()
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars)) {
        LargeTitle("Search")
        TextField(query, { query = it }, Modifier.padding(horizontal = 16.dp).fillMaxWidth(), singleLine = true,
            leadingIcon = { Icon(Icons.Filled.Search, null, tint = EncoreColors.Secondary) },
            placeholder = { Text("Songs, Artists, Moments", color = EncoreColors.Secondary) }, shape = RoundedCornerShape(12.dp),
            colors = TextFieldDefaults.colors(focusedContainerColor = EncoreColors.Cell, unfocusedContainerColor = EncoreColors.Cell,
                focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent, focusedTextColor = Color.White, unfocusedTextColor = Color.White,
                cursorColor = EncoreColors.Pink))
        LazyColumn(contentPadding = PaddingValues(bottom = bottom)) {
            if (songs.isNotEmpty()) item { Text("Songs", Modifier.padding(start = 16.dp, top = 20.dp, bottom = 6.dp), fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Color.White) }
            items(songs, key = { it.id }) { t ->
                Row(Modifier.fillMaxWidth().clickable { onSkip(t) }.padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    CoverImage(store.artFile(t), Modifier.size(44.dp), RoundedCornerShape(6.dp))
                    Column { Text(t.title, color = Color.White, fontSize = 17.sp); Text(t.artist, color = EncoreColors.Secondary, fontSize = 15.sp) }
                }
            }
            if (moments.isNotEmpty()) item { Text("Moments", Modifier.padding(start = 16.dp, top = 20.dp, bottom = 6.dp), fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Color.White) }
            items(moments, key = { "m" + it.id }) { mo ->
                Row(Modifier.fillMaxWidth().padding(16.dp)) {
                    Text(mo.name, Modifier.weight(1f), color = Color.White, fontSize = 17.sp)
                    Text(PartyClock.length(mo.duration), color = EncoreColors.Secondary, fontSize = 17.sp)
                }
            }
            if (needle.isNotEmpty() && songs.isEmpty() && moments.isEmpty()) item { Empty(Icons.Filled.Search, "No Results for “$needle”", "Check the spelling or try a new search.") }
        }
    }
}
