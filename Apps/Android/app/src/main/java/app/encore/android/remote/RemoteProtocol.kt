package app.encore.android.remote

import app.encore.android.kit.EncoreJson
import app.encore.android.kit.MicState
import app.encore.android.kit.SkipPlan
import app.encore.android.kit.SkipTiming
import app.encore.android.kit.Technique
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import java.time.Instant
import java.util.Base64

/** Same wire format as EncoreKit's RemoteProtocol.swift (Swift Codable enums with associated values). */
object RemoteProtocolConstants {
    const val PROTOCOL_VERSION = 1
    const val SERVICE_TYPE = "_encore._tcp"
    const val MAX_FRAME_SIZE = 4 * 1024 * 1024
    const val SYNC_CHUNK_SIZE = 512 * 1024
    /** The Mac listens here when it can, so "Connect by IP" works without Bonjour. */
    const val PREFERRED_PORT = 52_100
}

@Serializable
data class SyncFile(val path: String, val size: Long, val sha256: String)

@Serializable
data class SetState(
    val currentSetID: String? = null,
    val pendingSetID: String? = null,
    val pendingStartsIn: Double? = null,
    val holdingForSetID: String? = null,
    val scheduledSetID: String? = null,
    val scheduledIn: Double? = null,
)

@Serializable
data class SetSummary(
    val id: String,
    val name: String,
    val kind: String,
    val startDescription: String,
    @SerialName("levelDB") val levelDB: Double,
) {
    /** "Background", "Group Dance"… */
    val kindName: String
        get() = kind.split('_').joinToString(" ") { w -> w.replaceFirstChar { it.uppercase() } }
}

/** Messages from the Mac. */
sealed interface ServerMessage {
    data class State(val nowTrackID: String?, val nextTrackID: String?, val position: Double, val bpm: Double, val bar: Int,
                     val isPlaying: Boolean, val volume: Double, val sentAt: Double) : ServerMessage
    data class Transition(val kind: Kind, val transitionID: String, val bar: Int, val totalBars: Int) : ServerMessage {
        enum class Kind { UPCOMING, STARTED, BAR, FINISHED }
    }
    data class MomentUpcoming(val momentID: String, val name: String, val startsIn: Double) : ServerMessage
    data class MomentStarted(val momentID: String, val name: String) : ServerMessage
    data class MomentFinished(val momentID: String, val name: String) : ServerMessage
    data class Mic(val state: MicState) : ServerMessage
    data class SkipPlanMsg(val plan: SkipPlan) : ServerMessage
    data class SkipStarted(val targetTrackID: String) : ServerMessage
    data class SkipFinished(val targetTrackID: String) : ServerMessage
    data class ManifestChanged(val partyName: String) : ServerMessage
    data class PartyManifest(val partyName: String, val json: ByteArray) : ServerMessage
    data class Pong(val t0: Double, val t1: Double, val t2: Double) : ServerMessage
    data class PairingResult(val accepted: Boolean, val reason: String?) : ServerMessage
    data class SyncManifest(val partyName: String, val files: List<SyncFile>) : ServerMessage
    data class FileChunk(val path: String, val offset: Long, val data: ByteArray, val isLast: Boolean) : ServerMessage
    data class SetStateMsg(val state: SetState) : ServerMessage
    data class SetPlan(val sets: List<SetSummary>) : ServerMessage
    data class Unknown(val name: String) : ServerMessage
}

/** Commands to the Mac. */
sealed interface ClientCommand {
    data class Hello(val deviceName: String, val pairingCode: String?) : ClientCommand
    data object Play : ClientCommand
    data object Pause : ClientCommand
    data class Mic(val on: Boolean) : ClientCommand
    data class Skip(val to: String, val timing: SkipTiming) : ClientCommand
    data object CancelSkip : ClientCommand
    data class SetVolume(val volume: Double) : ClientCommand
    data class Seek(val seconds: Double) : ClientCommand
    data object Previous : ClientCommand
    data class ChangeTransition(val technique: Technique) : ClientCommand
    data class Ping(val t0: Double) : ClientCommand
    data class RequestSync(val partyName: String?, val haveFiles: Map<String, Long>) : ClientCommand
    data class RequestChunk(val path: String, val offset: Long, val length: Int) : ClientCommand
    data class GoToSet(val id: String, val timing: SkipTiming) : ClientCommand
    data object CancelSetChange : ClientCommand
}

object RemoteCodec {
    private val json = EncoreJson

    private fun parseIso(s: String): Double = Instant.parse(s).toEpochMilli() / 1000.0

    private inline fun <reified T> enc(value: T): JsonElement = json.encodeToJsonElement(value)
    private fun timing(t: SkipTiming): JsonElement = enc(t)

    /** `{"payload":{...},"version":1}` as UTF-8 bytes. */
    fun encode(command: ClientCommand): ByteArray {
        val payload: JsonObject = when (command) {
            is ClientCommand.Hello -> wrap("hello", buildJsonObject {
                put("deviceName", command.deviceName); command.pairingCode?.let { put("pairingCode", it) }
            })
            ClientCommand.Play -> wrap("play", JsonObject(emptyMap()))
            ClientCommand.Pause -> wrap("pause", JsonObject(emptyMap()))
            is ClientCommand.Mic -> wrap("mic", buildJsonObject { put("on", command.on) })
            is ClientCommand.Skip -> wrap("skip", buildJsonObject { put("to", command.to); put("timing", timing(command.timing)) })
            ClientCommand.CancelSkip -> wrap("cancelSkip", JsonObject(emptyMap()))
            is ClientCommand.SetVolume -> wrap("setVolume", buildJsonObject { put("_0", command.volume) })
            is ClientCommand.Seek -> wrap("seek", buildJsonObject { put("_0", command.seconds) })
            ClientCommand.Previous -> wrap("previous", JsonObject(emptyMap()))
            is ClientCommand.ChangeTransition -> wrap("changeTransition", buildJsonObject { put("_0", enc(command.technique)) })
            is ClientCommand.Ping -> wrap("ping", buildJsonObject { put("t0", command.t0) })
            is ClientCommand.RequestSync -> wrap("requestSync", buildJsonObject {
                command.partyName?.let { put("partyName", it) }
                put("haveFiles", JsonObject(command.haveFiles.mapValues { JsonPrimitive(it.value) }))
            })
            is ClientCommand.RequestChunk -> wrap("requestChunk", buildJsonObject {
                put("path", command.path); put("offset", command.offset); put("length", command.length)
            })
            is ClientCommand.GoToSet -> wrap("goToSet", buildJsonObject { put("id", command.id); put("timing", timing(command.timing)) })
            ClientCommand.CancelSetChange -> wrap("cancelSetChange", JsonObject(emptyMap()))
        }
        val envelope = buildJsonObject { put("payload", payload); put("version", RemoteProtocolConstants.PROTOCOL_VERSION) }
        return json.encodeToString(JsonObject.serializer(), envelope).toByteArray(Charsets.UTF_8)
    }

    private fun wrap(name: String, body: JsonObject) = JsonObject(mapOf(name to body))

    fun decode(frame: ByteArray): ServerMessage {
        val root = json.parseToJsonElement(frame.toString(Charsets.UTF_8)).jsonObject
        val payload = root["payload"]!!.jsonObject
        val (name, bodyEl) = payload.entries.first()
        val b = bodyEl.jsonObject
        fun s(k: String) = b[k]?.jsonPrimitive?.contentOrNull
        fun d(k: String) = b[k]!!.jsonPrimitive.double
        fun i(k: String) = b[k]!!.jsonPrimitive.int
        fun bool(k: String) = b[k]!!.jsonPrimitive.boolean
        fun bytes(k: String) = Base64.getDecoder().decode(b[k]!!.jsonPrimitive.content)
        fun transition(kind: ServerMessage.Transition.Kind) =
            ServerMessage.Transition(kind, s("transitionID")!!, i("bar"), i("totalBars"))
        return when (name) {
            "state" -> ServerMessage.State(s("nowTrackID"), s("nextTrackID"), d("position"), d("bpm"), i("bar"),
                bool("isPlaying"), d("volume"), parseIso(s("sentAt")!!))
            "transitionUpcoming" -> transition(ServerMessage.Transition.Kind.UPCOMING)
            "transitionStarted" -> transition(ServerMessage.Transition.Kind.STARTED)
            "transitionBar" -> transition(ServerMessage.Transition.Kind.BAR)
            "transitionFinished" -> transition(ServerMessage.Transition.Kind.FINISHED)
            "momentUpcoming" -> ServerMessage.MomentUpcoming(s("momentID")!!, s("name")!!, d("startsIn"))
            "momentStarted" -> ServerMessage.MomentStarted(s("momentID")!!, s("name")!!)
            "momentFinished" -> ServerMessage.MomentFinished(s("momentID")!!, s("name")!!)
            "mic" -> ServerMessage.Mic(json.decodeFromJsonElement(MicState.serializer(), b["_0"]!!))
            "skipPlan" -> ServerMessage.SkipPlanMsg(json.decodeFromJsonElement(SkipPlan.serializer(), b["_0"]!!))
            "skipStarted" -> ServerMessage.SkipStarted(s("targetTrackID")!!)
            "skipFinished" -> ServerMessage.SkipFinished(s("targetTrackID")!!)
            "manifestChanged" -> ServerMessage.ManifestChanged(s("partyName")!!)
            "partyManifest" -> ServerMessage.PartyManifest(s("partyName")!!, bytes("json"))
            "pong" -> ServerMessage.Pong(d("t0"), d("t1"), d("t2"))
            "pairingResult" -> ServerMessage.PairingResult(bool("accepted"), s("reason"))
            "syncManifest" -> ServerMessage.SyncManifest(s("partyName")!!,
                json.decodeFromJsonElement(kotlinx.serialization.builtins.ListSerializer(SyncFile.serializer()), b["files"]!!))
            "fileChunk" -> ServerMessage.FileChunk(s("path")!!, b["offset"]!!.jsonPrimitive.long, bytes("data"), bool("isLast"))
            "setState" -> ServerMessage.SetStateMsg(json.decodeFromJsonElement(SetState.serializer(), b["_0"]!!))
            "setPlan" -> ServerMessage.SetPlan(
                json.decodeFromJsonElement(kotlinx.serialization.builtins.ListSerializer(SetSummary.serializer()), b["_0"]!!))
            else -> ServerMessage.Unknown(name)
        }
    }
}

/** 4-byte big-endian length + UTF-8 JSON. */
class FrameDecoder {
    private var buffer = ByteArray(0)

    fun append(chunk: ByteArray, count: Int = chunk.size): List<ByteArray> {
        buffer += chunk.copyOf(count)
        val frames = mutableListOf<ByteArray>()
        while (buffer.size >= 4) {
            val length = ((buffer[0].toInt() and 0xff) shl 24) or ((buffer[1].toInt() and 0xff) shl 16) or
                ((buffer[2].toInt() and 0xff) shl 8) or (buffer[3].toInt() and 0xff)
            require(length in 1..RemoteProtocolConstants.MAX_FRAME_SIZE) { "Bad frame length $length" }
            if (buffer.size < 4 + length) break
            frames += buffer.copyOfRange(4, 4 + length)
            buffer = buffer.copyOfRange(4 + length, buffer.size)
        }
        return frames
    }

    companion object {
        fun frame(payload: ByteArray): ByteArray {
            val n = payload.size
            return byteArrayOf((n ushr 24).toByte(), (n ushr 16).toByte(), (n ushr 8).toByte(), n.toByte()) + payload
        }
    }
}
