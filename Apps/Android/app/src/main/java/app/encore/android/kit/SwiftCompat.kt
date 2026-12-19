package app.encore.android.kit

import java.util.Locale
import kotlin.math.floor

/** Swift's `Double.rounded()`: halves round away from zero (Kotlin's `round` is half-even). */
internal fun swiftRound(x: Double): Double = if (x < 0) -floor(-x + 0.5) else floor(x + 0.5)

/** `String(format:)` with a fixed locale, so digits stay ASCII. */
internal fun fmt(format: String, vararg args: Any?): String = String.format(Locale.ROOT, format, *args)

/** Swift's `capitalized`: first letter of each word upper-case, the rest lower-case. */
internal fun String.capitalizedWords(): String =
    split(" ").joinToString(" ") { word ->
        if (word.isEmpty()) word else word.substring(0, 1).uppercase(Locale.ROOT) + word.substring(1).lowercase(Locale.ROOT)
    }
