package app.encore.android.remote

import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import android.util.Log
import java.io.IOException
import kotlin.math.min
import kotlin.math.pow

sealed interface RemoteConnectionState {
    data object Disconnected : RemoteConnectionState
    data object Connecting : RemoteConnectionState
    data object Connected : RemoteConnectionState
    data class Reconnecting(val attempt: Int) : RemoteConnectionState
    data class Failed(val reason: String) : RemoteConnectionState
}

/**
 * The phone's side of the Mac link, as EncoreKit's RemoteClient: connects, says hello, reconnects with backoff
 * (0.5 s doubling to 8 s), queues commands while offline, tells a wrong pairing code from a bad network, and fetches
 * small files (art, lyrics) over the same connection.
 */
private const val TAG = "EncoreRemote"

class RemoteClient(private val scope: CoroutineScope) {
    private val _state = MutableStateFlow<RemoteConnectionState>(RemoteConnectionState.Disconnected)
    val state: StateFlow<RemoteConnectionState> = _state
    private val _messages = MutableSharedFlow<ServerMessage>(extraBufferCapacity = 256)
    val messages: SharedFlow<ServerMessage> = _messages

    @Volatile var pairingRejected = false; private set
    @Volatile var clockOffsetSeconds = 0.0; private set

    private var target: Pair<String, Int>? = null
    private var deviceName = "Android"
    private var pairingCode: String? = null
    private var shouldReconnect = false
    private var attempt = 0
    private var heardFromTarget = false
    private var refusals = 0
    private var job: Job? = null
    private var channel: PskTls.Channel? = null
    private val writeLock = Mutex()
    private val queued = mutableListOf<ClientCommand>()
    private val chunkReplies = Channel<ServerMessage>(Channel.UNLIMITED)
    private val fileLock = Mutex()

    fun connect(host: String, port: Int, deviceName: String, pairingCode: String?) {
        disconnect()
        target = host to port
        this.deviceName = deviceName
        this.pairingCode = pairingCode
        heardFromTarget = false; refusals = 0; pairingRejected = false
        shouldReconnect = true; attempt = 0
        open()
    }

    fun disconnect() {
        shouldReconnect = false
        job?.cancel(); job = null
        channel?.close(); channel = null
        _state.value = RemoteConnectionState.Disconnected
    }

    /** Back in the app, or the network changed: try now instead of waiting out the backoff. */
    fun retryNow() {
        if (!shouldReconnect || _state.value == RemoteConnectionState.Connected) return
        attempt = 0
        open()
    }

    fun send(command: ClientCommand) {
        scope.launch(Dispatchers.IO) {
            val ch = channel
            if (_state.value == RemoteConnectionState.Connected && ch != null) transmit(ch, command)
            else synchronized(queued) { queued += command }
        }
    }

    fun sendPing() = send(ClientCommand.Ping(System.currentTimeMillis() / 1000.0))

    /** One small file of the Mac's open party, read in chunks. */
    suspend fun fetchFile(path: String, maxBytes: Long = 8_000_000): ByteArray = fileLock.withLock {
        var data = ByteArray(0)
        while (data.size < maxBytes) {
            while (chunkReplies.tryReceive().isSuccess) { /* drop stale replies */ }
            send(ClientCommand.RequestChunk(path, data.size.toLong(), RemoteProtocolConstants.SYNC_CHUNK_SIZE))
            val reply = withTimeout(15_000) { chunkReplies.receive() }
            if (reply !is ServerMessage.FileChunk || reply.path != path) throw IOException("Unexpected reply for $path")
            data += reply.data
            if (reply.isLast || reply.data.isEmpty()) break
        }
        data
    }

    private fun open() {
        val (host, port) = target ?: return
        job?.cancel()
        channel?.close(); channel = null
        _state.value = if (attempt == 0) RemoteConnectionState.Connecting else RemoteConnectionState.Reconnecting(attempt)
        job = scope.launch(Dispatchers.IO) {
            var heardHere = false
            var letIn = false
            try {
                val ch = PskTls.connect(host, port, pairingCode)
                channel = ch
                letIn = true
                transmit(ch, ClientCommand.Hello(deviceName, pairingCode))
                // A Mac that never answers (moved, stale record): give up after 4 s and try afresh.
                // The Mac sends its state 5 times a second: 4 s of silence means the link is dead (Wi-Fi dropped,
                // the phone slept), even when the socket hasn't noticed. Close it and reconnect.
                var lastHeard = System.currentTimeMillis()
                val watchdog = launch {
                    while (isActive) {
                        delay(1000)
                        if (System.currentTimeMillis() - lastHeard > 4000) { Log.i(TAG, "silent for 4 s, reconnecting"); ch.close(); break }
                    }
                }
                val decoder = FrameDecoder()
                val buf = ByteArray(65_536)
                while (isActive) {
                    val n = ch.input.read(buf)
                    if (n < 0) break
                    if (n == 0) continue
                    lastHeard = System.currentTimeMillis()
                    for (frame in decoder.append(buf, n)) {
                        if (!heardHere) {
                            heardHere = true; heardFromTarget = true; refusals = 0; attempt = 0
                            Log.i(TAG, "connected to $host:$port")
                            _state.value = RemoteConnectionState.Connected
                            flush(ch)
                        }
                        val message = runCatching { RemoteCodec.decode(frame) }
                            .onFailure { Log.w(TAG, "couldn't read a ${frame.size}-byte message", it) }.getOrNull() ?: continue
                        if (message !is ServerMessage.State && message !is ServerMessage.Pong && message !is ServerMessage.FileChunk) Log.i(TAG, "got ${message::class.simpleName}")
                        handle(message)
                    }
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: PskTls.TlsRefused) {
                Log.i(TAG, "TLS refused: ${e.message}")
                if (!heardFromTarget) { rejectPairing(); return@launch }
            } catch (e: Exception) {
                Log.i(TAG, "connection ended: $e")
            }
            channel = null
            // Let in, then hung up on without a word, twice: the code, not the network.
            if (letIn && !heardHere && !heardFromTarget) {
                refusals += 1
                if (refusals >= 2) { rejectPairing(); return@launch }
            }
            scheduleReconnect()
        }
    }

    private suspend fun scheduleReconnect() {
        if (!shouldReconnect) { _state.value = RemoteConnectionState.Disconnected; return }
        attempt += 1
        _state.value = RemoteConnectionState.Reconnecting(attempt)
        delay((min(8.0, 0.5 * 2.0.pow(attempt - 1)) * 1000).toLong())
        if (shouldReconnect) withContext(Dispatchers.Main) { open() }
    }

    private fun rejectPairing() {
        pairingRejected = true
        shouldReconnect = false
        synchronized(queued) { queued.clear() }
        channel?.close(); channel = null
        _state.value = RemoteConnectionState.Failed("Needs the Mac's pairing code")
    }

    private suspend fun transmit(ch: PskTls.Channel, command: ClientCommand) {
        val frame = FrameDecoder.frame(RemoteCodec.encode(command))
        writeLock.withLock {
            runCatching { ch.output.write(frame); ch.output.flush() }.onFailure { ch.close() }
        }
    }

    private suspend fun flush(ch: PskTls.Channel) {
        val pending = synchronized(queued) { queued.toList().also { queued.clear() } }
        pending.forEach { transmit(ch, it) }
    }

    private fun handle(message: ServerMessage) {
        if (message is ServerMessage.Pong) {
            val t3 = System.currentTimeMillis() / 1000.0
            clockOffsetSeconds = ((message.t1 - message.t0) + (message.t2 - t3)) / 2.0
        }
        if (message is ServerMessage.FileChunk || message is ServerMessage.SyncManifest) chunkReplies.trySend(message)
        _messages.tryEmit(message)
    }
}
