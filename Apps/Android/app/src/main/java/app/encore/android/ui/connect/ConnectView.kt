package app.encore.android.ui.connect

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.model.EncoreStore
import app.encore.android.model.PairingRequest
import app.encore.android.remote.RemoteConnectionState
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.home.LargeTitle
import app.encore.android.ui.moments.Group

/** The Mac tab (MacView): connection card, Macs on this Wi-Fi, Connect by IP, network check. */
@Composable
fun ConnectView(store: EncoreStore, bottomPadding: Dp) {
    val c = store.connection
    val focus = LocalFocusManager.current
    var host by remember { mutableStateOf(store.lastMacHost) }
    LaunchedEffect(Unit) { store.appBecameActive() }
    val statusLabel = when (c) {
        RemoteConnectionState.Connected -> "Connected"; RemoteConnectionState.Connecting -> "Connecting…"
        is RemoteConnectionState.Reconnecting -> "Reconnecting…"; is RemoteConnectionState.Failed -> "Can't Connect"
        RemoteConnectionState.Disconnected -> "Not Connected"
    }
    val statusColor = when (c) { RemoteConnectionState.Connected -> Color(0xFF30D158); RemoteConnectionState.Connecting, is RemoteConnectionState.Reconnecting -> Color(0xFFFF9F0A); else -> Color(0xFFFF453A) }
    val detail = if (c is RemoteConnectionState.Failed) c.reason else if (store.isPlaying) "Encore is playing" else "Encore is ready"
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).windowInsetsPadding(WindowInsets.statusBars).padding(bottom = bottomPadding + 24.dp)) {
        LargeTitle("Mac")
        Group {
            Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Box(Modifier.size(40.dp).background(Color(0x2EEBEBF5), RoundedCornerShape(10.dp)), contentAlignment = Alignment.Center) {
                    Icon(Icons.Filled.DesktopMac, null, tint = Color.White)
                }
                Column(Modifier.weight(1f)) {
                    Text(store.connectedMacName ?: "No Mac Connected", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                    Text(detail, fontSize = 15.sp, color = EncoreColors.Secondary)
                }
                if (store.wantsRemote || c != RemoteConnectionState.Disconnected) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Box(Modifier.size(8.dp).background(statusColor, CircleShape))
                    Text(statusLabel, fontSize = 15.sp, color = EncoreColors.Secondary)
                }
            }
        }
        Footer("Music plays through the Mac's speakers. This phone shows what's playing and what's coming, and Pause fades the music out for announcements.")
        Header("Macs on This Wi-Fi")
        Group {
            if (store.discoveredMacs.isEmpty()) Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Filled.WifiTethering, null, tint = EncoreColors.Secondary)
                Text("Looking for Encore on this Wi-Fi…", color = EncoreColors.Secondary, fontSize = 17.sp)
            }
            store.discoveredMacs.forEachIndexed { i, mac ->
                if (i > 0) HorizontalDivider(Modifier.padding(start = 52.dp), 0.5.dp, EncoreColors.Separator)
                Row(Modifier.fillMaxWidth().clickable { store.connect(mac) }.padding(16.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.Filled.DesktopMac, null, tint = EncoreColors.Pink)
                    Text(mac.name, Modifier.weight(1f), fontSize = 17.sp, color = Color.White)
                    if (store.connectedMacName == mac.name) {
                        Text(statusLabel, fontSize = 15.sp, color = EncoreColors.Secondary)
                        Icon(Icons.Filled.Check, null, tint = EncoreColors.Pink)
                    }
                }
            }
        }
        Footer("Tap a Mac to control it. The mix stays on the Mac; this phone only shows what's playing and sends your taps.")
        if (c != RemoteConnectionState.Connected) {
            Header("Can't See Your Mac?")
            Group {
                Row(Modifier.padding(horizontal = 16.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextField(host, { host = it }, Modifier.weight(1f), placeholder = { Text("Connect by IP, e.g. 192.168.8.20", color = EncoreColors.Tertiary) },
                        singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go),
                        keyboardActions = KeyboardActions(onGo = { focus.clearFocus(); store.connect(host) }),
                        colors = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent,
                            focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent, focusedTextColor = Color.White,
                            unfocusedTextColor = Color.White, cursorColor = EncoreColors.Pink))
                    TextButton({ focus.clearFocus(); store.connect(host) }, enabled = host.isNotEmpty()) { Text("Connect", color = if (host.isNotEmpty()) EncoreColors.Pink else EncoreColors.Tertiary, fontSize = 17.sp) }
                }
            }
            Header("Party Network")
            Group {
                Row(Modifier.padding(16.dp)) {
                    Text("This phone", Modifier.weight(1f), fontSize = 17.sp, color = Color.White)
                    Text(networkStatus(LocalContext.current), fontSize = 17.sp, color = EncoreColors.Secondary)
                }
            }
            Footer("Join the travel router's main Wi-Fi on both devices, not a Guest network. If they can't see each other, turn off client isolation on the router or switch it to router mode.")
        }
        if (store.wantsRemote || c != RemoteConnectionState.Disconnected) {
            Spacer(Modifier.height(24.dp))
            Group {
                Text("Disconnect", Modifier.fillMaxWidth().clickable { store.disconnect() }.padding(16.dp), color = EncoreColors.MicRed, fontSize = 17.sp)
            }
        } else {
            Spacer(Modifier.height(24.dp))
            Group { Text("Connect to a Mac", Modifier.fillMaxWidth().clickable { store.chooseRemote() }.padding(16.dp), color = EncoreColors.Pink, fontSize = 17.sp) }
        }
    }
}

@Composable private fun Header(text: String) = Text(text, Modifier.padding(start = 32.dp, top = 24.dp, bottom = 6.dp), fontSize = 13.sp, color = EncoreColors.Secondary)
@Composable private fun Footer(text: String) = Text(text, Modifier.padding(start = 32.dp, end = 32.dp, top = 6.dp), fontSize = 13.sp, color = EncoreColors.Secondary)

private fun networkStatus(context: Context): String {
    val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return "No network"
    return if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) "On Wi-Fi" else "Not on Wi-Fi (join the party router)"
}

/** Asks once for a Mac's 6-digit code (PairingSheet). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PairingSheet(request: PairingRequest, onPair: (String) -> Unit, onCancel: () -> Unit) {
    var code by remember { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    ModalBottomSheet(onCancel, containerColor = Color(0xFF1C1C1E)) {
        Column(Modifier.padding(horizontal = 16.dp).padding(bottom = 32.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onCancel) { Text("Cancel", color = EncoreColors.Pink) }
                Text("Connect to ${request.macName}", Modifier.weight(1f), fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color.White,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center, maxLines = 1)
                TextButton({ onPair(code) }, enabled = code.length == 6) { Text("Connect", color = if (code.length == 6) EncoreColors.Pink else EncoreColors.Tertiary, fontWeight = FontWeight.SemiBold) }
            }
            Text(if (request.wrongCode) "THAT CODE DIDN'T WORK" else "ENTER THE CODE FROM YOUR MAC", Modifier.padding(start = 16.dp, top = 16.dp, bottom = 6.dp),
                fontSize = 13.sp, color = if (request.wrongCode) EncoreColors.MicRed else EncoreColors.Secondary)
            TextField(code, { v -> val d = v.filter(Char::isDigit).take(6); code = d; if (d.length == 6) onPair(d) },
                Modifier.fillMaxWidth().focusRequester(focus).background(EncoreColors.Cell, RoundedCornerShape(10.dp)),
                placeholder = { Text("6-digit code", fontSize = 22.sp, color = EncoreColors.Tertiary) }, textStyle = LocalTextStyle.current.copy(fontSize = 22.sp, color = Color.White),
                singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                colors = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent,
                    focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent, cursorColor = EncoreColors.Pink))
            Text("On ${request.macName}, open Encore › Now Playing and click the iPhone button in the toolbar to see its pairing code. You only do this once for each Mac.",
                Modifier.padding(start = 16.dp, end = 16.dp, top = 6.dp), fontSize = 13.sp, color = EncoreColors.Secondary)
        }
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
}
