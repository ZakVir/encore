package app.encore.android.kit

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * The Mic button state machine. Shared by the Mac (source of truth) and the iPhone.
 * Devices send the desired state, never "toggle", so two quick taps can't fight.
 * Keys are the Swift property names (no snake_case): `isOn`, `since`, `reason`, `momentName`.
 */
@Serializable
data class MicState(
    var isOn: Boolean = false,
    /** Epoch seconds; ISO 8601 on the wire. */
    @Serializable(with = IsoDateSerializer::class) var since: Double? = null,
    var reason: Reason? = null,
    /** For hold points: the moment the button will start ("Start Couple Dance"). */
    var momentName: String? = null,
) {
    @Serializable
    enum class Reason(val rawValue: String) {
        @SerialName("button") BUTTON("button"),
        @SerialName("hold_point") HOLD_POINT("hold_point"),
    }

    val buttonTitle: String
        get() {
            if (!isOn) return "Mic"
            val name = momentName
            if (reason == Reason.HOLD_POINT && name != null) return if (name.startsWith("Start ")) name else "Start $name"
            return "Resume Music"
        }
}
