package app.encore.android.ui.common

import android.graphics.BitmapFactory
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.core.graphics.ColorUtils
import coil.compose.AsyncImage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.math.cos
import kotlin.math.sin

/** The iOS app's palette (Apps/Shared/EncoreTint.swift and friends). */
object EncoreColors {
    /** System pink #FF375F, used instead of blue everywhere. */
    val Pink = Color(0xFFFF375F)
    /** iOS system red (dark mode), the Mic/hold colour. */
    val MicRed = Color(0xFFFF453A)
    val Background = Color.Black
    /** iOS label colours on dark. */
    val Primary = Color.White
    val Secondary = Color(0x99EBEBF5)
    val Tertiary = Color(0x4DEBEBF5)
    val Separator = Color(0x99545458)
    /** Grouped cell background (secondarySystemBackground, dark). */
    val Cell = Color(0xFF1C1C1E)
}

/** Four-quadrant colours from album art, darkened for legible overlays (ArtPalette.swift). */
data class ArtPalette(val topLeading: Color, val topTrailing: Color, val bottomLeading: Color, val bottomTrailing: Color, val average: Color) {
    companion object {
        val Fallback = ArtPalette(Color(0.36f, 0.17f, 0.33f), Color(0.23f, 0.17f, 0.42f), Color(0.29f, 0.12f, 0.17f),
            Color(0.14f, 0.13f, 0.22f), Color(0.26f, 0.15f, 0.29f))
        private val cache = mutableMapOf<String, ArtPalette>()

        fun from(file: File?): ArtPalette? {
            if (file == null) return null
            synchronized(cache) { cache[file.path]?.let { return it } }
            val opts = BitmapFactory.Options().apply { inSampleSize = 16 }
            val big = BitmapFactory.decodeFile(file.path, opts) ?: return null
            val bmp = android.graphics.Bitmap.createScaledBitmap(big, 32, 32, true)
            fun avg(x: IntRange, y: IntRange): Color {
                var r = 0.0; var g = 0.0; var b = 0.0; var n = 0
                for (yy in y) for (xx in x) { val p = bmp.getPixel(xx, yy); r += ((p shr 16) and 0xff) / 255.0; g += ((p shr 8) and 0xff) / 255.0; b += (p and 0xff) / 255.0; n++ }
                return legible(r / n, g / n, b / n)
            }
            val p = ArtPalette(avg(0..15, 0..15), avg(16..31, 0..15), avg(0..15, 16..31), avg(16..31, 16..31), avg(0..31, 0..31))
            synchronized(cache) { cache[file.path] = p }
            return p
        }

        /** Hue kept, saturation clamped to 0.22–0.92, brightness mapped into 0.35–0.45. */
        private fun legible(r: Double, g: Double, b: Double): Color {
            val hsv = FloatArray(3)
            android.graphics.Color.RGBToHSV((r * 255).toInt(), (g * 255).toInt(), (b * 255).toInt(), hsv)
            val maxC = maxOf(r, g, b)
            val sat = hsv[1].coerceIn(0.22f, 0.92f)
            val bright = (0.35 + maxC.coerceIn(0.0, 1.0) * 0.10).toFloat()
            return Color(android.graphics.Color.HSVToColor(floatArrayOf(hsv[0], sat, bright)))
        }
    }
}

/** Remembers an art file's palette (read off the main thread). */
@Composable
fun rememberArtPalette(file: File?): ArtPalette {
    var palette by remember { mutableStateOf(ArtPalette.Fallback) }
    LaunchedEffect(file?.path) {
        palette = withContext(Dispatchers.IO) { ArtPalette.from(file) } ?: ArtPalette.Fallback
    }
    return palette
}

/**
 * The slowly drifting background from the art's colours (ArtMeshBackground: a 3×3 mesh gradient, cross-fading over
 * 1.5 s). Compose has no mesh gradient: four soft corner glows over the average colour, drifting, then the same
 * top-to-bottom darkening.
 */
@Composable
fun ArtMeshBackground(file: File?, modifier: Modifier = Modifier) {
    val p = rememberArtPalette(file)
    val tl by animateColorAsState(p.topLeading, tween(1500), label = "tl")
    val tr by animateColorAsState(p.topTrailing, tween(1500), label = "tr")
    val bl by animateColorAsState(p.bottomLeading, tween(1500), label = "bl")
    val br by animateColorAsState(p.bottomTrailing, tween(1500), label = "br")
    val av by animateColorAsState(p.average, tween(1500), label = "av")
    var t by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Unit) { val start = System.nanoTime(); while (true) { t = (System.nanoTime() - start) / 1e9f; delay(42) } }
    Canvas(modifier.fillMaxSize()) {
        val dx = sin(t * 0.25f) * 0.06f * size.width
        val dy = cos(t * 0.2f) * 0.06f * size.height
        drawRect(av)
        val rad = size.maxDimension * 0.75f
        fun glow(c: Color, at: Offset) = drawCircle(Brush.radialGradient(listOf(c, c.copy(alpha = 0f)), at, rad), rad, at)
        glow(tl, Offset(0f + dx, 0f + dy))
        glow(tr, Offset(size.width - dx, 0f + dx))
        glow(bl, Offset(0f + dy, size.height))
        glow(br, Offset(size.width, size.height - dy))
        drawRect(Brush.radialGradient(listOf(Color.Black.copy(alpha = 0.85f), Color.Transparent),
            Offset(size.width / 2 - dy, size.height), size.width * 0.6f))
        drawRect(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.1f), Color.Black.copy(alpha = 0.45f))))
    }
}

/** A cover from the party's cached art, or a soft placeholder while it's missing (CoverImage). */
@Composable
fun CoverImage(file: File?, modifier: Modifier = Modifier, shape: Shape = RoundedCornerShape(8.dp)) {
    Box(modifier.clip(shape).background(Color(0xFF2C2C2E)), contentAlignment = Alignment.Center) {
        if (file != null) {
            AsyncImage(model = file, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        } else {
            Icon(Icons.Filled.MusicNote, null, tint = Color.White.copy(alpha = 0.35f))
        }
    }
}

/**
 * iOS 26 "Liquid Glass" stand-in: a translucent fill with a hairline highlight. `tint` colours it like
 * `.glassEffect(.regular.tint(...))`; `interactive` brightens it slightly.
 */
fun Modifier.glass(shape: Shape = RoundedCornerShape(50), tint: Color? = null, strong: Boolean = false): Modifier =
    this.clip(shape)
        .background(tint?.copy(alpha = 0.85f) ?: Color.White.copy(alpha = if (strong) 0.18f else 0.10f), shape)
        .border(0.5.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.35f), Color.White.copy(alpha = 0.06f))), shape)

fun Modifier.glassCircle(tint: Color? = null) = glass(CircleShape, tint)

/** "3:05", or "-0:42" with `negative`; hours as "1:02:03". */
fun clock(seconds: Double, negative: Boolean = false): String {
    val s = seconds.coerceAtLeast(0.0).toInt()
    val text = if (s >= 3600) "%d:%02d:%02d".format(s / 3600, (s / 60) % 60, s % 60) else "%d:%02d".format(s / 60, s % 60)
    return if (negative) "-$text" else text
}
