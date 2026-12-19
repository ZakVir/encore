package app.encore.android.ui.player

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.encore.android.kit.SkipTiming
import app.encore.android.kit.Track
import app.encore.android.model.EncoreStore
import app.encore.android.ui.common.CoverImage
import app.encore.android.ui.common.EncoreColors
import app.encore.android.ui.common.glass
import kotlin.math.roundToInt

/** Emergency Skip (SkipSheet.swift) as a bottom sheet. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SkipSheet(store: EncoreStore, target: Track, onDone: () -> Unit) {
    val plans = remember(target.id) { store.skipPlans(target) }
    val seconds = plans.mapValues { store.secondsUntil(it.value.startTime) }
    var selected by remember { mutableStateOf(SkipTiming.NEXT_BAR) }
    val haptics = LocalHapticFeedback.current
    ModalBottomSheet(onDismissRequest = onDone, containerColor = Color(0xFF1C1C1E), sheetState = rememberModalBottomSheetState()) {
        Column(Modifier.padding(bottom = 12.dp)) {
            Row(Modifier.padding(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                CoverImage(store.artFile(target), Modifier.size(64.dp), RoundedCornerShape(10.dp))
                Column(Modifier.weight(1f)) {
                    Text("Skip To", fontSize = 13.sp, color = EncoreColors.Secondary)
                    Text(target.title, fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    val parts = mutableListOf(target.artist, "${target.bpm.roundToInt()} BPM")
                    plans[selected]?.landing?.label?.takeIf { it.isNotEmpty() }?.let {
                        parts += if (it == "Planned start") "starts where planned" else "enters at the $it"
                    }
                    Text(parts.joinToString(" · "), fontSize = 15.sp, color = EncoreColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            Column(Modifier.padding(16.dp).clip(RoundedCornerShape(10.dp)).background(Color(0xFF2C2C2E))) {
                listOf(SkipTiming.NEXT_BAR, SkipTiming.NEXT_BEAT, SkipTiming.PHRASE_END).forEachIndexed { i, timing ->
                    if (i > 0) HorizontalDivider(Modifier.padding(start = 16.dp), 0.5.dp, EncoreColors.Separator)
                    Row(Modifier.fillMaxWidth().clickable { selected = timing }.padding(horizontal = 16.dp, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(title(timing), fontSize = 17.sp, color = Color.White)
                            Text(detail(timing, plans, seconds), fontSize = 13.sp, color = EncoreColors.Secondary)
                        }
                        if (selected == timing) Icon(Icons.Filled.Check, "Selected", tint = EncoreColors.Pink)
                    }
                }
            }
            Text("Afterwards the mix carries on from ${target.title} in the planned order.",
                Modifier.padding(horizontal = 32.dp), fontSize = 13.sp, color = EncoreColors.Secondary)
            Row(Modifier.padding(horizontal = 16.dp).padding(top = 16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(Modifier.weight(1f).height(50.dp).glass(RoundedCornerShape(50)).clickable(onClick = onDone), contentAlignment = Alignment.Center) {
                    Text("Cancel", fontWeight = FontWeight.SemiBold, color = Color.White, fontSize = 17.sp)
                }
                Box(Modifier.weight(2f).height(50.dp).clip(RoundedCornerShape(50)).background(EncoreColors.Pink)
                    .clickable { haptics.performHapticFeedback(HapticFeedbackType.LongPress); store.skip(target, selected); onDone() },
                    contentAlignment = Alignment.Center) {
                    Text("Skip", fontWeight = FontWeight.SemiBold, color = Color.White, fontSize = 17.sp)
                }
            }
        }
    }
}

private fun title(t: SkipTiming) = when (t) {
    SkipTiming.NEXT_BEAT -> "Right now"; SkipTiming.NEXT_BAR -> "On the next bar"; SkipTiming.PHRASE_END -> "At the end of this phrase"
}

private fun detail(t: SkipTiming, plans: Map<SkipTiming, app.encore.android.kit.SkipPlan>, seconds: Map<SkipTiming, Double>): String {
    val parts = mutableListOf<String>()
    plans[t]?.let { p ->
        parts += p.technique.displayName
        val bars = p.lengthBars.roundToInt()
        if (bars > 0) parts += if (bars == 1) "1 bar" else "$bars bars"
    }
    val s = seconds[t]
    if (s != null && s >= 1) parts += "in ${formatTime(s)}" else if (parts.isEmpty()) plans[t]?.reason?.let { parts += it }
    return if (parts.isEmpty()) when (t) {
        SkipTiming.NEXT_BEAT -> "Cuts in on the next beat"; SkipTiming.NEXT_BAR -> "Blends in on the next bar"
        SkipTiming.PHRASE_END -> "Waits for the phrase to finish"
    } else parts.joinToString(" · ")
}
