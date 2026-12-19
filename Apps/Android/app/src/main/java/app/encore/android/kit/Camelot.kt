package app.encore.android.kit

import kotlin.math.abs

/** A Camelot wheel position, e.g. `8A` (A minor) or `8B` (C major). */
class Camelot(number: Int, val isMajor: Boolean) {
    /** 1..12 (the constructor wraps any number onto the wheel). */
    val number: Int = ((number - 1) % 12 + 12) % 12 + 1

    /** Same key, +-1 on the wheel (same mode), or the relative major/minor. */
    fun isCompatible(other: Camelot): Boolean {
        if (this == other) return true
        if (number == other.number) return true // relative major/minor
        if (isMajor != other.isMajor) return false
        val diff = abs(number - other.number)
        return diff == 1 || diff == 11
    }

    override fun equals(other: Any?): Boolean = other is Camelot && other.number == number && other.isMajor == isMajor
    override fun hashCode(): Int = number * 2 + if (isMajor) 1 else 0
    override fun toString(): String = "$number${if (isMajor) "B" else "A"}"

    companion object {
        /** Swift's failable `Camelot("8A")`: null if the code isn't 1...12 plus A or B. */
        fun parse(code: String): Camelot? {
            val trimmed = code.trim().uppercase()
            val letter = trimmed.lastOrNull() ?: return null
            if (letter != 'A' && letter != 'B') return null
            val number = trimmed.dropLast(1).toIntOrNull() ?: return null
            if (number !in 1..12) return null
            return Camelot(number, letter == 'B')
        }
    }
}
