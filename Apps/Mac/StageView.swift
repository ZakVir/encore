import EncoreKit
import SwiftUI

/// The Mac app's three top-level modes, switched by the centred segmented control (⌘1, ⌘2, ⌘3).
enum MacMode: String, CaseIterable, Identifiable {
    case tonight = "Tonight"
    case nowPlaying = "Now Playing"
    case studio = "Studio"

    var id: String { rawValue }
    var shortcut: KeyEquivalent {
        switch self {
        case .tonight: "1"
        case .nowPlaying: "2"
        case .studio: "3"
        }
    }
}

/// Mix menu commands (B2.9), handled by Studio.
enum StudioRequest: Equatable {
    case checkEveryTransition
    case changeStyle(Technique)
    case toggleLock
    case swapWithNext
    case resetToOriginalPlan
}

/// Shared app state: the library and the one live engine.
@MainActor @Observable
final class AppModel {
    let library = LibraryStore()
    let engine = PlaybackEngine()
    let remote = RemoteHost()
    var stagePartyURL: URL?
    var showSkipPicker = false
    /// The Sets popover in Now Playing's toolbar (also opened by the MacSets snapshot).
    var showSetsPopover = false
    /// The three top-level modes (B2): Tonight, Now Playing, Studio.
    var mode: MacMode = .tonight
    /// Now Playing's view: Mix, Lyrics or Queue.
    var stageMode: StageMode = .mix
    /// A Mix-menu command for Studio to carry out on the selected transition (B2.9).
    var studioRequest: StudioRequest?
    /// A song waiting in the Add Song sheet (dropped on the window, or chosen with File › Add Song…).
    var addSongRequest: AddSongRequest?
    /// The main window's width, so toolbars can fold before macOS squashes them.
    var windowWidth: CGFloat = 1200
    /// A short confirmation shown at the top of the window for a few seconds.
    var toast: String?

    var stageParty: PartyItem? { library.parties.first { $0.url == stagePartyURL } }

    /// The master volume as last set on this Mac (the slider, the menu, the iPhone, the Watch). Kept in this Mac's
    /// preferences, never in the mix, so a restart (even after a crash) opens at the same level.
    static let volumeKey = "masterVolume"

    init() {
        // Before anything can play: the first sound is already at the saved level. Missing or invalid: 100%.
        let saved = UserDefaults.standard.object(forKey: Self.volumeKey) as? Double
        if let saved, saved.isFinite { engine.volume = Float(min(max(saved, 0), 1)) }
        // Screenshots set their own volume: never save those.
        guard DebugSnapshot.requested == nil else { return }
        saveVolumeOnChange()
    }

    private func saveVolumeOnChange() {
        withObservationTracking { _ = engine.volume } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                UserDefaults.standard.set(Double(min(max(self.engine.volume, 0), 1)), forKey: Self.volumeKey)
                self.saveVolumeOnChange()
            }
        }
    }

    /// Bumped when the open mix is reloaded from disk (Revert, Save As), so Studio reloads too.
    var documentRevision = 0

    /// The mix File › Save acts on: the one on stage (Studio shows the same one).
    var documentURL: URL? { stageParty?.url ?? library.parties.first?.url }
    var documentEdited: Bool { documentURL.map { Drafts.shared.isEdited($0) } ?? false }

    /// File › Save: writes the unsaved edits into the mix.
    func saveDocument() {
        guard let url = documentURL, Drafts.shared.isEdited(url) else { return }
        do {
            try Drafts.shared.save(url)
            toast = "Saved"
        } catch {
            alert("Couldn’t Save", error.localizedDescription)
        }
    }

    /// File › Revert to Saved: throws the edits away and goes back to the mix as last saved, live.
    func revertDocument() {
        guard let url = documentURL, Drafts.shared.isEdited(url) else { return }
        let confirm = NSAlert()
        confirm.messageText = "Revert to the last saved version?"
        confirm.informativeText = "Your unsaved changes to this mix will be lost."
        confirm.addButton(withTitle: "Revert")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        Drafts.shared.discard(url)
        if engine.package?.url == url, let saved = try? EncorePackage.load(from: url) { engine.update(manifest: saved.manifest) }
        documentRevision += 1
        toast = "Reverted to saved"
    }

    /// File › Save As…: writes the mix with its edits as a new `.encore` (audio included) and switches to it.
    /// The original keeps what it last saved.
    func saveDocumentAs() {
        guard let url = documentURL, let working = try? EncorePackage.loadWorking(from: url) else { return }
        let panel = NSSavePanel()
        panel.directoryURL = url.deletingLastPathComponent()
        panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + " copy.encore"
        panel.allowedContentTypes = [.init(exportedAs: EncorePackage.utiIdentifier)]
        guard panel.runModal() == .OK, var target = panel.url else { return }
        if target.pathExtension != EncorePackage.fileExtension { target.appendPathExtension(EncorePackage.fileExtension) }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: target.path) { try fm.trashItem(at: target, resultingItemURL: nil) }
            try fm.copyItem(at: url, to: target)
            try? fm.removeItem(at: target.appending(path: ".backups"))
            try EncorePackage(url: target, manifest: working.manifest).save(backupCount: 0)
            Drafts.shared.discard(url)
            Task {
                await library.rescan()
                if let party = library.parties.first(where: { $0.url.standardizedFileURL == target.standardizedFileURL }) {
                    switchStage(to: party)
                    documentRevision += 1
                }
                toast = "Saved as \(target.deletingPathExtension().lastPathComponent)"
            }
        } catch {
            alert("Couldn’t Save", error.localizedDescription)
        }
    }

    /// Before leaving a mix with unsaved edits: Save, Don't Save (discard) or Cancel. True to go ahead.
    func resolveUnsavedChanges(of url: URL?, action: String) -> Bool {
        guard let url, Drafts.shared.isEdited(url) else { return true }
        let name = library.parties.first { $0.url == url }?.name ?? url.deletingPathExtension().lastPathComponent
        let prompt = NSAlert()
        prompt.messageText = "Save changes to “\(name)” before \(action)?"
        prompt.informativeText = "If you don’t save, your changes will be lost."
        prompt.addButton(withTitle: "Save")
        prompt.addButton(withTitle: "Don’t Save")
        prompt.addButton(withTitle: "Cancel")
        switch prompt.runModal() {
        case .alertFirstButtonReturn:
            do { try Drafts.shared.save(url); return true } catch { alert("Couldn’t Save", error.localizedDescription); return false }
        case .alertSecondButtonReturn:
            Drafts.shared.discard(url)
            return true
        default:
            return false
        }
    }

    private func alert(_ title: String, _ message: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.runModal()
    }

    func openStage(_ party: PartyItem) {
        guard party.url != stagePartyURL || engine.package == nil else { return }
        guard resolveUnsavedChanges(of: stagePartyURL, action: "opening another mix") else { return }
        switchStage(to: party)
    }

    private func switchStage(to party: PartyItem) {
        guard let package = try? EncorePackage.loadWorking(from: party.url) else { return }
        stagePartyURL = party.url
        engine.load(package)
        remote.start(engine: engine)
        remote.setSyncSource(party.url)
    }

    /// The Mic button: one toggle, also used by M, the menu, the menu bar and the iPhone.
    func toggleMic() { engine.setMic(on: !engine.mic.isOn) }
}

/// Stage (B2.5): the party-night window. Mix · Lyrics · Queue, the Mic button and Emergency Skip.
struct StageView: View {
    @Environment(AppModel.self) private var model
    @State private var showRemote = false

    private var engine: PlaybackEngine { model.engine }
    private var mode: StageMode { model.stageMode }
    private var modeBinding: Binding<StageMode> { Binding { model.stageMode } set: { model.stageMode = $0 } }

    var body: some View {
        @Bindable var model = model
        Group {
            if let manifest = engine.manifest, let now = engine.currentTrack {
                content(manifest: manifest, now: now)
            } else {
                ContentUnavailableView("Open a Party", systemImage: "music.note.list",
                                       description: Text("When the AI DJ saves a .encore file to the Encore folder, it plays here."))
            }
        }
        .sheet(isPresented: $model.showSkipPicker) {
            if let manifest = engine.manifest, let now = engine.currentTrack {
                SkipPickerSheet(currentTrack: now, currentPosition: engine.trackPosition,
                                secondsUntil: { time in
                                    engine.currentItem?.playedSeconds(from: engine.trackPosition, to: time) ?? max(0, time - engine.trackPosition)
                                },
                                tracks: manifest.playOrder.compactMap { manifest.tracks[$0] },
                                planFor: { engine.planSkip(to: $0, timing: $1) },
                                onConfirm: { plan in engine.confirmSkip(plan); model.showSkipPicker = false },
                                onCancel: { model.showSkipPicker = false })
            }
        }
        .overlay(alignment: .top) { banners }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                VolumeControl(engine: engine, showsSlider: model.windowWidth >= 1280, showsNumber: model.windowWidth >= 760)
            }
            setsToolbar
            if model.windowWidth >= 1040 {
                ToolbarItem(placement: .primaryAction) { addSongButton }
                ToolbarItem(placement: .primaryAction) { benchButton }
                ToolbarItem(placement: .primaryAction) { remoteButton }
            } else {
                // Narrow window: the same buttons in one menu, instead of a squashed toolbar.
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        addSongButton
                        benchButton
                        remoteButton
                    } label: {
                        Label("More", systemImage: "ellipsis")
                    }
                    .menuIndicator(.hidden)
                    .help("Add Song, Add from Bench, iPhone Remote")
                }
            }
        }
        .sheet(isPresented: $showRemote) {
            VStack(alignment: .leading, spacing: 16) {
                RemotePairingView(remote: model.remote)
                HStack {
                    Spacer()
                    Button("Done") { showRemote = false }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.glassProminent)
                }
            }
            .padding(20)
            .frame(width: 340)
        }
        .navigationTitle(engine.manifest?.event.name ?? "Stage")
    }

    private var addSongButton: some View {
        Button("Add Song", systemImage: "plus.circle") { model.chooseSongToAdd() }
            .help("Add a song to the party (⇧⌘A)")
    }
    private var benchButton: some View {
        Button("Add from Bench", systemImage: "tray.full") { model.chooseFromBench() }
            .help("Place a song from the bench, one no set plays yet (⇧⌘B)")
            .disabled(model.engine.benchTracks.isEmpty)
    }
    private var remoteButton: some View {
        Button("iPhone Remote", systemImage: model.remote.connectedDevices.isEmpty ? "iphone" : "iphone.radiowaves.left.and.right") {
            showRemote.toggle()
        }
        .help("Connect an iPhone as a remote")
    }

    /// The Sets button (only for events with more than one set); in a wide window it carries the current set's name.
    @ToolbarContentBuilder private var setsToolbar: some ToolbarContent {
        if let manifest = engine.manifest, manifest.hasSets {
            ToolbarItem(placement: .primaryAction) {
                Button { model.showSetsPopover.toggle() } label: {
                    if model.windowWidth >= 1440, let set = engine.currentSet {
                        SetNameChip(set: set).fixedSize()
                    } else {
                        Label("Sets", systemImage: "rectangle.stack")
                    }
                }
                    .help("Move the night to another set (⇧⌘→ for the next one)")
                    .popover(isPresented: Binding { model.showSetsPopover } set: { model.showSetsPopover = $0 }, arrowEdge: .bottom) {
                        SetsPopover().environment(model)
                    }
            }
        }
    }

    /// While a set-end hold waits: the set "Start <set>" begins.
    private var holdSet: MixSet? {
        engine.holdingForSetID.flatMap { engine.manifest?.set(id: $0) }
    }

    private func startHeldSet() {
        if let id = engine.holdingForSetID { engine.goToSet(id) }
    }

    @ViewBuilder
    private func content(manifest: Manifest, now: Track) -> some View {
        switch mode {
        case .mix: mixView(manifest: manifest, now: now)
        case .queue: queueView(manifest: manifest, now: now)
        case .lyrics: lyricsView(manifest: manifest, now: now)
        }
    }

    private func mixView(manifest: Manifest, now: Track) -> some View {
        let tracks = queueSongs(manifest)
        let holdName: String? = engine.mic.isOn && engine.mic.reason == .holdPoint ? engine.mic.momentName : nil
        let onStart: (() -> Void)? = holdSet == nil ? nil : { startHeldSet() }
        return StageMixView(nowPlaying: now, upNext: engine.nextTrack, transition: transitionInfo(manifest),
                            queue: tracks, partyURL: model.stageParty?.url, upcomingMoments: moments, elapsed: engine.trackPosition,
                            mixStartFraction: mixStartFraction(now),
                            isPlaying: engine.isPlaying, isMicOn: engine.mic.isOn,
                            micSince: engine.mic.since,
                            holdMomentName: holdName,
                            holdSetName: holdSet?.name, onStartSet: onStart,
                            stageMode: modeBinding,
                            onTogglePlayPause: engine.togglePlayPause, onToggleMic: model.toggleMic,
                            onSkipTo: { model.showSkipPicker = true },
                            onSkipToTrack: { song in skip(to: song.id) },
                            onSeek: { engine.seek(toTrackPosition: $0) },
                            onPrevious: { engine.previousTrack() },
                            transitionOptions: engine.changeableTransition == nil ? [] : PlaybackEngine.liveTechniques,
                            onChooseTransition: { engine.changeUpcomingTransition(to: $0) },
                            onMoveMixStart: engine.changeableTransition == nil ? nil : { engine.moveUpcomingTransition(toTrackTime: $0) },
                            playFromFraction: (engine.currentItem?.trackFrom ?? 0) / max(now.duration, 1),
                            upNextEntry: engine.upcomingEntryTime,
                            onMoveEntry: engine.changeableTransition == nil ? nil : { engine.moveUpcomingEntry(toTrackTime: $0) },
                            moveWarning: { edge in
                                guard let t = engine.changeableTransition else { return nil }
                                return TransitionMove.warning(t, edge, outgoingTitle: manifest.tracks[t.from]?.title ?? "the playing song",
                                                              incomingTitle: manifest.tracks[t.to]?.title ?? "the next song")
                            },
                            undoLabel: engine.changeableTransition != nil && engine.transitionUndo.last?.before?.id == engine.changeableTransition?.id
                                ? engine.transitionUndo.last?.label : nil,
                            onUndo: { engine.undoTransitionEdit() },
                            onStartHere: engine.currentItem?.momentID == nil && !engine.mic.isOn ? { startHere(manifest) } : nil,
                            reviewControls: AnyView(ReviewSpeedControl(engine: engine)))
    }

    private func queueView(manifest: Manifest, now: Track) -> some View {
        let rows = queueRows(manifest)
        let onStart: (() -> Void)? = holdSet == nil ? nil : { startHeldSet() }
        let background = now.art.flatMap { model.stageParty?.url.appending(path: $0) }
        return StageQueueView(nowPlayingTitle: now.title, nowPlayingArtist: now.artist,
                              nowPlayingArtURL: artURL(now), currentTime: engine.trackPosition,
                              duration: now.duration, isPlaying: engine.isPlaying, isMicOn: engine.mic.isOn,
                              queue: rows, holdSetName: holdSet?.name, onStartSet: onStart,
                              onTogglePlay: engine.togglePlayPause, onToggleMic: model.toggleMic,
                              onOpenSkipPicker: { model.showSkipPicker = true }, onSkipTo: { skip(to: $0) }, onSeek: { engine.seek(toTrackPosition: $0) })
            .background { StageBackground(artURL: background) }
            .environment(\.colorScheme, .dark)
            .toolbar { modePicker }
    }

    private func lyricsView(manifest: Manifest, now: Track) -> some View {
        let background = now.art.flatMap { model.stageParty?.url.appending(path: $0) }
        return StageLyricsView(party: model.stageParty, track: now, position: engine.trackPosition,
                               blurProfanity: manifest.rules.lyricBlur, isPlaying: engine.isPlaying, isMicOn: engine.mic.isOn,
                               onTogglePlay: engine.togglePlayPause, onToggleMic: model.toggleMic,
                               onSkip: { model.showSkipPicker = true })
            .background { StageBackground(artURL: background) }
            .environment(\.colorScheme, .dark)
            .toolbar { modePicker }
    }

    private var modePicker: some ToolbarContent {
        ToolbarItem(placement: .automatic) {
            Picker("Stage View", selection: modeBinding) {
                ForEach(StageMode.allCases) { Label($0.rawValue, systemImage: $0.systemImage).labelStyle(.iconOnly).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    @ViewBuilder private var banners: some View {
        VStack(spacing: 8) {
            if let seconds = engine.secondsUntilSkip, let plan = engine.pendingSkip {
                HStack(spacing: 12) {
                    Label("\(plan.technique.displayName) to \(engine.manifest?.tracks[plan.toTrackID]?.title ?? "") in \(ManifestSummary.clock(seconds))",
                          systemImage: "forward.fill")
                    Button("Cancel") { engine.cancelSkip() }
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
            }
            if let error = engine.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
            }
        }
        .padding(.top, 12)
    }

    // MARK: Mapping engine → views

    /// "Start Here" with a warning first when the transition into this song has effects baked into its audio.
    private func startHere(_ manifest: Manifest) {
        if let t = engine.transitionIntoPlayingSong(),
           let warning = TransitionMove.warning(t, .entry, outgoingTitle: manifest.tracks[t.from]?.title ?? "the song before",
                                                incomingTitle: manifest.tracks[t.to]?.title ?? "this song") {
            let alert = NSAlert()
            alert.messageText = "Change where this song starts?"
            alert.informativeText = warning
            alert.addButton(withTitle: "Change Anyway")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        if let time = engine.setPlayingSongStart() {
            model.toast = "This song now starts at \(time.clockString) · Playback › Undo Start puts it back"
        } else {
            model.toast = "Couldn’t move the start here"
        }
    }

    private func skip(to id: String) {
        // A queue row id is a timeline item id, and a moment's id is not a track id: resolve to a track.
        let manifest = engine.manifest
        let trackID: String
        var setID: String?
        if let item = engine.queueItems.first(where: { $0.queueID == id }) {
            trackID = item.trackID // a queue line: that song, in that set
            setID = item.setID
        } else if manifest?.tracks[id] != nil {
            trackID = id
        } else if let item = engine.timeline.first(where: { $0.id == id }) {
            trackID = item.trackID
        } else {
            trackID = manifest?.moment(id: id)?.audio.compactMap(\.trackID).first ?? id
        }
        // A performance moment with no track behind it can't be skipped to.
        guard manifest?.tracks[trackID] != nil else { return }
        if let plan = engine.planSkip(to: trackID, timing: .nextBar, inSet: setID) { engine.confirmSkip(plan, inSet: setID) }
    }

    private func artURL(_ track: Track) -> URL? {
        track.art.flatMap { model.stageParty?.url.appending(path: $0) }
    }

    /// The Play Queue entries: the current item first, then everything still to come in timeline order.
    /// Moments are included (shown via `displayTrack`); skipped, passed and repeated items are dropped.
    private func queueEntries(_ manifest: Manifest) -> [(item: MixSchedule.Item, track: Track)] {
        engine.queueItems.compactMap { item in manifest.displayTrack(for: item.momentID ?? item.trackID).map { (item, $0) } }
    }

    private func queueSongs(_ manifest: Manifest) -> [StageMixView.QueueSong] {
        let current = engine.currentItem?.queueID, next = engine.nextItem?.queueID
        return queueEntries(manifest).map {
            .init(id: $0.item.queueID, track: $0.track, isCurrent: $0.item.queueID == current, isNext: $0.item.queueID == next)
        }
    }

    private var moments: [StageUpcomingMoment] {
        engine.upcomingMoments.map { StageUpcomingMoment(id: $0.moment.id, name: $0.moment.name, countdown: "in \(ManifestSummary.clock($0.secondsUntil))") }
    }

    private func mixStartFraction(_ now: Track) -> Double {
        guard let status = engine.transitionStatus, let current = engine.currentItem, !current.standalone else { return 1 }
        return min(1, max(0, current.trackPosition(atMixTime: status.startsAt) / now.duration))
    }

    private func transitionInfo(_ manifest: Manifest) -> StageTransitionInfo? {
        // Playlist sets don't blend: count down to the next song instead.
        if let current = engine.currentItem, current.standalone {
            guard let next = engine.nextItem, let from = manifest.tracks[current.trackID], let to = manifest.tracks[next.trackID] else { return nil }
            let left = max(0, current.end - engine.mixTime)
            return StageTransitionInfo(countdownText: ManifestSummary.clock(left.rounded(.up)), caption: "until next song", progress: 0,
                                       techniqueName: "Next Song", detailText: "Playlist: plays in order, no blend",
                                       fromKey: from.camelot, toKey: to.camelot, fromBPM: Int(from.bpm), toBPM: Int(to.bpm))
        }
        guard let status = engine.transitionStatus,
              let from = manifest.tracks[status.transition.from], let to = manifest.tracks[status.transition.to] else { return nil }
        let mixing = status.progress > 0
        let countdown = mixing ? ManifestSummary.clock(((1 - status.progress) * status.length).rounded(.up)) : ManifestSummary.clock(status.secondsUntil)
        return StageTransitionInfo(countdownText: countdown, caption: mixing ? "left in mix" : "until mix", progress: status.progress,
                                   techniqueName: status.transition.technique.displayName,
                                   detailText: "\(status.transition.lengthBars) bars, on the next phrase",
                                   fromKey: from.camelot, toKey: to.camelot, fromBPM: Int(from.bpm), toBPM: Int(to.bpm))
    }

    private func queueRows(_ manifest: Manifest) -> [StageQueueView.QueueRow] {
        let current = engine.currentItem
        return queueEntries(manifest).enumerated().map { index, entry in
            // Set headers only for events with more than one set.
            let set = manifest.hasSets ? manifest.set(id: entry.item.setID) : nil
            return StageQueueView.QueueRow(id: entry.item.queueID, index: index + 1, title: entry.track.title, artist: entry.track.artist,
                                    duration: entry.track.duration, isPlaying: entry.item.queueID == current?.queueID,
                                    isSkipped: false, transitionLabel: nil, artURL: artURL(entry.track),
                                    canSkip: manifest.tracks[entry.item.trackID] != nil && entry.item.momentID == nil,
                                    setID: set?.id, setName: set?.name,
                                    setDetail: set.map { "\($0.kind.displayName) · \(SetsUI.startText($0, manifest: manifest))" },
                                    setLoops: set?.end.mode == .loop, setIsCurrent: set?.id == engine.currentSetID)
        }
    }
}

/// Stage › Lyrics: big art and transport on the left, huge synced lyrics on the right (profanity blurred).
struct StageLyricsView: View {
    let party: PartyItem?
    let track: Track
    let position: Double
    let blurProfanity: Bool
    let isPlaying: Bool
    let isMicOn: Bool
    let onTogglePlay: () -> Void
    let onToggleMic: () -> Void
    let onSkip: () -> Void

    @State private var lyrics: LyricsFile?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
        let column = min(560, max(250, geo.size.width * 0.34))
        let tight = geo.size.height < 560
        HStack(spacing: geo.size.width < 1000 ? 24 : 48) {
            // The cover fills what the text and buttons leave, so the column always fits.
            VStack(spacing: tight ? 12 : 20) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { CoverImage(url: track.art.flatMap { party?.url.appending(path: $0) }) }
                    .frame(minWidth: 60, maxWidth: .infinity, minHeight: 60, maxHeight: column)
                    .layoutPriority(-1)
                    .clipShape(.rect(cornerRadius: 16))
                    .shadow(radius: 20, y: 10)
                VStack(spacing: 4) {
                    Text(track.title).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    Text(track.artist).font(.title3).foregroundStyle(.secondary).lineLimit(1)
                }
                GlassEffectContainer {
                    HStack(spacing: 16) {
                        Button(isMicOn ? "Resume Music" : "Mic", systemImage: "mic.fill", action: onToggleMic)
                            .buttonStyle(.glassProminent)
                            .tint(isMicOn ? .red : nil)
                        Button(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill", action: onTogglePlay)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                        Button("Skip To…", systemImage: "forward.fill", action: onSkip)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                    }
                    .controlSize(column < 330 ? .regular : .extraLarge)
                    .fixedSize()
                }
            }
            .padding(.vertical, tight ? 12 : 28)
            .frame(width: column)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        ForEach(Array((lyrics?.lines ?? []).enumerated()), id: \.offset) { index, line in
                            let isCurrent = position >= line.start && position < line.end
                            LyricLine(line: line, blur: blurProfanity)
                                .font(.system(size: min(52, max(24, geo.size.width * 0.034)), weight: .bold))
                                .foregroundStyle(isCurrent ? .primary : .tertiary)
                                .id(index)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: isCurrent)
                        }
                    }
                    .padding(.vertical, 200)
                }
                .scrollIndicators(.hidden)
                .onChange(of: currentLine) { _, line in
                    if let line { withAnimation(reduceMotion ? nil : .smooth) { proxy.scrollTo(line, anchor: .center) } }
                }
                .overlay {
                    if lyrics?.lines.isEmpty ?? true {
                        ContentUnavailableView("No Lyrics", systemImage: "quote.bubble")
                    }
                }
            }
        }
        .padding(geo.size.width < 1000 ? 20 : 48)
        }
        .task(id: track.id) { lyrics = loadLyrics() }
    }

    private var currentLine: Int? { lyrics?.lines.lastIndex { position >= $0.start } }

    private func loadLyrics() -> LyricsFile? {
        guard let path = track.lyrics, let url = party?.url.appending(path: path),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? EncoreCoding.decoder().decode(LyricsFile.self, from: data)
    }
}

/// A lyric line with profanity spans blurred (B2.5 Lyrics).
struct LyricLine: View {
    let line: LyricsFile.Line
    let blur: Bool

    var body: some View {
        if blur, !line.profanity.isEmpty {
            let pieces = split()
            HStack(spacing: 0) {
                ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                    Text(piece.text).blur(radius: piece.isProfane ? 10 : 0)
                        .accessibilityHidden(piece.isProfane)
                }
            }
        } else {
            Text(line.text)
        }
    }

    private func split() -> [(text: String, isProfane: Bool)] {
        var result: [(String, Bool)] = []
        let characters = Array(line.text)
        var cursor = 0
        for span in line.profanity.sorted(by: { $0.location < $1.location }) {
            let start = min(max(span.location, cursor), characters.count)
            let end = min(start + span.length, characters.count)
            if start > cursor { result.append((String(characters[cursor..<start]), false)) }
            if end > start { result.append((String(characters[start..<end]), true)) }
            cursor = end
        }
        if cursor < characters.count { result.append((String(characters[cursor...]), false)) }
        return result
    }
}

struct CoverImage: View {
    let url: URL?

    var body: some View {
        if let url, let image = NSImage(contentsOf: url) {
            Image(nsImage: image).resizable().scaledToFill()
        } else {
            Rectangle().fill(.quaternary).overlay { Image(systemName: "music.note").font(.largeTitle).foregroundStyle(.secondary) }
        }
    }
}

/// Pairing info for the iPhone remote (C4): the 6-digit code, the address for Connect by IP, and who's connected.
struct RemotePairingView: View {
    let remote: RemoteHost

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("iPhone Remote").font(.headline)
            LabeledContent("Pairing Code") {
                Text(remote.pairingCode).font(.title2.monospacedDigit().bold()).textSelection(.enabled)
            }
            LabeledContent("Connect by IP", value: addressText).textSelection(.enabled)
            if remote.connectedDevices.isEmpty {
                Text("Open Encore on your iPhone, go to the Mac tab and choose this Mac.").font(.footnote).foregroundStyle(.secondary)
            } else {
                ForEach(remote.connectedDevices, id: \.self) { Label($0, systemImage: "iphone") }
            }
            if let error = remote.lastError { Text(error).font(.footnote).foregroundStyle(.red) }
        }
    }

    private var addressText: String {
        let addresses = Host.current().addresses.filter { $0.contains(".") && !$0.hasPrefix("127.") && !$0.hasPrefix("169.254") }
        let port = remote.port.map(String.init) ?? "52100"
        return (addresses.first ?? "this Mac") + ":" + port
    }
}

/// The Stage background: a soft mesh from the current cover's colours (B1 dynamic colour), cross-fading on song change.
struct StageBackground: View {
    let artURL: URL?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = ArtPalette.from(url: artURL) ?? .fallback
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.5, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                     colors: [palette.topLeading, palette.average, palette.topTrailing,
                              palette.average, palette.average, palette.average,
                              palette.bottomLeading, palette.average, palette.bottomTrailing])
            .overlay(Color.black.opacity(0.12))
            .ignoresSafeArea()
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.5), value: palette)
    }
}

/// The soft pastel mesh behind Setup and Shopping List (frames Setup, Shopping).
struct PastelBackground: View {
    var body: some View {
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.5, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                     colors: [
                         Color(red: 0.61, green: 0.54, blue: 0.47), Color(red: 0.50, green: 0.54, blue: 0.63), Color(red: 0.50, green: 0.59, blue: 0.55),
                         Color(red: 0.56, green: 0.52, blue: 0.56), Color(red: 0.63, green: 0.48, blue: 0.53), Color(red: 0.53, green: 0.57, blue: 0.55),
                         Color(red: 0.49, green: 0.58, blue: 0.50), Color(red: 0.63, green: 0.54, blue: 0.49), Color(red: 0.56, green: 0.54, blue: 0.55),
                     ])
            .ignoresSafeArea()
    }
}
