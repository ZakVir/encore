import EncoreKit
import Network
import SwiftUI

@main
struct EncoreiOSApp: App {
    @State private var model = PhoneModel()
    private var library: LibraryStore { model.library }

    var body: some Scene {
        WindowGroup {
            if let screen = DebugScreens.requestedScreen {
                DebugScreens(name: screen)
            } else {
                RootTabView()
                    .environment(library)
                    .environment(model)
                    .tint(.pink)
                    .task {
                        await library.rescan()
                        library.startWatching()
                        // Debug: `-connect <host>` connects to a Mac by IP (end-to-end tests).
                        let args = CommandLine.arguments
                        // Debug: `-pairing <code>` sets the Mac's pairing code (end-to-end tests).
                        if let index = args.firstIndex(of: "-pairing"), index + 1 < args.count { model.pairingCode = args[index + 1] }
                        if let index = args.firstIndex(of: "-connect"), index + 1 < args.count { model.connect(host: args[index + 1]) }
                        // Debug: `-landscape` turns the app on its side (layout tests).
                        if args.contains("-landscape"), let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                        }
                        // Debug: `-remote` is the same as choosing "Remote for Mac" (Bonjour discovery, then connect).
                        if args.contains("-remote") { model.chooseRemote() }
                        // Debug: `-play` starts Play on iPhone right away.
                        if args.contains("-play") {
                            model.ensureLoaded()
                            if let index = args.firstIndex(of: "-seek"), index + 1 < args.count, let seconds = Double(args[index + 1]) {
                                model.engine.cue(at: seconds)
                            }
                            model.togglePlayPause()
                            if args.contains("-mic") {
                                try? await Task.sleep(for: .seconds(3))
                                model.setMic(on: true)
                            }
                            for _ in 0..<12 {
                                print("[encore] -play: mix=\(model.engine.mixTime) playing=\(model.engine.isPlaying) error=\(model.engine.lastError ?? "none") backup=\(model.engine.isUsingBackup)")
                                try? await Task.sleep(for: .seconds(4))
                            }
                        }
                    }
                    .onOpenURL { url in Task { try? await library.importMix(at: url) } }
            }
        }
    }
}

enum NowPlayingMode {
    case player, lyrics, queue
}

/// The Music-style shell (C2): tabs, the mini player accessory and Now Playing, all driven by `PhoneModel`.
struct RootTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PhoneModel.self) private var model
    @State private var search = ""
    @State private var selectedTab = 0
    @State private var showNowPlaying = false
    @State private var nowPlayingMode: NowPlayingMode = .player
    @State private var skipTarget: Track?
    @State private var didApplyLaunchScreen = false
    @State private var volume = 1.0
    @State private var showMore = false
    @State private var addSongRequested = false
    @State private var addFromBenchRequested = false

    private var party: PartyItem? { model.party }
    private var manifest: Manifest? { model.manifest }
    private var isPlaying: Bool { model.isPlaying }
    private var micOn: Bool { model.mic.isOn }
    private var isHold: Bool { model.mic.isOn && model.mic.reason == .holdPoint }
    private var playbackPosition: Double { model.position }
    /// iT2 (unfolding) and iT3 (mixing) need more height than the system accessory has.
    private var isExpandedMiniPhase: Bool {
        !showNowPlaying && (model.miniPlayerPhase == .unfolding || model.miniPlayerPhase == .mixing)
    }

    /// The current track first, then what's coming (the order the screens show).
    private var tracks: [Track] {
        guard let now = model.nowTrack else { return [] }
        return [now] + model.upcomingQueue
    }

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: 0) { NavigationStack { HomeView() } }
            Tab("Library", systemImage: "square.grid.2x2", value: 1) { NavigationStack { PartiesView() } }
            Tab("Moments", systemImage: "star", value: 2) { MomentsTabView() }
            Tab("Mac", systemImage: "display", value: 3) { NavigationStack { MacView() } }
            Tab(value: 4, role: .search) {
                NavigationStack {
                    SearchView(query: $search) { track in
                        nowPlayingMode = .queue
                        showNowPlaying = true
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(350))
                            skipTarget = track
                        }
                    }
                }
                .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Songs, Artists, Moments")
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        // The system accessory has a fixed height, so the unfolded and mixing states (iT2, iT3) float in its place.
        .tabViewBottomAccessory(isEnabled: tracks.first != nil && !isExpandedMiniPhase) {
            if let now = tracks.first {
                MiniPlayerView(title: now.title,
                               subtitle: isHold ? "Waiting · Start \(model.mic.momentName ?? "next moment")"
                                   : micOn ? "Mic on · music paused · \(ManifestSummary.clock(model.micSeconds))"
                                   : model.miniPlayerPhase == .countdown
                                   ? model.upcomingTransition.map { "Up Next in \(ManifestSummary.clock($0.secondsUntil))" } : nil,
                               artColor: .pink, artURL: model.artURL(for: now),
                               isPlaying: isPlaying, micOn: micOn,
                               isHold: isHold, holdMomentName: model.mic.momentName,
                               onTap: {
                                   nowPlayingMode = .player
                                   showNowPlaying = true
                               },
                               onPlayPause: model.togglePlayPause,
                               onMicToggle: model.toggleMic)
            }
        }
        .overlay(alignment: .bottom) {
            if isExpandedMiniPhase, let phase = model.miniPlayerPhase, let now = tracks.first, let next = model.nextTrack {
                MiniPlayerTransitionView(phase: phase, outgoingTitle: now.title, incomingTitle: next.title,
                                         incomingArtist: next.artist, styleName: model.upcomingTransition?.style ?? "",
                                         secondsRemaining: phase == .mixing ? model.mixSecondsRemaining
                                             : Int(model.upcomingTransition?.secondsUntil ?? 0),
                                         barPosition: model.mixProgress?.barPosition ?? 0,
                                         totalBars: model.mixProgress?.totalBars ?? 8, beatFraction: model.beatFraction,
                                         isPlaying: isPlaying, isMicOn: micOn,
                                         outgoingArtURL: model.artURL(for: now), incomingArtURL: model.artURL(for: next),
                                         onTap: { nowPlayingMode = .player; showNowPlaying = true },
                                         onPlayPause: model.togglePlayPause, onMicToggle: model.toggleMic)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 62)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.5), value: isExpandedMiniPhase)
        .noticeOverlay()
        .sensoryFeedback(.impact(weight: .light), trigger: micOn)
        .onChange(of: scenePhase) { _, phase in if phase == .active { model.appBecameActive() } }
        .onChange(of: volume) { _, value in model.setVolume(value) }
        .onChange(of: model.volume, initial: true) { _, value in if abs(value - volume) > 0.004 { volume = value } }
        .onChange(of: model.nowPlayingRequested) { _, requested in
            guard requested else { return }
            model.nowPlayingRequested = false
            nowPlayingMode = .player
            showNowPlaying = true
        }
        .sheet(item: Binding(get: { model.pairingRequest }, set: { model.pairingRequest = $0 })) { request in
            PairingSheet(request: request) { code in model.pair(with: request.macName, code: code) }
        }
        // Full screen, edge to edge behind the status bar (a sheet leaves a black band at the top).
        .fullScreenCover(isPresented: $showNowPlaying) {
            if let party, let manifest, let now = tracks.first {
                nowPlayingSheet(party: party, manifest: manifest, now: now)
                    .modifier(PullDownToClose { showNowPlaying = false })
            }
        }
        .onChange(of: library.parties) { _, _ in
            applyLaunchScreenIfNeeded()
        }
        .task {
            if library.parties.isEmpty {
                await library.rescan()
            }
            applyLaunchScreenIfNeeded()
        }
    }

    @ViewBuilder
    private func nowPlayingSheet(party: PartyItem, manifest: Manifest, now: Track) -> some View {
        // "Next:" follows the schedule (moments included), not the first queue row.
        let next = model.nextTrack
        let nextTransition = manifest.transitions.first { $0.from == now.id }
        let blockName = manifest.timeline.first { $0.entries.contains { $0.trackID == now.id } }?.name ?? "Tonight"

        let nowArtURL = now.art.map { party.url.appending(path: $0) }

        Group {
            switch nowPlayingMode {
            case .player where next != nil && (model.mixProgress != nil || (isPlaying && (model.upcomingTransition?.secondsUntil ?? .infinity) <= 24)):
                // Mockup 3, screens 5–6: in the last 24 s the next cover slides in with the style card ("… is coming in"),
                // then the two covers overlap while they mix.
                let mixing = model.mixProgress
                MixTransitionView(outgoingTitle: now.title, outgoingArtist: now.artist,
                                  incomingTitle: next!.title, incomingArtist: next!.artist,
                                  styleName: model.upcomingTransition?.style ?? "",
                                  barPosition: mixing?.barPosition ?? -0.5, totalBars: mixing?.totalBars ?? 8,
                                  beatFraction: model.beatFraction,
                                  timeRemainingSeconds: mixing != nil ? model.mixSecondsRemaining : Int((model.upcomingTransition?.secondsUntil ?? 0).rounded()),
                                  elapsedSeconds: mixing != nil ? model.incomingPosition : model.nowElapsed,
                                  durationSeconds: mixing != nil ? next!.duration : model.nowDuration,
                                  isPlaying: isPlaying, isMicOn: micOn,
                                  outgoingArtURL: model.artURL(for: now), incomingArtURL: model.artURL(for: next),
                                  onPlayPause: model.togglePlayPause, onMicToggle: model.toggleMic,
                                  onSkip: { nowPlayingMode = .queue }, onPrevious: model.previousTrack,
                                  volume: $volume,
                                  onLyrics: { nowPlayingMode = .lyrics }, onAirPlay: { RoutePicker.show() },
                                  onQueue: { nowPlayingMode = .queue }, onMore: { showMore = true },
                                  transitionOptions: model.transitionOptions, onChooseTransition: model.changeTransition)
            case .player:
                NowPlayingView(
                    title: now.title,
                    artist: now.artist,
                    artColor: .pink,
                    artURL: nowArtURL,
                    elapsed: model.nowElapsed,
                    duration: model.nowDuration,
                    isPlaying: isPlaying,
                    micOn: micOn,
                    micElapsed: model.micSeconds,
                    nextSongTitle: next?.title,
                    nextTransitionStyle: model.upcomingTransition?.style ?? (model.nowIsPlaylist ? nil : nextTransition?.technique.displayName),
                    secondsUntilMix: model.upcomingTransition?.secondsUntil,
                    volume: $volume,
                    onPlayPause: model.togglePlayPause,
                    onMicToggle: model.toggleMic,
                    onSkip: { nowPlayingMode = .queue },
                    onPrevious: model.previousTrack,
                    transitionOptions: model.transitionOptions,
                    onChooseTransition: model.changeTransition,
                    onSeek: { model.seek(toElapsed: $0) },
                    onLyrics: { nowPlayingMode = .lyrics },
                    onAirPlay: { RoutePicker.show() },
                    onQueue: { nowPlayingMode = .queue },
                    onMore: { showMore = true },
                    micButtonTitle: model.mic.buttonTitle,
                    micBannerTitle: model.mic.reason == .holdPoint ? (model.holdingForSetID != nil ? "Set ended" : "Hold point") : "Mic on",
                    holdMomentName: model.mic.reason == .holdPoint ? model.mic.momentName : nil,
                    setName: model.hasSets ? model.currentSet?.name : nil,
                    setOptions: setMenuOptions,
                    onGoToSet: { id, timing in model.goToSet(id, timing: timing) },
                    onCancelSetChange: cancelSetChangeAction,
                    setNotice: model.setNotice
                )
            case .lyrics:
                LyricsView(
                    title: now.title,
                    artist: now.artist,
                    artColor: .pink,
                    artURL: nowArtURL,
                    lyrics: loadLyrics(party: party, track: now),
                    currentTime: playbackPosition,
                    blurProfanity: manifest.rules.lyricBlur,
                    onSeek: { model.seek(toTrack: $0) },
                    onCloseLyrics: { nowPlayingMode = .player },
                    onAirPlay: { RoutePicker.show() },
                    onQueue: { nowPlayingMode = .queue },
                    onMore: { showMore = true }
                )
            case .queue:
                QueueView(
                    currentTitle: now.title,
                    currentArtist: now.artist,
                    currentArtColor: .pink,
                    currentArtURL: nowArtURL,
                    blockName: blockName,
                    items: fullQueueItems(now: now, manifest: manifest, partyURL: party.url),
                    onSkipHere: { target in skipTarget = target },
                    onMove: nil,
                    onLyrics: { nowPlayingMode = .lyrics },
                    onAirPlay: { RoutePicker.show() },
                    onCloseQueue: { nowPlayingMode = .player }
                )
            }
        }
        .confirmationDialog(now.title, isPresented: $showMore, titleVisibility: .visible) {
            Button("Skip To…") { nowPlayingMode = .queue }
            Button("Add Song…") { addSongRequested = true }
            if !model.benchSongs.isEmpty {
                Button("Add from Bench…") { addFromBenchRequested = true }
            }
            Button(nowPlayingMode == .lyrics ? "Hide Lyrics" : "Lyrics") { nowPlayingMode = nowPlayingMode == .lyrics ? .player : .lyrics }
            Button(micOn ? model.mic.buttonTitle : "Mic On") { model.toggleMic() }
            Button("Connect to Mac") { showNowPlaying = false; selectedTab = 3 }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $skipTarget) { target in
            let plans = model.skipPlans(to: target)
            let secondsUntil: [SkipTiming: Double] = plans.mapValues { model.secondsUntil($0.startTime) }

            SkipSheet(
                target: target,
                current: now,
                plans: plans,
                secondsUntil: secondsUntil,
                targetArtURL: target.art.map { party.url.appending(path: $0) },
                onSkip: { timing in
                    model.skip(to: target, timing: timing)
                    skipTarget = nil
                },
                onCancel: { skipTarget = nil }
            )
            .tint(.pink)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .addSongFlow(isPresented: $addSongRequested)
        .addFromBenchFlow(isPresented: $addFromBenchRequested)
        .noticeOverlay(topPadding: 24)
    }

    /// "Cancel Set Change" in the Sets menu, only while a change is pending or a timed set is counting down.
    private var cancelSetChangeAction: (() -> Void)? {
        guard model.hasSets, model.pendingSetID != nil || model.scheduledSetID != nil else { return nil }
        return { model.cancelSetChange() }
    }

    /// The Sets menu entries (empty unless the event has more than one set).
    private var setMenuOptions: [SetMenuOption] {
        guard model.hasSets else { return [] }
        return model.sets.map { SetMenuOption(id: $0.id, name: $0.name, isCurrent: $0.id == model.currentSetID && model.holdingForSetID == nil,
                                              isHolding: $0.id == model.holdingForSetID) }
    }

    /// The whole queue: the set's songs already played (dimmed), the one playing (highlighted), then what's coming.
    private func fullQueueItems(now: Track, manifest: Manifest, partyURL: URL) -> [QueueItem] {
        let setID = model.currentSet?.id ?? manifest.setID(forTrack: now.id)
        let withSets = manifest.hasSets
        let setName = withSets ? setID.flatMap(manifest.set(id:))?.name : nil
        var items: [QueueItem] = model.playedQueueEntries.enumerated().map { index, entry in
            let track = entry.track
            return QueueItem(position: -1000 + index, track: track, transitionLabel: nil, artColor: .orange,
                             artURL: track.art.map { partyURL.appending(path: $0) }, setID: entry.setID,
                             setName: entry.setID.flatMap(manifest.set(id:))?.name, isPlayed: true)
        }
        items.append(QueueItem(position: -1, track: now, transitionLabel: nil, artColor: .pink,
                               artURL: now.art.map { partyURL.appending(path: $0) }, setID: withSets ? setID : nil,
                               setName: setName, isCurrent: true))
        return items + buildQueueItems(entries: model.upcomingQueueEntries, current: now, manifest: manifest, partyURL: partyURL)
    }

    private func buildQueueItems(entries: [QueueEntry], current: Track, manifest: Manifest, partyURL: URL) -> [QueueItem] {
        var previousID = current.id
        return entries.enumerated().map { index, entry in
            let track = entry.track
            let inPlaylist = (entry.setID ?? manifest.setID(forTrack: track.id)).flatMap(manifest.set(id:))?.isPlaylist == true
            let transition = inPlaylist ? nil : manifest.transitions.first { $0.from == previousID && $0.to == track.id }
            previousID = track.id
            let label: String? = transition.map { t in
                t.lengthBars > 0 ? "\(t.technique.displayName) · \(t.lengthBars) bars" : t.technique.displayName
            }
            return QueueItem(
                position: index,
                track: track,
                transitionLabel: label,
                artColor: index.isMultiple(of: 2) ? .orange : .pink,
                artURL: track.art.map { partyURL.appending(path: $0) },
                setID: entry.setID,
                setName: entry.setID.flatMap { manifest.set(id: $0)?.name }
            )
        }
    }

    private func loadLyrics(party: PartyItem, track: Track) -> LyricsFile {
        let relPath = track.lyrics ?? "lyrics/\(track.id).json"
        let url = party.url.appending(path: relPath)
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(LyricsFile.self, from: data) {
            return decoded
        }
        let empty = Data("{\"track_id\":\"\(track.id)\",\"language\":\"en\",\"lines\":[]}".utf8)
        return (try? JSONDecoder().decode(LyricsFile.self, from: empty))
            ?? (try! JSONDecoder().decode(LyricsFile.self, from: Data("{\"track_id\":\"\",\"language\":\"en\",\"lines\":[]}".utf8)))
    }

    private func applyLaunchScreenIfNeeded() {
        guard !didApplyLaunchScreen else { return }
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-screen"), idx + 1 < args.count else { return }
        let screen = args[idx + 1]
        if library.parties.isEmpty {
            Task { try? await library.installDemo() }
            return
        }
        didApplyLaunchScreen = true
        switch screen {
        case "iHome":
            selectedTab = 0
        case "iMoments":
            selectedTab = 2
        case "iConnect":
            selectedTab = 3
        case "iNowPlaying":
            nowPlayingMode = .player
            showNowPlaying = true
        case "iLyrics":
            nowPlayingMode = .lyrics
            showNowPlaying = true
        case "iQueue":
            nowPlayingMode = .queue
            showNowPlaying = true
        case "iSkip":
            nowPlayingMode = .queue
            showNowPlaying = true
            if let firstUpcoming = tracks.dropFirst().first {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    skipTarget = firstUpcoming
                }
            }
        default:
            break
        }
    }
}

struct HomeView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PhoneModel.self) private var model
    @State private var showImporter = false
    @State private var addSongRequested = false
    @State private var addFromBenchRequested = false

    var body: some View {
        Group {
            if let party = model.party ?? (model.mode == .local ? library.parties.first : nil), let manifest = party.manifest {
                let schedule = MixSchedule(manifest: manifest)
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        tonightCard(party: party, manifest: manifest, schedule: schedule)
                            .padding(.horizontal)

                        if model.hasSets {
                            SetsShelf()
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "The Night")
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 12) {
                                    ForEach(manifest.timeline.filter { $0.kind == .main }) { block in
                                        BlockCard(party: party, manifest: manifest, block: block,
                                                  start: schedule.items.first { $0.blockID == block.id }?.start ?? block.plannedStart)
                                    }
                                }
                                .scrollTargetLayout()
                            }
                            .scrollTargetBehavior(.viewAligned)
                            .contentMargins(.horizontal, 16, for: .scrollContent)
                        }

                        if !manifest.moments.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                SectionHeader(title: "Moments")
                                ForEach(Array(manifest.moments.enumerated()), id: \.element.id) { index, moment in
                                    let start = schedule.items.first { $0.blockID == moment.blockID }?.start ?? 0
                                    HStack {
                                        Text(moment.name)
                                        Spacer()
                                        Text(PartyClock.time(manifest.event, offset: start)).foregroundStyle(.secondary).monospacedDigit()
                                    }
                                    .font(.body)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal)
                                    if index < manifest.moments.count - 1 { Divider().padding(.leading) }
                                }
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
            } else {
                ContentUnavailableView {
                    Label("No Party Yet", systemImage: "music.note.list")
                } description: {
                    Text("Connect to your Mac, or open a .encore file from Files or AirDrop.")
                }
            }
        }
        .navigationTitle("Home")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Parties are planned on the Mac; on iPhone, "+" adds a party from Files or AirDrop, or a song to the party.
                Menu {
                    Button("Import Party (.encore)…", systemImage: "square.and.arrow.down") { showImporter = true }
                    Button("Add Song…", systemImage: "music.note") { addSongRequested = true }
                    if !model.benchSongs.isEmpty {
                        Button("Add from Bench…", systemImage: "tray.full") { addFromBenchRequested = true }
                    }
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .tint(.primary)
            }
        }
        .addSongFlow(isPresented: $addSongRequested)
        .addFromBenchFlow(isPresented: $addFromBenchRequested)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.init(exportedAs: "app.encore.mix"), .init(exportedAs: "app.encore.mix-zipped")]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            Task {
                try? await library.importMix(at: url)
                if access { url.stopAccessingSecurityScopedResource() }
            }
        }
    }
}

extension HomeView {
    /// The hero card; its Play button plays tonight's mix and opens Now Playing.
    func tonightCard(party: PartyItem, manifest: Manifest, schedule: MixSchedule) -> some View {
        TonightCard(party: party, manifest: manifest, schedule: schedule, isPlaying: model.isPlaying) {
            if !model.isPlaying { model.nowPlayingRequested = true }
            model.togglePlayPause()
        }
    }
}

struct SectionHeader: View {
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            Text(title).font(.title2.bold())
            Image(systemName: "chevron.right").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The hero card: content (art), not glass; only its play button is a glass control.
struct TonightCard: View {
    let party: PartyItem
    let manifest: Manifest
    let schedule: MixSchedule
    var isPlaying = false
    var onPlay: () -> Void = {}

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [Color(red: 0.42, green: 0.2, blue: 0.48), Color(red: 0.72, green: 0.22, blue: 0.38),
                                    Color(red: 0.55, green: 0.3, blue: 0.25)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TONIGHT").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                    Text(manifest.event.name).font(.title.bold()).foregroundStyle(.white)
                    Text("\(PartyClock.day(manifest.event)) · \(PartyClock.length(ManifestSummary(manifest).totalDuration))")
                        .font(.body).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill", action: onPlay)
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .frame(width: 60, height: 60)
                    .foregroundStyle(.white)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
            }
            .padding(20)
        }
        .frame(height: 180)
        .clipShape(.rect(cornerRadius: 22))
    }
}

struct BlockCard: View {
    let party: PartyItem
    let manifest: Manifest
    let block: Block
    let start: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtImage(url: block.entries.first.flatMap { manifest.tracks[$0.trackID]?.art }.map { party.url.appending(path: $0) })
                .frame(width: 140, height: 140)
                .clipShape(.rect(cornerRadius: 10))
            Text(block.name).font(.body).lineLimit(1)
            Text("\(PartyClock.time(manifest.event, offset: start)) · \(block.entries.count) songs")
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: 140)
    }
}

/// Bumped when art files arrive from the Mac, so art views read their files again.
@MainActor @Observable final class ArtRevision {
    static let shared = ArtRevision()
    var value = 0
}

struct ArtImage: View {
    let url: URL?

    var body: some View {
        let _ = ArtRevision.shared.value
        if let url, let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Rectangle().fill(.quaternary).overlay { Image(systemName: "music.note").foregroundStyle(.secondary) }
        }
    }
}


/// Search (role: .search): songs, artists and moments in tonight's party. Tapping a song offers Skip Here.
struct SearchView: View {
    @Binding var query: String
    let onSkip: (Track) -> Void
    @Environment(PhoneModel.self) private var model

    var body: some View {
        let manifest = model.manifest
        let tracks = (manifest?.playOrder ?? []).compactMap { manifest?.tracks[$0] }
        let needle = query.trimmingCharacters(in: .whitespaces)
        let songs = needle.isEmpty ? tracks : tracks.filter { $0.title.localizedStandardContains(needle) || $0.artist.localizedStandardContains(needle) }
        let moments = (manifest?.moments ?? []).filter { needle.isEmpty || $0.name.localizedStandardContains(needle) }
        List {
            if !songs.isEmpty {
                Section("Songs") {
                    ForEach(songs) { track in
                        Button { onSkip(track) } label: {
                            HStack(spacing: 12) {
                                ArtImage(url: model.artURL(for: track))
                                    .frame(width: 44, height: 44)
                                    .clipShape(.rect(cornerRadius: 6))
                                VStack(alignment: .leading) {
                                    Text(track.title).foregroundStyle(.primary)
                                    Text(track.artist).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .tint(.primary)
                        .accessibilityHint("Skip here")
                    }
                }
            }
            if !moments.isEmpty {
                Section("Moments") {
                    ForEach(moments) { moment in
                        LabeledContent(moment.name, value: PartyClock.length(moment.duration))
                    }
                }
            }
        }
        .overlay {
            if !needle.isEmpty, songs.isEmpty, moments.isEmpty { ContentUnavailableView.search(text: needle) }
        }
        .navigationTitle("Search")
    }
}

struct PartiesView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PhoneModel.self) private var model
    @State private var partyToDelete: PartyItem?
    @State private var showDeleteConfirm = false
    @State private var deleteError: String?

    var body: some View {
        List(library.parties) { party in
            VStack(alignment: .leading) {
                Text(party.name).font(.headline)
                if let summary = party.summary {
                    Text("\(summary.trackCount) songs · \(PartyClock.length(summary.totalDuration))")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else if let error = party.loadError {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Delete", systemImage: "trash", role: .destructive) { partyToDelete = party; showDeleteConfirm = true }
            }
            .contextMenu {
                Button("Delete Mix", systemImage: "trash", role: .destructive) { partyToDelete = party; showDeleteConfirm = true }
            }
        }
        .confirmationDialog(
            "Delete “\(partyToDelete?.name ?? "")”?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Mix", role: .destructive) { if let party = partyToDelete { delete(party) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(partyToDelete.map(isLoaded) == true && model.engine.isPlaying
                 ? "This mix is playing. The music stops and the mix is removed from this iPhone. This can’t be undone."
                 : "The mix is removed from this iPhone. This can’t be undone.")
        }
        .alert("Couldn’t Delete Mix",
               isPresented: Binding { deleteError != nil } set: { if !$0 { deleteError = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
        .overlay {
            if library.parties.isEmpty { ContentUnavailableView("No Mixes", systemImage: "square.stack") }
        }
        .navigationTitle("Library")
        .refreshable { await library.rescan() }
    }

    /// Folder URLs can differ by a trailing slash, so compare paths.
    private func isLoaded(_ party: PartyItem) -> Bool {
        model.engine.package?.url.standardizedFileURL.path == party.url.standardizedFileURL.path
    }

    private func delete(_ party: PartyItem) {
        partyToDelete = nil
        let wasLoaded = isLoaded(party)
        Task {
            // Delete first: unloading while the party is still listed would just reload it.
            do { try await library.delete(party) } catch { deleteError = error.localizedDescription; return }
            if wasLoaded { model.engine.unload() }
        }
    }
}

struct MomentsTabView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PhoneModel.self) private var model

    var body: some View {
        if let manifest = model.manifest ?? library.parties.first?.manifest, !manifest.moments.isEmpty {
            let schedule = MixSchedule(manifest: manifest)
            let items: [MomentRowItem] = manifest.moments.map { moment in
                let start = schedule.items.first { $0.blockID == moment.blockID }?.start ?? 0
                let scheduledTime = PartyClock.time(manifest.event, offset: start)
                let durationText = PartyClock.length(moment.duration)
                let count = moment.audio.count
                let unit = count == 1 ? "track" : "tracks"
                let subtitle: String = if moment.kind == .performance {
                    "\(count) \(unit) · \(durationText) · plays exactly as cut"
                } else {
                    "\(durationText) · \(moment.kind.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)"
                }
                return MomentRowItem(
                    moment: moment,
                    scheduledTime: scheduledTime,
                    subtitle: subtitle,
                    isDone: false,
                    isWaitingAtHold: false
                )
            }
            MomentsListView(
                upNext: items.first,
                laterTonight: Array(items.dropFirst()),
                onStartMoment: { _ in if model.mic.reason == .holdPoint { model.setMic(on: false) } },
                onSelectMoment: { _ in model.requestNowPlaying() }
            )
        } else {
            NavigationStack {
                ContentUnavailableView("No Moments", systemImage: "sparkles")
                    .navigationTitle("Moments")
            }
        }
    }
}

/// The Mac tab (frame iConnect, spec C4): connection card, mode switch, mixes on this iPhone, and connecting.
struct MacView: View {
    @Environment(PhoneModel.self) private var model
    @Environment(LibraryStore.self) private var library
    @FocusState private var focusedField: Field?
    enum Field { case pairing, host }
    @State private var manualHost = ""
    @State private var showImporter = false

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "display")
                        .font(.title3)
                        .frame(width: 40, height: 40)
                        .background(.quaternary, in: .rect(cornerRadius: 10))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.connectedMacName ?? "No Mac Connected").font(.headline)
                        Text(statusDetail).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.mode == .remote {
                        Label(statusLabel, systemImage: "circle.fill")
                            .labelStyle(StatusLabelStyle(color: statusColor))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Picker("Mode", selection: modeBinding) {
                    Text("Remote for Mac").tag(PhoneModel.Mode.remote)
                    Text("Play on iPhone").tag(PhoneModel.Mode.local)
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
            } footer: {
                Text(model.mode == .remote
                     ? "Music plays through the Mac's speakers. This iPhone shows what's playing and what's coming, and has the Mic button for announcements."
                     : "This iPhone plays the mix itself, for small parties or when no Mac is around.")
            }

            if model.mode == .local {
            Section("Mixes on This iPhone") {
                ForEach(library.parties) { party in
                    HStack(spacing: 14) {
                        ArtImage(url: party.manifest?.playOrder.first.flatMap { party.manifest?.tracks[$0]?.art }.map { party.url.appending(path: $0) })
                            .frame(width: 40, height: 40)
                            .clipShape(.rect(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(party.name)
                            Text(sizeText(party.url)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                }
                Button("Import from Files…") { showImporter = true }
                if let progress = model.syncProgress {
                    ProgressView("Syncing with Mac…", value: progress)
                } else {
                    Button("Sync with Mac Now") { Task { await model.syncWithMac() } }
                        .disabled(model.connection != .connected)
                }
                if let error = model.syncError { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            }

            Section {
                if model.discoveredMacs.isEmpty {
                    Label("Looking for Encore on this Wi-Fi…", systemImage: "antenna.radiowaves.left.and.right")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.discoveredMacs) { mac in
                    Button { model.connect(to: mac) } label: {
                        HStack {
                            Label(mac.name, systemImage: "display")
                            Spacer()
                            if model.connectedMacName == mac.name {
                                Text(statusLabel).font(.subheadline).foregroundStyle(.secondary)
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                }
            } header: {
                Text("Macs on This Wi-Fi")
            } footer: {
                Text("Tap a Mac to control it. The mix stays on the Mac; this iPhone only shows what's playing and sends your taps.")
            }

            if model.mode == .local {
                ClaudeSettingsSection()
            }

            if model.mode == .local || model.connection != .connected {
                Section("Can't See Your Mac?") {
                    HStack {
                        TextField("Connect by IP, e.g. 192.168.8.20", text: $manualHost)
                            .focused($focusedField, equals: .host)
                            .submitLabel(.go)
                            .onSubmit { focusedField = nil; model.connect(host: manualHost) }
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("Connect") { focusedField = nil; model.connect(host: manualHost) }
                            .disabled(manualHost.isEmpty)
                    }
                }
                Section {
                    NetworkCheckRow()
                } header: {
                    Text("Party Network")
                } footer: {
                    Text("Join the travel router's main Wi-Fi on both devices, not a Guest network. If they can't see each other, turn off client isolation on the router or switch it to router mode.")
                }
            }

        }
        .listStyle(.insetGrouped)
        .headerProminence(.standard)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
        .navigationTitle("Mac")
        .onAppear {
            model.startBrowsing()
            if manualHost.isEmpty { manualHost = model.lastMacHost }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.init(exportedAs: "app.encore.mix"), .init(exportedAs: "app.encore.mix-zipped")]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            Task {
                try? await library.importMix(at: url)
                if access { url.stopAccessingSecurityScopedResource() }
            }
        }
    }

    private var modeBinding: Binding<PhoneModel.Mode> {
        Binding { model.mode } set: { mode in
            if mode == .local { model.disconnect() } else { model.chooseRemote() }
        }
    }


    private var statusLabel: String {
        switch model.connection {
        case .connected: "Connected"
        case .connecting: "Connecting…"
        case .reconnecting: "Reconnecting…"
        case .failed: "Can't Connect"
        case .disconnected: "Not Connected"
        }
    }

    private var statusColor: Color {
        switch model.connection {
        case .connected: .green
        case .connecting, .reconnecting: .orange
        default: .red
        }
    }

    private var statusDetail: String {
        if model.mode == .local { return model.isPlaying ? "Playing on this iPhone" : "Not connected" }
        if case .failed(let reason) = model.connection { return reason }
        return model.isPlaying ? "Encore is playing" : "Encore is ready"
    }

    private func sizeText(_ url: URL) -> String {
        let size = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])?
            .compactMap { (try? ($0 as? URL)?.resourceValues(forKeys: [.fileSizeKey]))??.fileSize }.reduce(0, +)) ?? 0
        return "On this iPhone · " + ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

/// The full-screen player's grab handle: swipe down near the top (or tap it) to close, as with a sheet.
struct PullDownToClose: ViewModifier {
    let close: () -> Void
    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                Button(action: close) {
                    Capsule()
                        .fill(Color.white.opacity(0.55))
                        .frame(width: 38, height: 5)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close player")
            }
            .offset(y: pull)
            .simultaneousGesture(
                DragGesture(minimumDistance: 14, coordinateSpace: .global)
                    .onChanged { value in
                        // Only from the cover or above: lists, sliders and buttons lower down keep their own drags.
                        guard value.startLocation.y < 330, value.translation.height > abs(value.translation.width) else { return }
                        pull = max(0, value.translation.height)
                    }
                    .onEnded { value in
                        if pull > 110 || (pull > 30 && value.predictedEndTranslation.height > 320) {
                            close()
                        }
                        withAnimation(reduceMotion ? nil : .snappy) { pull = 0 }
                    }
            )
            .presentationBackground(.black)
    }
}

/// Asks once for a Mac's 6-digit code; it's remembered for that Mac.
struct PairingSheet: View {
    let request: PhoneModel.PairingRequest
    let onPair: (String) -> Void
    @State private var code = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("6-digit code", text: $code)
                        .font(.title2.monospacedDigit())
                        .keyboardType(.numberPad)
                        .focused($focused)
                        .onChange(of: code) { _, value in
                            let digits = String(value.filter(\.isNumber).prefix(6))
                            if digits != value { code = digits }
                            if digits.count == 6 { onPair(digits) }
                        }
                } header: {
                    Text(request.wrongCode ? "That code didn't work" : "Enter the code from your Mac")
                        .foregroundStyle(request.wrongCode ? Color.red : Color.secondary)
                } footer: {
                    Text("On \(request.macName), open Encore › Now Playing and click the iPhone button in the toolbar to see its pairing code. You only do this once for each Mac.")
                }
            }
            .navigationTitle("Connect to \(request.macName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Connect") { onPair(code) }.disabled(code.count != 6) }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { focused = true }
    }
}

struct StatusLabelStyle: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 8)).foregroundStyle(color)
            configuration.title
        }
    }
}

/// "Party network" check (C4): which network this iPhone is on and whether it's Wi-Fi.
struct NetworkCheckRow: View {
    @State private var status = "Checking…"

    var body: some View {
        LabeledContent("This iPhone", value: status)
            .task {
                let monitor = NWPathMonitor()
                for await path in monitor.paths() {
                    status = path.status != .satisfied ? "No network"
                        : path.usesInterfaceType(.wifi) ? "On Wi-Fi" : "Not on Wi-Fi (join the party router)"
                }
            }
    }
}

private extension NWPathMonitor {
    func paths() -> AsyncStream<NWPath> {
        AsyncStream { continuation in
            pathUpdateHandler = { continuation.yield($0) }
            start(queue: DispatchQueue(label: "app.encore.network-check"))
            continuation.onTermination = { [weak self] _ in self?.cancel() }
        }
    }
}
