package app.encore.android.kit

import java.time.Instant
import java.time.OffsetDateTime
import kotlin.math.floor
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json

/**
 * The one Json instance for the manifest and the remote messages.
 * `encodeDefaults = true` matters: Swift always writes every non-optional key (e.g. `"isOn":false`), and
 * `explicitNulls = false` matches Swift leaving nil optionals out.
 */
@OptIn(ExperimentalSerializationApi::class)
val EncoreJson: Json = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
    coerceInputValues = true
    encodeDefaults = true
}

/**
 * A Swift `Date` (`.iso8601`) as epoch seconds. Writes whole seconds ("2027-01-15T08:00:00Z", fraction dropped
 * like Swift's ISO8601DateFormatter); reads that form, fractions, and numeric offsets.
 */
object IsoDateSerializer : KSerializer<Double> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("IsoDate", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Double) {
        encoder.encodeString(format(value))
    }

    override fun deserialize(decoder: Decoder): Double = parse(decoder.decodeString())

    fun format(epochSeconds: Double): String = Instant.ofEpochSecond(floor(epochSeconds).toLong()).toString()

    fun parse(text: String): Double {
        val instant = try {
            Instant.parse(text)
        } catch (_: Exception) {
            try {
                OffsetDateTime.parse(text).toInstant()
            } catch (e: Exception) {
                throw SerializationException("Not an ISO 8601 date: $text", e)
            }
        }
        return instant.epochSecond + instant.nano / 1_000_000_000.0
    }
}
