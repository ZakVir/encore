import AppKit
import EncoreKit
import SwiftUI
import UniformTypeIdentifiers

/// Tonight (B2): always-dark Apple Music-inspired hub with floating glass sidebar,
/// hero party timeline, The Night & Moments shelves, and bottom floating mini player.
struct TonightView: View {
    enum SidebarDestination: Hashable {
        case tonight
        case theNight
        case moments
        case allSongs
        case shoppingList
        case needsReview
        case importMix
        case party(URL)
    }

    @Environment(AppModel.self) private var model
    @State private var selection: SidebarDestination? = .tonight
    @State private var searchText = ""
    @State private var isDropTargeted = false
    @State private var importError: String?
    @State private var partyToDelete: PartyItem?
    @State private var showDeleteConfirm = false
    @State private var deleteError: String?
    /// The set the Night shelf shows (nil = follow the playing set).
    @State private var selectedSetID: String?
    @State private var columns: NavigationSplitViewVisibility = .all
    /// Planned length of each set, for the hero timeline's bands (only with sets).
    @State private var setBands: [SetBand] = []

    private var engine: PlaybackEngine { model.engine }

    private var activeParty: PartyItem? {
        if case .party(let url) = selection,
           let matched = model.library.parties.first(where: { $0.url == url }) {
            return matched
        }
        return model.stageParty ?? model.library.parties.first
    }

    private var activeManifest: Manifest? {
        engine.manifest ?? activeParty?.manifest
    }

    /// The set the Night shelf shows: the one the host picked, else the playing set, else the first.
    private func shownSetID(_ manifest: Manifest) -> String? {
        if let id = selectedSetID, manifest.set(id: id) != nil { return id }
        return engine.currentSetID.flatMap { manifest.set(id: $0) != nil ? $0 : nil } ?? manifest.startSet?.id
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            sidebarContent
        } detail: {
            // Behind, not beside: the 560 pt glow must not decide how small the window can get.
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(alignment: .top) { tonightBackground.ignoresSafeArea() }
            .safeAreaInset(edge: .bottom) {
                floatingMiniPlayer
                    .padding(.bottom, 14)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                VolumeControl(engine: engine, showsSlider: model.windowWidth >= 1024)
            }
            ToolbarItem(placement: .primaryAction) {
                micToolbarButton
            }
        }
        .preferredColorScheme(.dark)
        .environment(\.colorScheme, .dark)
        // A narrow window gives its room to the page; the sidebar button brings the list back.
        .onAppear { columns = model.windowWidth < 820 ? .detailOnly : .all }
        .onChange(of: model.windowWidth < 820) { _, narrow in withAnimation { columns = narrow ? .detailOnly : .all } }
        .onChange(of: selection) { _, newValue in
            selectedSetID = nil
            if case .party(let url) = newValue,
               let party = model.library.parties.first(where: { $0.url == url }) {
                model.openStage(party)
            }
        }
    }

    // MARK: - Background

    private var tonightBackground: some View {
        ZStack(alignment: .top) {
            Color.black
            RadialGradient(
                colors: [
                    Color.encorePink.opacity(0.28),
                    Color.purple.opacity(0.18),
                    Color.clear,
                ],
                center: .top,
                startRadius: 20,
                endRadius: 520
            )
            .frame(height: 560)
        }
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipped()
    }

    // MARK: - Sidebar

    private var sidebarContent: some View {
        List(selection: $selection) {
            Section {
                Label("Tonight", systemImage: "sparkles")
                    .tag(SidebarDestination.tonight)
                Label("The Night", systemImage: "waveform.path")
                    .tag(SidebarDestination.theNight)
                Label("Moments", systemImage: "star.circle")
                    .tag(SidebarDestination.moments)
            }

            Section("Library") {
                Label("All Songs", systemImage: "music.note")
                    .tag(SidebarDestination.allSongs)
                Label("Shopping List", systemImage: "cart")
                    .tag(SidebarDestination.shoppingList)
                Label("Needs Review", systemImage: "exclamationmark.triangle")
                    .tag(SidebarDestination.needsReview)
                Label("Import", systemImage: "square.and.arrow.down")
                    .tag(SidebarDestination.importMix)
            }

            Section("Parties") {
                ForEach(model.library.parties) { party in
                    Label(
                        party.name,
                        systemImage: party.loadError == nil ? "music.note.list" : "exclamationmark.triangle"
                    )
                    .tag(SidebarDestination.party(party.url))
                    .contextMenu {
                        Button("Move to Trash", systemImage: "trash", role: .destructive) { partyToDelete = party; showDeleteConfirm = true }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .confirmationDialog(
            "Move “\(partyToDelete?.name ?? "")” to the Trash?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) { if let party = partyToDelete { delete(party) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(partyToDelete?.url == model.stagePartyURL && model.engine.isPlaying
                 ? "This party is playing. The music stops and the mix is removed from Encore. You can get it back from the Trash."
                 : "The mix is removed from Encore. You can get it back from the Trash.")
        }
        .alert("Couldn’t Move to Trash",
               isPresented: Binding { deleteError != nil } set: { if !$0 { deleteError = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
        .tint(Color.encorePink)
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search")
        .onChange(of: searchText) { _, newValue in
            // Searching from anywhere shows matching songs.
            if !newValue.isEmpty, selection != .allSongs { selection = .allSongs }
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 240)
        .safeAreaInset(edge: .bottom) {
            iPhoneStatusRow
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
    }

    private func delete(_ party: PartyItem) {
        partyToDelete = nil
        let wasOpen = party.url == model.stagePartyURL
        if selection == .party(party.url) { selection = .tonight }
        Task {
            // Delete first: unloading while the party is still listed could reopen it.
            do { try await model.library.delete(party) } catch { deleteError = error.localizedDescription; return }
            if wasOpen {
                model.engine.unload()
                model.stagePartyURL = nil
                if let next = model.library.parties.first { model.openStage(next) }
            }
        }
    }

    private var iPhoneStatusRow: some View {
        let isConnected = !model.remote.connectedDevices.isEmpty
        return HStack(spacing: 8) {
            Circle()
                .fill(isConnected ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

            Image(systemName: "iphone")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(isConnected ? "iPhone connected" : "iPhone not connected")
                .font(.footnote)
                .foregroundStyle(isConnected ? .primary : .secondary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Detail Router

    @ViewBuilder
    private var detailContent: some View {
        switch selection ?? .tonight {
        case .tonight, .party:
            tonightDashboard
        case .theNight:
            theNightListView
        case .moments:
            momentsListView
        case .allSongs:
            allSongsTableView
        case .shoppingList:
            ShoppingListScreen(parties: model.library.parties)
        case .needsReview:
            needsReviewView
        case .importMix:
            importMixView
        }
    }

    // MARK: - Tonight Dashboard

    private var tonightDashboard: some View {
        ScrollViewReader { proxy in
            tonightPage
                // Opening the page, or a new set starting: bring the next set, then the playing one, into view.
                // Without an anchor this scrolls only as far as needed, and not at all when they already show.
                .task(id: engine.currentSetID) {
                    guard let current = engine.currentSetID else { return }
                    try? await Task.sleep(for: .milliseconds(100)) // the cards are laid out
                    if let next = engine.nextSetID { proxy.scrollTo(SetsShelf.cardID(next)) }
                    try? await Task.sleep(for: .milliseconds(50))
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(SetsShelf.cardID(current))
                }
        }
    }

    private var tonightPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Tonight")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.primary)

                if let party = activeParty, let manifest = activeManifest {
                    heroCard(party: party, manifest: manifest)
                    if manifest.hasSets { setsShelf(party: party, manifest: manifest) }
                    theNightShelf(party: party, manifest: manifest)
                    momentsShelf(manifest: manifest)
                } else {
                    ContentUnavailableView(
                        "No Party Loaded",
                        systemImage: "music.note.list",
                        description: Text("Drop a .encore file into Import or choose a party from the sidebar.")
                    )
                    .frame(maxWidth: .infinity, minHeight: 340)
                }
            }
            .padding(.horizontal, model.windowWidth < 820 ? 18 : 32)
            .padding(.top, 24)
            .padding(.bottom, 100)
        }
        .task(id: activeManifest.map(SetsUI.signature) ?? "") {
            setBands = activeManifest.map(SetBand.make(manifest:)) ?? []
        }
    }

    private func setsShelf(party: PartyItem, manifest: Manifest) -> some View {
        SetsShelf(manifest: manifest, packageURL: party.url, selectedSetID: shownSetID(manifest),
                  onSelect: { selectedSetID = $0 },
                  onGo: { id in
                      if model.stageParty?.url != party.url { model.openStage(party) }
                      engine.goToSet(id)
                  })
    }

    private func heroCard(party: PartyItem, manifest: Manifest) -> some View {
        // With sets the night is the sum of the sets' planned lengths (a looping set counts once).
        let totalSeconds = manifest.hasSets
            ? setBands.map(\.duration).reduce(0, +)
            : (engine.totalDuration > 0 ? engine.totalDuration : MixSchedule(manifest: manifest).totalDuration)
        let trackCount = manifest.tracks.count

        let title =
                VStack(alignment: .leading, spacing: 6) {
                    Text(manifest.event.name)
                        .font(.title.bold())
                        .foregroundStyle(.primary)

                    HStack(spacing: 10) {
                        Text(PartyClock.day(manifest.event))
                        Text("·")
                        Text(PartyClock.length(totalSeconds))
                        Text("·")
                        Text("\(trackCount) songs")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
        let buttons =
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            if model.stageParty?.url != party.url {
                                model.openStage(party)
                            }
                            engine.togglePlayPause()
                        } label: {
                            Label(
                                engine.isPlaying ? "Pause" : "Play",
                                systemImage: engine.isPlaying ? "pause.fill" : "play.fill"
                            )
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.encorePink)
                        .accessibilityLabel(engine.isPlaying ? "Pause mix" : "Play mix")

                        Button {
                            if model.stageParty?.url != party.url {
                                model.openStage(party)
                            }
                            model.mode = .nowPlaying
                        } label: {
                            Label("Open Now Playing", systemImage: "waveform")
                        }
                        .buttonStyle(.glass)
                        .accessibilityLabel("Open Now Playing")

                        Button {
                            if model.stageParty?.url != party.url {
                                model.openStage(party)
                            }
                            model.chooseSongToAdd()
                        } label: {
                            Label("Add Song", systemImage: "plus")
                        }
                        .buttonStyle(.glass)
                        .help("Add a song to the party (⇧⌘A)")
                        .accessibilityLabel("Add Song")
                    }
                }

        return VStack(alignment: .leading, spacing: 18) {
            // Side by side when there's room; the buttons drop under the title in a narrow window.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    title.fixedSize()
                    Spacer(minLength: 16)
                    buttons.fixedSize()
                }
                VStack(alignment: .leading, spacing: 14) {
                    title
                    buttons.fixedSize()
                }
                VStack(alignment: .leading, spacing: 14) {
                    title
                    buttons.labelStyle(.iconOnly)
                }
            }

            if manifest.hasSets {
                setBandsBar(manifest: manifest, totalDuration: totalSeconds)
            } else {
                heroTimelineBar(manifest: manifest, totalDuration: totalSeconds)
            }
        }
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
    }

    /// The sets as labelled bands (↻ marks loops), with the clock labels the plain timeline has.
    private func setBandsBar(manifest: Manifest, totalDuration: Double) -> some View {
        let clockLabel = PartyClock.time(manifest.event, offset: engine.mixTime)
        return VStack(alignment: .leading, spacing: 8) {
            SetBandsTimeline(manifest: manifest, bands: setBands,
                             segmentColor: { block, index in blockSegmentColor(block: block, index: index) })

            HStack {
                Text(PartyClock.time(manifest.event, offset: 0))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer()

                Text(clockLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .monospacedDigit()

                Spacer()

                Text(PartyClock.time(manifest.event, offset: max(totalDuration, 1)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func heroTimelineBar(manifest: Manifest, totalDuration: Double) -> some View {
        let items = engine.timeline.isEmpty ? MixSchedule(manifest: manifest).items : engine.timeline
        let safeTotal = max(totalDuration, 1)
        let mainBlocks = manifest.timeline.filter { $0.kind == .main }
        let playheadFraction = min(max(engine.mixTime / safeTotal, 0), 1)
        let clockLabel = PartyClock.time(manifest.event, offset: engine.mixTime)

        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let width = geo.size.width

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                        .frame(height: 12)

                    // Main block segments
                    ForEach(Array(mainBlocks.enumerated()), id: \.element.id) { index, block in
                        let span = blockSpan(block: block, items: items)
                        let startX = CGFloat(span.start / safeTotal) * width
                        let segW = max(8, CGFloat((span.end - span.start) / safeTotal) * width - 2)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(blockSegmentColor(block: block, index: index))
                            .frame(width: segW, height: 12)
                            .offset(x: startX)
                            .help("\(block.name) · \(PartyClock.time(manifest.event, offset: span.start))")
                    }

                    // Moment diamond markers
                    ForEach(manifest.moments) { moment in
                        let start = momentStartTime(moment: moment, manifest: manifest, items: items)
                        let x = CGFloat(min(max(start / safeTotal, 0), 1)) * width
                        Rectangle()
                            .fill(Color.white)
                            .frame(width: 9, height: 9)
                            .rotationEffect(.degrees(45))
                            .shadow(color: .black.opacity(0.5), radius: 2)
                            .offset(x: max(0, min(width - 9, x - 4.5)))
                            .help("\(moment.name) · \(PartyClock.time(manifest.event, offset: start))")
                            .accessibilityLabel("\(moment.name) moment marker")
                    }

                    // Playhead line
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2, height: 22)
                        .offset(x: max(0, min(width - 2, width * playheadFraction - 1)))
                        .accessibilityLabel("Playhead at \(clockLabel)")
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 24)

            HStack {
                Text(PartyClock.time(manifest.event, offset: 0))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer()

                Text(clockLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .monospacedDigit()

                Spacer()

                Text(PartyClock.time(manifest.event, offset: safeTotal))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    // MARK: - The Night Shelf

    private func theNightShelf(party: PartyItem, manifest: Manifest) -> some View {
        let items = engine.timeline.isEmpty ? MixSchedule(manifest: manifest).items : engine.timeline
        let activeBlockID = engine.currentItem?.blockID
        // With sets the shelf shows the selected set's blocks (default: the playing set).
        let shownSet = manifest.hasSets ? shownSetID(manifest).flatMap { manifest.set(id: $0) } : nil
        let shelfBlocks = (shownSet?.timeline ?? manifest.timeline).filter { $0.kind == .main }

        return VStack(alignment: .leading, spacing: 14) {
            Text(shownSet.map { "The Night · \($0.name)" } ?? "The Night")
                .font(.title2.bold())
                .foregroundStyle(.primary)

            Group {
                WrappingRow(spacing: 16) {
                    ForEach(shelfBlocks) { block in
                        let span = blockSpan(block: block, items: items)
                        let isCurrent = block.id == activeBlockID
                        let artURL = firstTrackArtURL(for: block, manifest: manifest, packageURL: party.url)

                        Button { selection = .theNight } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            ZStack(alignment: .topLeading) {
                                CoverImage(url: artURL)
                                    .frame(width: 164, height: 164)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                if isCurrent {
                                    Text("Playing")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(Color.encorePink))
                                        .padding(10)
                                }
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(block.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                // Sets lay out on their own clocks, so a set's blocks show their song count only.
                                Text(shownSet == nil ? "\(PartyClock.time(manifest.event, offset: span.start)) · \(block.entries.count) songs" : "\(block.entries.count) songs")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: 164, alignment: .leading)
                        .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(block.name), show The Night")
                    }
                }
            }
        }
    }

    // MARK: - Moments Shelf

    private func momentsShelf(manifest: Manifest) -> some View {
        let items = engine.timeline.isEmpty ? MixSchedule(manifest: manifest).items : engine.timeline

        return VStack(alignment: .leading, spacing: 14) {
            Text("Moments")
                .font(.title2.bold())
                .foregroundStyle(.primary)

            if manifest.moments.isEmpty {
                Text("No special moments scheduled for this party.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Group {
                    WrappingRow(spacing: 14) {
                        ForEach(manifest.moments) { moment in
                            let start = momentStartTime(moment: moment, manifest: manifest, items: items)

                            Button { selection = .moments } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Image(systemName: "sparkles")
                                        .foregroundStyle(Color.encorePink)
                                        .accessibilityHidden(true)

                                    Spacer()

                                    if moment.holdBefore {
                                        Text("Music waits")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Capsule().fill(Color.white.opacity(0.14)))
                                    }
                                }

                                Text(moment.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)

                                Text(PartyClock.time(manifest.event, offset: start))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(16)
                            .frame(width: 220, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(moment.name), show Moments")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Floating Glass Mini Player

    private var floatingMiniPlayer: some View {
        let nowTrack = engine.currentTrack
        let artURL = nowTrack?.art.flatMap { path in
            activeParty?.url.appending(path: path)
        }

        return GlassEffectContainer(spacing: 12) {
            HStack(spacing: 14) {
                CoverImage(url: artURL)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityLabel("Now Playing artwork")

                VStack(alignment: .leading, spacing: 2) {
                    Text(nowTrack?.title ?? "Not Playing")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(nowTrack?.artist ?? (activeParty?.name ?? "Choose a party"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(minWidth: 120, maxWidth: 220, alignment: .leading)

                Button {
                    if let party = activeParty, model.stageParty?.url != party.url {
                        model.openStage(party)
                    }
                    engine.togglePlayPause()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 22, height: 22)
                        .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")
                }
                .buttonStyle(.pressable)
                .buttonBorderShape(.circle)

                Button {
                    model.toggleMic()
                } label: {
                    Label(engine.mic.buttonTitle, systemImage: "mic.fill")
                        .modifier(MicBounce(trigger: engine.mic.isOn))
                }
                .buttonStyle(.pressable)
                .foregroundStyle(engine.mic.isOn ? Color.red : Color.primary)
                .accessibilityLabel(engine.mic.buttonTitle)

                Button {
                    if let party = activeParty, model.stageParty?.url != party.url {
                        model.openStage(party)
                    }
                    model.mode = .nowPlaying
                    model.showSkipPicker = true
                } label: {
                    Label("Skip To…", systemImage: "forward.fill")
                }
                .buttonStyle(.pressable)
                .accessibilityLabel("Skip To")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .tint(.primary)
            .glassEffect(.regular, in: .capsule)
        }
    }

    // MARK: - Top-Right Toolbar Mic Button

    @ViewBuilder
    private var micToolbarButton: some View {
        if engine.mic.isOn {
            Button {
                model.toggleMic()
            } label: {
                Label(engine.mic.buttonTitle, systemImage: "mic.fill")
            }
            .buttonStyle(.glassProminent)
            .tint(.red)
            .accessibilityLabel(engine.mic.buttonTitle)
            .help("Resume music (M)")
        } else {
            Button {
                model.toggleMic()
            } label: {
                Label(engine.mic.buttonTitle, systemImage: "mic.fill")
            }
            .buttonStyle(.glass)
            .accessibilityLabel(engine.mic.buttonTitle)
            .help("Fade music out for an announcement (M)")
        }
    }

    // MARK: - Secondary Sidebar Views

    private var theNightListView: some View {
        Group {
            if let manifest = activeManifest {
                let items = engine.timeline.isEmpty ? MixSchedule(manifest: manifest).items : engine.timeline
                List(manifest.timeline) { block in
                    let span = blockSpan(block: block, items: items)
                    HStack(spacing: 14) {
                        Text(PartyClock.time(manifest.event, offset: span.start))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 72, alignment: .leading)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(block.name)
                                .font(.headline)
                            Text(block.kind == .moment ? "Moment" : "\(block.entries.count) songs")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if let energy = block.energyTarget {
                            ProgressView(value: Double(energy), total: 10)
                                .tint(.encorePink)
                                .frame(width: 90)
                                .accessibilityLabel("Energy \(energy) out of 10")
                        }
                    }
                    .padding(.vertical, 4)
                }
                .navigationTitle("The Night")
            } else {
                ContentUnavailableView("No Party Loaded", systemImage: "waveform.path")
            }
        }
    }

    private var momentsListView: some View {
        Group {
            if let manifest = activeManifest {
                let items = engine.timeline.isEmpty ? MixSchedule(manifest: manifest).items : engine.timeline
                if manifest.moments.isEmpty {
                    ContentUnavailableView("No Moments", systemImage: "star.circle")
                } else {
                    List(manifest.moments) { moment in
                        let start = momentStartTime(moment: moment, manifest: manifest, items: items)
                        HStack(spacing: 14) {
                            Text(PartyClock.time(manifest.event, offset: start))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .frame(width: 72, alignment: .leading)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(moment.name)
                                    .font(.headline)
                                Text(moment.holdBefore ? "Music waits before it starts" : moment.kind.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text(ManifestSummary.clock(moment.duration))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .padding(.vertical, 4)
                    }
                    .navigationTitle("Moments")
                }
            } else {
                ContentUnavailableView("No Party Loaded", systemImage: "star.circle")
            }
        }
    }

    private var allSongsTableView: some View {
        let allTracks: [Track] = {
            guard let manifest = activeManifest else { return [] }
            let sorted = manifest.tracks.values.sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            guard !searchText.isEmpty else { return sorted }
            let query = searchText.lowercased()
            return sorted.filter {
                $0.title.lowercased().contains(query) || $0.artist.lowercased().contains(query)
            }
        }()

        return Group {
            if allTracks.isEmpty {
                ContentUnavailableView("No Songs", systemImage: "music.note")
            } else {
                Table(allTracks) {
                    TableColumn("Title", value: \.title)
                    TableColumn("Artist", value: \.artist)
                    TableColumn("BPM") { track in
                        Text("\(Int(track.bpm.rounded()))")
                            .monospacedDigit()
                    }
                    .width(64)
                    TableColumn("Key", value: \.camelot)
                        .width(64)
                    TableColumn("Energy") { track in
                        Text("\(track.energy)/10")
                            .monospacedDigit()
                    }
                    .width(72)
                }
                .navigationTitle("All Songs")
            }
        }
    }

    private var needsReviewView: some View {
        let issues = activeParty?.report.issues ?? []
        let explicitPicks = (activeParty?.manifest?.tracks.values.filter { $0.cleanStatus == .explicit && $0.userAdded } ?? [])
            .sorted { $0.title < $1.title }
        return Group {
            if issues.isEmpty && explicitPicks.isEmpty {
                ContentUnavailableView(
                    "Nothing Needs Review",
                    systemImage: "checkmark.circle",
                    description: Text("No validation issues found in this party.")
                )
            } else {
                List {
                    ForEach(explicitPicks) { track in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityLabel("Warning")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\"\(track.title)\" has explicit lyrics. It's on your list, so it stays in.")
                                Text("Your pick · \(track.artist)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: issue.severity == .error ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(issue.severity == .error ? .red : .orange)
                            .accessibilityLabel(issue.severity == .error ? "Error" : "Warning")

                        VStack(alignment: .leading, spacing: 2) {
                            Text(issue.message)
                                .font(.body)
                            Text("\(issue.code) · \(issue.path)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    }
                }
                .navigationTitle("Needs Review")
            }
        }
    }

    private var importMixView: some View {
        VStack(spacing: 18) {
            VStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 40))
                    .foregroundStyle(isDropTargeted ? Color.encorePink : .secondary)
                    .accessibilityHidden(true)

                Text("Import an Encore Mix")
                    .font(.title2.bold())

                Text("Drop a .encore or .encorez file here, or choose one from Finder.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button("Choose File…") {
                    chooseFileToImport()
                }
                .buttonStyle(.glassProminent)
                .tint(.encorePink)
                .padding(.top, 4)

                if let importError {
                    Text(importError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(40)
            .frame(maxWidth: 480)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? Color.encorePink : Color.white.opacity(0.22),
                        style: StrokeStyle(lineWidth: 2, dash: [8, 6])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.white.opacity(isDropTargeted ? 0.08 : 0.04))
                    )
            )
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Import")
    }

    // MARK: - Helpers

    private func blockSpan(block: Block, items: [MixSchedule.Item]) -> (start: Double, end: Double) {
        let blockItems = items.filter { $0.blockID == block.id }
        if let first = blockItems.first, let last = blockItems.last {
            return (first.start, last.end)
        }
        return (block.plannedStart, block.plannedStart + 60)
    }

    private func momentStartTime(moment: Moment, manifest: Manifest, items: [MixSchedule.Item]) -> Double {
        // A moment's block is either its own (performances) or the block it lives in (e.g. a garba set).
        if let block = manifest.timeline.first(where: { $0.momentID == moment.id })
            ?? manifest.timeline.first(where: { $0.id == moment.blockID }) {
            return blockSpan(block: block, items: items).start
        }
        return 0
    }

    private func blockSegmentColor(block: Block, index: Int) -> Color {
        if let energy = block.energyTarget {
            let intensity = Double(min(max(energy, 1), 10)) / 10.0
            return index.isMultiple(of: 2)
                ? Color.encorePink.opacity(0.45 + 0.55 * intensity)
                : Color.purple.opacity(0.45 + 0.55 * intensity)
        }
        return index.isMultiple(of: 2) ? Color.encorePink.opacity(0.8) : Color.purple.opacity(0.8)
    }

    private func firstTrackArtURL(for block: Block, manifest: Manifest, packageURL: URL) -> URL? {
        guard let trackID = block.entries.first?.trackID,
              let artPath = manifest.tracks[trackID]?.art
        else { return nil }
        return packageURL.appending(path: artPath)
    }

    private func chooseFileToImport() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                try await model.library.importMix(at: url)
                importError = nil
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil)
            else { return }
            Task { @MainActor in
                do {
                    try await model.library.importMix(at: url)
                    importError = nil
                } catch {
                    importError = error.localizedDescription
                }
            }
        }
        return true
    }
}

#Preview {
    TonightView()
        .environment(AppModel())
        .frame(width: 1280, height: 820)
}
