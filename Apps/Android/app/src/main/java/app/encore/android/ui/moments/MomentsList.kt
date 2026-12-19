package app.encore.android.ui.moments

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.outlined.Mic
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.MicState
import app.encore.android.kit.MixSchedule
import app.encore.android.kit.Moment
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.home.Empty
import app.encore.android.ui.home.LargeTitle
import app.encore.android.ui.home.PartyClock
import app.encore.android.ui.player.StartPill

/** The Moments tab (MomentsTabView + MomentsListView). */
@Composable
fun MomentsList(store: EncoreStore, bottomPadding: Dp) {
    val m = store.manifest
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).windowInsetsPadding(WindowInsets.statusBars).padding(bottom = bottomPadding)) {
        LargeTitle("Moments")
        if (m == null || m.moments.isEmpty()) { Empty(Icons.Filled.AutoAwesome, "No Moments", ""); return@Column }
        val schedule = remember(m) { MixSchedule(m) }
        val hold = store.mic.isOn && store.mic.reason == MicState.Reason.HOLD_POINT
        fun subtitle(mo: Moment): String {
            val d = PartyClock.length(mo.duration)
            return if (mo.kind == Moment.Kind.PERFORMANCE) "${mo.audio.size} ${if (mo.audio.size == 1) "track" else "tracks"} · $d · plays exactly as cut"
            else "$d · ${mo.kind.rawValue.replace('_', ' ').split(' ').joinToString(" ") { it.replaceFirstChar(Char::uppercase) }}"
        }
        fun time(mo: Moment) = PartyClock.time(m.event, schedule.items.firstOrNull { it.blockID == mo.blockID }?.start ?: 0.0)
        val first = m.moments.first()
        val waiting = hold && store.mic.momentName == first.name
        Group {
            Column(Modifier.clickable { store.requestNowPlaying() }.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (waiting) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(24.dp).background(EncoreColors.MicRed, CircleShape), contentAlignment = Alignment.Center) {
                        Icon(Icons.Filled.Mic, null, tint = Color.White, modifier = Modifier.size(12.dp))
                    }
                    Text("Hold Point · Waiting", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = EncoreColors.MicRed)
                } else Text("Up Next · ${time(first)}", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = EncoreColors.Pink)
                Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(first.name, fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    Text(subtitle(first), fontSize = 15.sp, color = EncoreColors.Secondary)
                }
                first.cueSheet.forEach { cue ->
                    Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Text(app.encore.android.ui.player.formatTime(cue.time), Modifier.width(42.dp), fontSize = 15.sp, color = EncoreColors.Secondary)
                        Text(cue.text, fontSize = 15.sp, color = Color.White)
                    }
                }
                if (first.holdBefore) {
                    HorizontalDivider(color = EncoreColors.Separator, thickness = 0.5.dp)
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Icon(Icons.Outlined.Mic, null, tint = EncoreColors.Secondary, modifier = Modifier.size(14.dp))
                        Text(if (waiting) "Music faded out as planned · talk, then tap Start."
                            else "Hold point: the music fades out before it and waits. Tap the Mic button to start it.", fontSize = 13.sp, color = EncoreColors.Secondary)
                    }
                }
                if (waiting) Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { StartPill("Start ${first.name}") { store.setMic(false) } }
            }
        }
        if (m.moments.size > 1) {
            Text("Later Tonight", Modifier.padding(start = 32.dp, top = 24.dp, bottom = 6.dp), fontSize = 13.sp, color = EncoreColors.Secondary)
            Group {
                m.moments.drop(1).forEachIndexed { i, mo ->
                    if (i > 0) HorizontalDivider(Modifier.padding(start = 16.dp), 0.5.dp, EncoreColors.Separator)
                    Row(Modifier.fillMaxWidth().clickable { store.requestNowPlaying() }.padding(horizontal = 16.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(mo.name, fontSize = 17.sp, color = Color.White)
                            Text(subtitle(mo), fontSize = 13.sp, color = EncoreColors.Secondary)
                        }
                        Text(time(mo), fontSize = 15.sp, color = EncoreColors.Secondary)
                    }
                }
            }
        }
    }
}

/** An inset-grouped section: rounded cell background with margins. */
@Composable
fun Group(content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().background(EncoreColors.Cell, RoundedCornerShape(10.dp)), content = content)
}
