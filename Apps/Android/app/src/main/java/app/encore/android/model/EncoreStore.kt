package app.encore.android.model

import android.app.Application
import android.content.Context
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.encore.android.kit.*
import app.encore.android.remote.*
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.File
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** One upcoming song and, for events with sets, the set it plays in. */
data class QueueEntry(val track: Track, val setID: String?)

enum class SetStatus { PLAYING, STARTING, UP_NEXT, DONE, LATER }

enum class MiniPhase { COUNTDOWN, UNFOLDING, MIXING }

data class PairingRequest(val macName: String, val wrongCode: Boolean)

/**
 * The Android app's state: Remote for Mac, mirroring the Mac and sending commands (the iPhone's PhoneModel in remote
 * mode). Every screen reads from here. Compose state, so screens redraw on change; `tick` moves every 100 ms so
 * clocks and progress bars move between the Mac's updates.
 */
class EncoreStore(app: Application) : AndroidViewModel(app) {
    private val prefs = app.getSharedPreferences("encore", Context.MODE_PRIVATE)
    val remote = RemoteClient(viewModelScope)
    private val discovery = MacDiscovery(app)

    /** Moves ten times a second: read it in a composable to redraw clocks and progress. */
    var tick by mutableIntStateOf(0); private set

    var connection by mutableStateOf<RemoteConnectionState>(RemoteConnectionState.Disconnected); private set
    var discoveredMacs by mutableStateOf<List<DiscoveredMac>>(emptyList()); private set
    var connectedMacName by mutableStateOf<String?>(null); private set
    var pairingRequest by mutableStateOf<PairingRequest?>(null)
    var wantsRemote by mutableStateOf(false); private set
    var nowPlayingRequested by mutableStateOf(false)
    var notice by mutableStateOf<String?>(null); private set
    var volume by mutableStateOf(1.0); private set
    private var volumeSetAt = 0L

    // The Mac's state.
    private var remoteNowID by mutableStateOf<String?>(null)
    private var remoteNextID by mutableStateOf<String?>(null)
    private var remotePosition by mutableStateOf(0.0)
    private var remotePositionAt = System.currentTimeMillis()
    private var remotePlaying by mutableStateOf(false)
    private var remoteMic by mutableStateOf(MicState(isOn = false))
    var partyName by mutableStateOf<String?>(null); private set
    var manifest by mutableStateOf<Manifest?>(null); private set
    /** Where the Mac's art and lyrics are cached (paths in the manifest are relative to it). */
    val partyFolder: File = File(app.cacheDir, "RemoteParty.encore")
    /** Bumped as art and lyrics arrive, so pictures redraw. */
    var artRevision by mutableIntStateOf(0); private set
    private data class RemoteTransition(val id: String, val bar: Int, val total: Int, val started: Boolean)
    private var remoteTransition by mutableStateOf<RemoteTransition?>(null)
    var remoteSkipPlan by mutableStateOf<SkipPlan?>(null); private set
    private var remoteSetPlan by mutableStateOf<List<SetSummary>>(emptyList())
    private var remoteSetState by mutableStateOf(SetState())

    private val deviceName: String = Build.MODEL ?: "Android"

    init {
        viewModelScope.launch { discovery.macs.collect { macs ->
            discoveredMacs = macs
            if (wantsRemote && connection != RemoteConnectionState.Connected && connectedMacName == null) preferredMac(macs)?.let { connect(it) }
        } }
        viewModelScope.launch { remote.messages.collect { handle(it) } }
        viewModelScope.launch { remote.state.collect { connection = it } }
        viewModelScope.launch {
            while (isActive) {
                followAttempt()
                if (connection == RemoteConnectionState.Connected) remote.sendPing()
                delay(1000)
            }
        }
        viewModelScope.launch { while (isActive) { tick++; delay(100) } }
        // Last used as a remote: go straight back to that Mac.
        if (prefs.getBoolean("remote.wanted", true)) chooseRemote()
    }

    // MARK: Pairing codes (kept per Mac in this app's private storage)

    private var savedCode: String
        get() = prefs.getString("pairing-code", "") ?: ""
        set(v) { prefs.edit().putString("pairing-code", v).apply() }
    private fun codeFor(mac: String) = prefs.getString("pairing-code.$mac", null)
    private var lastMacName: String?
        get() = prefs.getString("remote.lastMacName", null)
        set(v) { prefs.edit().putString("remote.lastMacName", v).apply() }
    var lastMacHost: String
        get() = prefs.getString("remote.lastHost", "") ?: ""
        set(v) { prefs.edit().putString("remote.lastHost", v).apply() }

    private fun codes(mac: String): List<String> =
        listOfNotNull(codeFor(mac), savedCode, codeFor(lastMacHost)).filter { it.isNotEmpty() }.distinct()

    private data class Attempt(val macName: String, val mac: DiscoveredMac?, val host: String?, val codes: List<String>, val typed: Boolean)
    private var attempt: Attempt? = null
    private var unanswered = 0

    fun pair(macName: String, code: String) {
        pairingRequest = null
        val mac = discoveredMacs.firstOrNull { it.name == macName }
        begin(Attempt(macName, mac, if (mac == null) macName else null, listOf(code), true))
    }

    private fun begin(new: Attempt) {
        wantsRemote = true
        prefs.edit().putBoolean("remote.wanted", true).apply()
        val code = new.codes.firstOrNull()
        if (code == null) {
            wantsRemote = false
            pairingRequest = PairingRequest(new.macName, new.typed)
            return
        }
        attempt = new
        unanswered = 0
        connectedMacName = new.macName
        if (new.mac != null) {
            lastMacName = new.macName
            remote.connect(new.mac.host, new.mac.port, deviceName, code)
        } else if (new.host != null) {
            lastMacName = null
            lastMacHost = new.host
            val parts = new.host.split(":")
            remote.connect(parts[0], parts.getOrNull(1)?.toIntOrNull() ?: RemoteProtocolConstants.PREFERRED_PORT, deviceName, code)
        }
    }

    /** Once a second: keep a code that worked; move on from one that didn't; ask when none is left. */
    private fun followAttempt() {
        val current = attempt ?: return
        if (connection == RemoteConnectionState.Connected) {
            prefs.edit().putString("pairing-code.${current.macName}", current.codes[0]).apply()
            if (savedCode != current.codes[0]) savedCode = current.codes[0]
            attempt = null
            pairingRequest = null
            return
        }
        if (connection is RemoteConnectionState.Reconnecting) unanswered++
        val proven = codeFor(current.macName) == current.codes[0] && current.codes.size == 1
        if (!(remote.pairingRejected || unanswered >= (if (proven) 8 else 3))) return
        val rest = current.codes.drop(1)
        if (rest.isEmpty()) {
            attempt = null
            remote.disconnect()
            connectedMacName = null
            wantsRemote = false
            pairingRequest = PairingRequest(current.macName, true)
        } else {
            begin(current.copy(codes = rest))
        }
    }

    private fun preferredMac(macs: List<DiscoveredMac>): DiscoveredMac? {
        lastMacName?.let { name -> return macs.firstOrNull { it.name == name } }
        return macs.singleOrNull()
    }

    fun connect(mac: DiscoveredMac) = begin(Attempt(mac.name, mac, null, codes(mac.name), false))

    /** The manual fallback: "Connect by IP". */
    fun connect(host: String) = begin(Attempt(host, null, host, codes(host), false))

    fun chooseRemote() {
        wantsRemote = true
        discovery.start()
        prefs.edit().putBoolean("remote.wanted", true).apply()
        val mac = preferredMac(discoveredMacs)
        if (mac != null) connect(mac) else if (lastMacName == null && lastMacHost.isNotEmpty()) connect(lastMacHost)
    }

    /** Opening the app or coming back to it: rejoin the Mac used last, without a tap. */
    fun appBecameActive() {
        discovery.start()
        if (!prefs.getBoolean("remote.wanted", true) || connection == RemoteConnectionState.Connected || pairingRequest != null) return
        if (connectedMacName == null) chooseRemote() else remote.retryNow()
    }

    fun appWentToBackground() = discovery.stop()

    fun disconnect() {
        attempt = null
        wantsRemote = false
        prefs.edit().putBoolean("remote.wanted", false).apply()
        remote.disconnect()
        remoteSkipPlan = null
        connectedMacName = null
        manifest = null
        remoteSetPlan = emptyList()
        remoteSetState = SetState()
    }

    // MARK: Now playing

    val nowTrack: Track? get() = remoteNowID?.let { manifest?.displayTrack(it) }
    val nextTrack: Track? get() = remoteNextID?.let { manifest?.displayTrack(it) }

    val position: Double
        get() {
            tick
            return remotePosition + if (remotePlaying) (System.currentTimeMillis() - remotePositionAt) / 1000.0 else 0.0
        }

    val isPlaying: Boolean get() = remotePlaying
    val mic: MicState get() = remoteMic
    val micSeconds: Double get() { tick; return mic.since?.let { System.currentTimeMillis() / 1000.0 - it } ?: 0.0 }

    private val nowPlaylistEntry: BlockEntry?
        get() {
            val m = manifest ?: return null
            val now = nowTrack ?: return null
            val set = m.setIDForTrack(now.id)?.let { m.set(it) } ?: return null
            if (!set.isPlaylist) return null
            return set.timeline.flatMap { it.entries }.firstOrNull { it.trackID == now.id }
        }

    val nowIsPlaylist: Boolean get() = nowPlaylistEntry != null

    val nowDuration: Double
        get() {
            val now = nowTrack ?: return 0.0
            val entry = nowPlaylistEntry ?: return now.duration
            val from = entry.playFrom ?: 0.0
            val to = min(entry.playTo ?: now.duration, now.duration)
            return max(0.0, to - from - entry.keptCuts(from, to).sumOf { it.length })
        }

    val nowElapsed: Double
        get() {
            val now = nowTrack
            val entry = nowPlaylistEntry
            if (now == null || entry == null) return position
            val from = entry.playFrom ?: 0.0
            val to = min(entry.playTo ?: now.duration, now.duration)
            val p = min(max(position, from), to)
            val removed = entry.keptCuts(from, to).sumOf { max(0.0, min(p, it.to) - it.from) }
            return min(max(0.0, p - from - removed), nowDuration)
        }

    /** Styles the next transition can switch to right now. */
    val transitionOptions: List<Technique>
        get() = if (nowIsPlaylist || mixProgress != null || upcomingTransition == null) emptyList() else LIVE_TECHNIQUES

    fun changeTransition(technique: Technique) {
        remote.send(ClientCommand.ChangeTransition(technique))
        showNotice("Next transition: ${technique.displayName}")
    }

    fun previousTrack() = remote.send(ClientCommand.Previous)

    fun seekToTrack(time: Double) {
        remote.send(ClientCommand.Seek(time)); remotePosition = time; remotePositionAt = System.currentTimeMillis()
    }

    fun seekToElapsed(elapsed: Double) {
        val now = nowTrack ?: return
        var pos = elapsed
        nowPlaylistEntry?.let { entry ->
            val from = entry.playFrom ?: 0.0
            val to = min(entry.playTo ?: now.duration, now.duration)
            pos = from + elapsed
            for (cut in entry.keptCuts(from, to)) if (pos >= cut.from) pos += cut.length
        }
        seekToTrack(pos)
    }

    data class Upcoming(val style: String, val secondsUntil: Double)

    val upcomingTransition: Upcoming?
        get() {
            if (nowPlaylistEntry != null) {
                if (nextTrack == null) return null
                return Upcoming("Next Song", max(0.0, nowDuration - nowElapsed))
            }
            val m = manifest ?: return null
            val now = nowTrack ?: return null
            val next = nextTrack ?: return null
            val t = m.transitions.firstOrNull { it.from == now.id && it.to == next.id } ?: return null
            val out = now.time(ofBar = t.outBar) ?: return Upcoming(t.technique.displayName, 0.0)
            return Upcoming(t.technique.displayName, max(0.0, out - position))
        }

    data class MixProgress(val barPosition: Double, val totalBars: Int)

    val mixProgress: MixProgress?
        get() = remoteTransition?.takeIf { it.started }?.let { MixProgress(it.bar.toDouble(), it.total) }

    val miniPlayerPhase: MiniPhase?
        get() {
            if (mixProgress != null) return MiniPhase.MIXING
            val s = upcomingTransition?.secondsUntil ?: return null
            if (!isPlaying) return null
            return when { s <= 15 -> MiniPhase.UNFOLDING; s <= 60 -> MiniPhase.COUNTDOWN; else -> null }
        }

    val mixSecondsRemaining: Int
        get() {
            val p = mixProgress ?: return 0
            val bpm = nowTrack?.bpm ?: return 0
            return ((p.totalBars - p.barPosition) * 4 * 60 / bpm).roundToInt()
        }

    val incomingPosition: Double
        get() {
            val p = mixProgress ?: return 0.0
            val bpm = nowTrack?.bpm ?: return 0.0
            return p.barPosition * 4 * 60 / bpm
        }

    val beatFraction: Double
        get() {
            val t = nowTrack ?: return 0.0
            if (t.bpm <= 0) return 0.0
            val beats = position * t.bpm / 60
            return beats - floor(beats)
        }

    /** A cached file of the Mac's party (art, lyrics), or null until it arrives. */
    fun partyFile(path: String?): File? {
        artRevision
        if (path == null || path.contains("..")) return null
        return File(partyFolder, path).takeIf { it.exists() }
    }

    fun artFile(track: Track?): File? = partyFile(track?.art)

    // MARK: Queue

    private var nightCache: Pair<Manifest, List<MixSchedule.Item>>? = null
    private fun nightOrder(m: Manifest): List<MixSchedule.Item> {
        nightCache?.let { if (it.first === m) return it.second }
        return MixSchedule.nightOrder(m).also { nightCache = m to it }
    }

    private fun nowIndex(items: List<MixSchedule.Item>, id: String): Int? {
        fun matches(i: MixSchedule.Item) = (i.momentID ?: i.trackID) == id || i.trackID == id
        val inSet = items.indexOfFirst { matches(it) && it.setID == currentSetID }
        if (inSet >= 0) return inSet
        return items.indexOfFirst(::matches).takeIf { it >= 0 }
    }

    private fun entry(m: Manifest, item: MixSchedule.Item): QueueEntry? =
        m.displayTrack(item.momentID ?: item.trackID)?.let { QueueEntry(it, if (m.hasSets) item.setID else null) }

    val playedQueueEntries: List<QueueEntry>
        get() {
            val m = manifest ?: return emptyList()
            val now = nowTrack ?: return emptyList()
            val items = nightOrder(m)
            val index = nowIndex(items, now.id) ?: return emptyList()
            return items.subList(0, index).mapNotNull { entry(m, it) }
        }

    val upcomingQueueEntries: List<QueueEntry>
        get() {
            val m = manifest ?: return emptyList()
            val items = nightOrder(m)
            val id = remoteNowID
            val index = id?.let { nowIndex(items, it) } ?: return items.mapNotNull { entry(m, it) }
            return items.subList(index + 1, items.size).mapNotNull { entry(m, it) }
        }

    val upcomingQueue: List<Track> get() = upcomingQueueEntries.map { it.track }

    fun requestNowPlaying() { nowPlayingRequested = true }

    // MARK: Notices

    private var noticeJob: Job? = null
    fun showNotice(text: String) {
        notice = text
        noticeJob?.cancel()
        noticeJob = viewModelScope.launch { delay(3500); notice = null }
    }

    // MARK: Controls

    /** Play/Pause. Pause is the announcement fade (the music fades out over 1.5 s and waits); Play fades back in. */
    fun togglePlayPause() {
        if (mic.isOn) { setMic(false); return }
        if (isPlaying) { setMic(true); return }
        remote.send(ClientCommand.Play); remotePlaying = true
    }

    fun setMic(on: Boolean) {
        remote.send(ClientCommand.Mic(on))
        remoteMic = if (on) MicState(isOn = true, since = System.currentTimeMillis() / 1000.0, reason = MicState.Reason.BUTTON) else MicState(isOn = false)
    }

    fun toggleMic() = setMic(!mic.isOn)

    fun skipPlans(target: Track): Map<SkipTiming, SkipPlan> {
        val m = manifest ?: return emptyMap()
        val now = nowTrack ?: return emptyMap()
        val planner = SkipPlanner()
        val nowIsMoment = m.tracks[now.id] == null
        val landing = MixSchedule.plannedEntry(m, target.id, currentSetID)
        return SkipTiming.entries.mapNotNull { timing ->
            var plan = runCatching { planner.plan(m, now.id, position, target.id, timing, landing) }.getOrNull()
            if (plan == null && nowIsMoment) {
                val performance = m.moment(now.id)?.kind == Moment.Kind.PERFORMANCE
                plan = runCatching { planner.plan(now, position, target, timing, outOfPerformance = performance) }.getOrNull()
            }
            plan?.let { timing to it }
        }.toMap()
    }

    fun secondsUntil(time: Double): Double {
        val m = manifest
        val now = nowTrack
        if (m == null || now == null) return max(0.0, time - position)
        val items = nightOrder(m)
        val index = nowIndex(items, now.id) ?: return max(0.0, time - position)
        return items[index].playedSeconds(position, time)
    }

    fun skip(target: Track, timing: SkipTiming) = remote.send(ClientCommand.Skip(target.id, timing))
    fun cancelSkip() = remote.send(ClientCommand.CancelSkip)

    data class PendingSkip(val name: String, val seconds: Double?)
    val pendingSkipInfo: PendingSkip?
        get() = remoteSkipPlan?.let { PendingSkip(manifest?.tracks?.get(it.toTrackID)?.title ?: it.toTrackID, null) }

    fun changeVolume(value: Double) {
        if (abs(value - volume) <= 0.004) return
        volume = value
        volumeSetAt = System.currentTimeMillis()
        remote.send(ClientCommand.SetVolume(value))
    }

    // MARK: Sets

    val setState: SetState get() = remoteSetState

    val sets: List<SetSummary>
        get() {
            if (remoteSetPlan.isNotEmpty()) return remoteSetPlan
            val m = manifest ?: return emptyList()
            return m.orderedSets.map { s ->
                SetSummary(s.id, s.name, s.kind.rawValue, s.startDescription(m.previousSet(s.id)), s.levelDB)
            }
        }

    val hasSets: Boolean get() = sets.size > 1

    val currentSetID: String?
        get() = setState.currentSetID ?: remoteNowID?.let { manifest?.setIDForTrack(it) } ?: manifest?.startSet?.id

    val currentSet: SetSummary? get() = currentSetID?.let { id -> sets.firstOrNull { it.id == id } }
    val pendingSetID: String? get() = setState.pendingSetID
    val pendingStartsIn: Double? get() = setState.pendingStartsIn
    val holdingForSetID: String? get() = setState.holdingForSetID
    val scheduledSetID: String? get() = setState.scheduledSetID
    val scheduledIn: Double? get() = setState.scheduledIn

    val nextSetID: String?
        get() {
            holdingForSetID?.let { return it }
            val current = currentSetID ?: return null
            manifest?.nextSet(current)?.let { return it.id }
            if (manifest != null) return null
            val index = sets.indexOfFirst { it.id == current }
            return if (index >= 0 && index + 1 < sets.size) sets[index + 1].id else null
        }

    fun setName(id: String): String? = sets.firstOrNull { it.id == id }?.name

    fun setStatus(id: String): SetStatus {
        holdingForSetID?.let { held ->
            if (id == held) return SetStatus.UP_NEXT
            if (id == currentSetID) return SetStatus.DONE
        }
        if (id == pendingSetID) return SetStatus.STARTING
        if (id == currentSetID) return SetStatus.PLAYING
        if (id == scheduledSetID || id == nextSetID) return SetStatus.UP_NEXT
        val current = sets.indexOfFirst { it.id == currentSetID }
        val index = sets.indexOfFirst { it.id == id }
        if (current >= 0 && index in 0 until current) return SetStatus.DONE
        return SetStatus.LATER
    }

    fun setArtFile(id: String): File? {
        val m = manifest ?: return null
        val set = m.set(id) ?: return null
        set.art?.let { return partyFile(it) }
        return set.firstTrackID?.let { m.tracks[it]?.art }?.let { partyFile(it) }
    }

    val setNotice: String?
        get() {
            if (!hasSets) return null
            pendingSetID?.let { id -> setName(id)?.let { name ->
                val s = pendingStartsIn
                return if (s != null && s >= 1) "Going to $name in ${ManifestSummary.clock(s)}" else "Going to $name…"
            } }
            val id = scheduledSetID ?: return null
            val name = setName(id) ?: return null
            val s = scheduledIn ?: return null
            return if (s > 0) "$name starts in ${ManifestSummary.clock(s)}" else null
        }

    fun goToSet(id: String, timing: SkipTiming = SkipTiming.NEXT_BAR) {
        remote.send(ClientCommand.GoToSet(id, timing))
        if (id == holdingForSetID) remoteMic = MicState(isOn = false)
    }

    fun cancelSetChange() = remote.send(ClientCommand.CancelSetChange)

    fun goToNextSet() { nextSetID?.let { goToSet(it, SkipTiming.NEXT_BAR) } }

    // MARK: Messages from the Mac

    private var extrasJob: Job? = null
    private var manifestFallback: Job? = null

    /** Album art and lyrics from the Mac (small files only, never audio). */
    private fun fetchRemoteExtras(m: Manifest) {
        extrasJob?.cancel()
        val paths = (m.tracks.values.flatMap { listOfNotNull(it.art, it.lyrics) } + m.sets.mapNotNull { it.art }).toSortedSet()
        extrasJob = viewModelScope.launch {
            var fetched = 0
            for (path in paths) {
                if (!isActive) return@launch
                if (path.contains("..")) continue
                val dest = File(partyFolder, path)
                if (dest.exists()) continue
                val data = runCatching { remote.fetchFile(path) }.getOrNull() ?: continue
                if (data.isEmpty()) continue
                dest.parentFile?.mkdirs()
                val tmp = File(dest.path + ".part")
                tmp.writeBytes(data); tmp.renameTo(dest)
                fetched++
                if (fetched % 4 == 0) artRevision++
            }
            artRevision++
        }
    }

    private fun handle(message: ServerMessage) {
        when (message) {
            is ServerMessage.State -> {
                if (System.currentTimeMillis() - volumeSetAt > 1000 && abs(message.volume - volume) > 0.004) volume = message.volume
                if (message.nowTrackID != remoteNowID) remoteTransition = null
                remoteNowID = message.nowTrackID
                remoteNextID = message.nextTrackID
                remotePosition = message.position
                remotePositionAt = System.currentTimeMillis()
                remotePlaying = message.isPlaying
            }
            is ServerMessage.Mic -> remoteMic = message.state
            is ServerMessage.ManifestChanged -> {
                partyName = message.partyName
                // The Mac normally sends the party right after this. If it doesn't (it skips it when it can't encode
                // its copy), read the party's own manifest.json over the same file channel the covers use.
                manifestFallback?.cancel()
                manifestFallback = viewModelScope.launch {
                    delay(2500)
                    if (manifest?.event?.name == message.partyName) return@launch
                    val bytes = runCatching { remote.fetchFile("manifest.json", 16_000_000) }
                        .onFailure { android.util.Log.w("EncoreRemote", "manifest.json fetch failed", it) }.getOrNull() ?: return@launch
                    android.util.Log.i("EncoreRemote", "fetched manifest.json (${bytes.size} bytes)")
                    handle(ServerMessage.PartyManifest(message.partyName, bytes))
                }
            }
            is ServerMessage.PartyManifest -> {
                partyName = message.partyName
                val m = runCatching { EncoreJson.decodeFromString(Manifest.serializer(), message.json.toString(Charsets.UTF_8)) }
                    .let { r -> r }
                    .onFailure { android.util.Log.w("EncoreRemote", "couldn't read the party", it) }.getOrNull() ?: return
                android.util.Log.i("EncoreRemote", "party ${message.partyName}: ${m.tracks.size} songs")
                partyFolder.mkdirs()
                File(partyFolder, "manifest.json").writeBytes(message.json)
                manifest = m
                fetchRemoteExtras(m)
            }
            is ServerMessage.SetPlan -> remoteSetPlan = message.sets
            is ServerMessage.SetStateMsg -> remoteSetState = message.state
            is ServerMessage.Transition -> remoteTransition = when (message.kind) {
                ServerMessage.Transition.Kind.UPCOMING -> RemoteTransition(message.transitionID, message.bar, message.totalBars, false)
                ServerMessage.Transition.Kind.STARTED, ServerMessage.Transition.Kind.BAR ->
                    RemoteTransition(message.transitionID, message.bar, message.totalBars, true)
                ServerMessage.Transition.Kind.FINISHED -> null
            }
            is ServerMessage.SkipPlanMsg -> remoteSkipPlan = message.plan
            is ServerMessage.SkipFinished -> remoteSkipPlan = null
            is ServerMessage.PairingResult -> if (!message.accepted) connection = RemoteConnectionState.Failed(message.reason ?: "The Mac didn’t accept the pairing code.")
            else -> {}
        }
    }

    override fun onCleared() { discovery.stop(); remote.disconnect() }

    companion object {
        /** The styles the Mac can switch the next transition to (PlaybackEngine.liveTechniques). */
        val LIVE_TECHNIQUES = listOf(Technique.BLEND, Technique.QUICK_BLEND, Technique.ECHO_OUT, Technique.FILTER_SWEEP,
            Technique.ACAPELLA_TEASE, Technique.VOCAL_DROP, Technique.BRIDGE_EDIT, Technique.FADE, Technique.CUT, Technique.BACKSPIN, Technique.BRAKE)
    }
}
