import EncoreKit
import SwiftUI

// MARK: - Entry points

/// A song the host picked from Files, waiting to be analysed.
struct PickedSong: Identifiable {
    let id = UUID()
    let url: URL
}

/// A song the host picked from the bench list.
struct PickedBenchSong: Identifiable {
    let id: String
}

extension PhoneModel {
    /// Songs in the open file that no set plays. Reads the loaded engine, or the library's manifest before it loads.
    var benchSongs: [Track] {
        if engine.manifest != nil { return engine.benchTracks }
        return manifest.map(SongInsertion.bench(in:)) ?? []
    }
}

extension View {
    /// "Add Song…": set `isPresented` to true and the flow takes over (Files picker, then the Add Song sheet).
    /// In Remote for Mac mode it explains that songs are added on the Mac instead.
    /// Attached as a background so it never competes with another `fileImporter` on the same screen.
    func addSongFlow(isPresented: Binding<Bool>) -> some View {
        background { AddSongFlowHost(isPresented: isPresented) }
    }

    /// "Add from Bench…": set `isPresented` to true and the flow takes over (the bench list, then the Add Song sheet).
    func addFromBenchFlow(isPresented: Binding<Bool>) -> some View {
        background { AddFromBenchFlowHost(isPresented: isPresented) }
    }

    /// A short confirmation at the top ("Added “Song” — plays next"), driven by `PhoneModel.notice`.
    func noticeOverlay(topPadding: CGFloat = 8) -> some View {
        modifier(NoticeOverlay(topPadding: topPadding))
    }
}

/// Owns the audio file picker, the Add Song sheet and the Remote-mode note, off to the side of the real screen.
struct AddSongFlowHost: View {
    @Environment(PhoneModel.self) private var model
    @Binding var isPresented: Bool
    @State private var showPicker = false
    @State private var showMacNote = false
    @State private var picked: PickedSong?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: isPresented) { _, requested in
                guard requested else { return }
                isPresented = false
                if model.mode == .remote { showMacNote = true } else { showPicker = true }
            }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.audio]) { result in
                guard case .success(let url) = result else { return }
                // Let the picker finish dismissing before the sheet comes up.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    picked = PickedSong(url: url)
                }
            }
            .alert("Add songs on the Mac", isPresented: $showMacNote) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The Mac plays the party in Remote for Mac mode, so songs are added there.")
            }
            .sheet(item: $picked) { song in
                AddSongView(file: song.url)
                    .tint(.pink)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
    }
}

/// Owns the bench list and the Add Song sheet for a bench song, off to the side of the real screen.
struct AddFromBenchFlowHost: View {
    @Environment(PhoneModel.self) private var model
    @Binding var isPresented: Bool
    @State private var showList = false
    @State private var showMacNote = false
    @State private var picked: PickedBenchSong?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: isPresented) { _, requested in
                guard requested else { return }
                isPresented = false
                if model.mode == .remote {
                    showMacNote = true
                } else {
                    model.ensureLoaded()
                    showList = true
                }
            }
            .alert("Add songs on the Mac", isPresented: $showMacNote) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The Mac plays the party in Remote for Mac mode, so songs are added there.")
            }
            .sheet(isPresented: $showList) {
                BenchListView { id in
                    showList = false
                    // Let the list finish dismissing before the sheet comes up.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        picked = PickedBenchSong(id: id)
                    }
                }
                .tint(.pink)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $picked) { song in
                AddSongView(benchTrackID: song.id)
                    .tint(.pink)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
    }
}

/// The songs in the file that no set plays: title, artist, tempo, key and energy. Tap one to place it.
private struct BenchListView: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onPick: (String) -> Void
    @State private var search = ""

    private var songs: [Track] {
        let all = model.benchSongs
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(songs) { track in
                    Button {
                        onPick(track.id)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if !track.artist.isEmpty {
                                    Text(track.artist)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(Int(track.bpm.rounded())) BPM")
                                    .font(.footnote.monospacedDigit())
                                Text("\(track.camelot) · Energy \(track.energy)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(track.title), \(Int(track.bpm.rounded())) BPM, \(track.camelot), energy \(track.energy)")
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if songs.isEmpty {
                    if search.isEmpty {
                        ContentUnavailableView("The Bench Is Empty", systemImage: "tray",
                                               description: Text("Every song in this party is already in a set."))
                    } else {
                        ContentUnavailableView.search(text: search)
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search the bench")
            .navigationTitle("Add from Bench")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/// The confirmation banner. It is a floating layer, so it is the one piece of glass on screen while it shows.
struct NoticeOverlay: ViewModifier {
    @Environment(PhoneModel.self) private var model
    let topPadding: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let text = model.notice {
                    Label(text, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.horizontal, 20)
                        .padding(.top, topPadding)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .accessibilityElement(children: .combine)
                }
            }
            .animation(.spring(duration: 0.4), value: model.notice)
            .sensoryFeedback(.success, trigger: model.notice) { _, new in new != nil }
    }
}

// MARK: - Claude key and settings

/// The saved Anthropic key (Keychain) and the "let Claude choose" default. Never logged.
enum PhoneClaudeSettings {
    static let keyAccount = KeychainStore.anthropicAPIKeyAccount
    private static let chooseKey = "claude.choose-transitions"

    static var apiKey: String? {
        guard let key = KeychainStore.string(for: keyAccount)?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else { return nil }
        return key
    }

    static func saveKey(_ key: String?) {
        KeychainStore.set(key?.trimmingCharacters(in: .whitespacesAndNewlines), for: keyAccount)
    }

    /// On by default once a key is saved.
    static var choosesTransitions: Bool {
        get { UserDefaults.standard.object(forKey: chooseKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: chooseKey) }
    }
}

/// The "Claude" settings section (in the Mac tab's list): save or remove the key, and the default for Add Song.
struct ClaudeSettingsSection: View {
    @State private var hasKey = PhoneClaudeSettings.apiKey != nil
    @State private var draft = ""
    @State private var chooses = PhoneClaudeSettings.choosesTransitions

    var body: some View {
        Section {
            if hasKey {
                Label("API key saved", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
                Toggle("Let Claude choose transitions", isOn: $chooses)
                    .onChange(of: chooses) { _, value in PhoneClaudeSettings.choosesTransitions = value }
                Button("Remove Key", role: .destructive) {
                    PhoneClaudeSettings.saveKey(nil)
                    hasKey = false
                }
            } else {
                SecureField("Anthropic API key", text: $draft)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .onSubmit(save)
                Button("Save Key", action: save)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let url = URL(string: "https://console.anthropic.com/settings/keys") {
                Link(destination: url) {
                    Label("Get an API key", systemImage: "arrow.up.right.square")
                }
            }
        } header: {
            Text("Claude")
        } footer: {
            Text("Optional. With a key saved, Add Song can ask Claude to choose the transitions. Only the songs’ analysis (tempo, key, phrases) and titles are sent to Claude — never the audio.")
        }
    }

    private func save() {
        let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        PhoneClaudeSettings.saveKey(key)
        draft = ""
        hasKey = true
    }
}

// MARK: - Copy and analyse

/// A copy of the picked file in a temp folder (so iCloud and security scope are settled), with its analysis.
private struct StagedSong: Sendable {
    let url: URL
    let analyzed: AnalyzedTrack
}

private enum SongStaging {
    /// Copies `source` to a temp folder (waiting for iCloud downloads) and analyses the copy. Takes seconds.
    static func stageAndAnalyse(_ source: URL, id: String) throws -> StagedSong {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appending(path: "encore-add-song-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: source.lastPathComponent)
        do {
            let accessing = source.startAccessingSecurityScopedResource()
            defer { if accessing { source.stopAccessingSecurityScopedResource() } }
            var coordinationError: NSError?
            var copyError: Error?
            NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
                do { try fm.copyItem(at: readable, to: copy) } catch { copyError = error }
            }
            if let error = coordinationError ?? copyError { throw error }
            let analyzed = try TrackAnalyzer().analyze(url: copy, id: id)
            return StagedSong(url: copy, analyzed: analyzed)
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
    }
}

// MARK: - The sheet

/// Add Song: analyses the picked file, shows what it found, lets the host choose where it goes, and hot-swaps it
/// into the party (right after the playing song, or at the end of a set).
struct AddSongView: View {
    /// A picked file (analysed here) or a song already on the bench (no analysis).
    private enum Source {
        case file(URL)
        case bench(String)
    }

    private let source: Source

    @Environment(PhoneModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private enum Phase { case analysing, failed(String), ready }
    private enum PlacementChoice: Hashable { case bestSpot, playNext, endOf(String) }
    private enum PlanState { case none, ready(SongInsertion.Result), failed(String) }
    private enum ClaudeStatus: Equatable { case idle, asking, used, failed(String) }
    private struct ClaudePlan {
        var placement: SongInsertion.Placement
        var incoming: TransitionChoice?
        var outgoing: TransitionChoice?
    }
    private struct PlanKey: Equatable {
        var placement: SongInsertion.Placement?
        var title: String
        var artist: String
        var ready: Bool
        var claudeEnabled: Bool
    }
    private struct ClaudeKey: Equatable {
        var placement: SongInsertion.Placement?
        var enabled: Bool
        var ready: Bool
    }

    @State private var phase: Phase = .analysing
    @State private var analyzed: AnalyzedTrack?
    @State private var staged: URL?
    @State private var title = ""
    @State private var artist = ""
    @State private var choice: PlacementChoice = .playNext
    @State private var bestSpot: PlaybackEngine.BestSpot?
    /// When `bestSpot` was worked out, so the toast can say what time the song is due.
    @State private var bestSpotAt = Date()
    @State private var useClaude: Bool
    @State private var claude: ClaudePlan?
    @State private var claudeStatus: ClaudeStatus = .idle
    @State private var plan: PlanState = .none
    @State private var isAdding = false
    @State private var addError: String?
    private let hasKey: Bool

    init(file: URL) {
        source = .file(file)
        let key = PhoneClaudeSettings.apiKey
        hasKey = key != nil
        _useClaude = State(initialValue: key != nil && PhoneClaudeSettings.choosesTransitions)
    }

    init(benchTrackID: String) {
        source = .bench(benchTrackID)
        let key = PhoneClaudeSettings.apiKey
        hasKey = key != nil
        _useClaude = State(initialValue: key != nil && PhoneClaudeSettings.choosesTransitions)
    }

    // MARK: Derived

    private var engine: PlaybackEngine { model.engine }
    private var manifest: Manifest? { engine.manifest ?? model.manifest }
    private var file: URL? { if case .file(let url) = source { url } else { nil } }
    private var isBench: Bool { if case .bench = source { true } else { false } }
    private var fileTitle: String {
        switch source {
        case .file(let url): url.deletingPathExtension().lastPathComponent
        case .bench(let id): (engine.manifest ?? model.manifest)?.tracks[id]?.title ?? ""
        }
    }
    private var isReady: Bool { if case .ready = phase { true } else { false } }

    private var playNextPlacement: SongInsertion.Placement? { engine.playNextPlacement }

    /// Every set a song can go into (performances play exactly as cut).
    private var addableSets: [MixSet] { manifest?.orderedSets.filter { $0.kind != .performance } ?? [] }

    private func placement(for choice: PlacementChoice) -> SongInsertion.Placement? {
        switch choice {
        case .bestSpot: bestSpot?.placement
        case .playNext: playNextPlacement
        case .endOf(let id): .endOfSet(id)
        }
    }

    private var currentPlacement: SongInsertion.Placement? { placement(for: choice) }

    /// Play Next if something is playing, else the end of the set that's playing (or the first set).
    private var defaultChoice: PlacementChoice {
        if bestSpot != nil { return .bestSpot }
        if playNextPlacement != nil { return .playNext }
        if let id = engine.currentSetID, addableSets.contains(where: { $0.id == id }) { return .endOf(id) }
        return addableSets.first.map { .endOf($0.id) } ?? .playNext
    }

    private func songTitle(_ id: String) -> String { manifest?.tracks[id]?.title ?? "the playing song" }

    private func endOfLabel(_ set: MixSet) -> String {
        (manifest?.sets.count ?? 1) > 1 ? "End of \(set.name)" : "End of the mix"
    }

    private var planKey: PlanKey {
        PlanKey(placement: currentPlacement, title: title, artist: artist, ready: isReady, claudeEnabled: useClaude)
    }

    private var claudeKey: ClaudeKey {
        ClaudeKey(placement: currentPlacement, enabled: useClaude && hasKey, ready: isReady)
    }

    private var isAskingClaude: Bool { claudeStatus == .asking }

    private var canAdd: Bool {
        guard isReady, !isAdding, !isAskingClaude, case .ready = plan else { return false }
        return true
    }

    /// The analysed song with the host's edits to its title and artist.
    private func edited() -> AnalyzedTrack? {
        guard var result = analyzed else { return nil }
        // A bench song is already in the file: its title and artist stay as they are.
        if isBench { return result }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        result.track.title = name.isEmpty ? fileTitle : name
        result.track.artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    // MARK: Body

    var body: some View {
        VStack(spacing: 0) {
            switch phase {
            case .analysing: analysingView
            case .failed(let message): failedView(message)
            case .ready: readyView
            }
            bottomActions
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 12)
        }
        .task { await analyse() }
        .task(id: claudeKey) { await askClaude() }
        .task(id: planKey) { await updatePlan() }
        .onChange(of: playNextPlacement) { _, new in
            if new == nil, choice == .playNext { choice = defaultChoice }
        }
        .onDisappear { removeStaged() }
        .interactiveDismissDisabled(isAdding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Add Song")
    }

    // MARK: Phases

    private var analysingView: some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView()
                .controlSize(.large)
            Text("Analysing \(file?.lastPathComponent ?? fileTitle)…")
                .font(.headline)
                .multilineTextAlignment(.center)
            Text("Finding the tempo, beats, phrases and key. This takes a few seconds.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func failedView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Couldn’t Add This Song", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        }
    }

    private var readyView: some View {
        List {
            Section {
                songHeader
                statsRow
            }

            Section {
                if let spot = bestSpot {
                    placementRow(.bestSpot, title: "Best Spot", detail: spot.subtitle)
                }
                if case .after(let id, _) = playNextPlacement {
                    placementRow(.playNext, title: "Play Next", detail: "Right after “\(songTitle(id))”, mixed in live")
                }
                ForEach(addableSets) { set in
                    placementRow(.endOf(set.id), title: endOfLabel(set), detail: nil)
                }
                if playNextPlacement == nil, addableSets.isEmpty, bestSpot == nil {
                    Text("This party only has performance sets, which play exactly as cut, so songs can’t be added.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Where it goes")
            } footer: {
                Text(placementFooter)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                planRows
            } header: {
                Text("How it mixes")
            }

            if hasKey {
                Section {
                    Toggle("Let Claude choose", isOn: $useClaude)
                } footer: {
                    Text("Only the songs’ analysis (tempo, key, phrases) and titles are sent to Claude — never the audio.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let addError {
                Section {
                    Label(addError, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 12, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private var placementFooter: String {
        switch choice {
        case .bestSpot:
            "Goes where it fits the music best over the next 20 minutes, judged on key, tempo and energy."
        case .playNext:
            "Mixes in after the song that’s playing, with no gap. The song that was coming next follows it."
        case .endOf(let id):
            "Plays after the last song in \(manifest?.set(id: id)?.name ?? "the set"), in the planned order."
        }
    }

    // MARK: Song card

    private var songHeader: some View {
        HStack(spacing: 14) {
            LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    Image(systemName: "music.note")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                }
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                if isBench {
                    Text(title)
                        .font(.title3.bold())
                        .lineLimit(1)
                    if !artist.isEmpty {
                        Text(artist)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                } else {
                    TextField("Title", text: $title)
                        .font(.title3.bold())
                        .lineLimit(1)
                        .submitLabel(.done)
                    TextField("Artist", text: $artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .submitLabel(.done)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var statsRow: some View {
        let track = analyzed?.track
        return HStack(alignment: .top, spacing: 8) {
            stat(value: track.map { "\(Int($0.bpm.rounded()))" } ?? "–", label: "BPM")
            stat(value: track?.camelot ?? "–", label: track.map { $0.key.isEmpty ? "Key" : $0.key } ?? "Key")
            stat(value: track.map { "\($0.energy)" } ?? "–", label: "Energy")
            stat(value: track.map { ManifestSummary.clock($0.duration) } ?? "–", label: "Length")
        }
    }

    private func stat(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Placement

    private func placementRow(_ option: PlacementChoice, title: String, detail: String?) -> some View {
        let isSelected = choice == option
        return Button {
            choice = option
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(.primary)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Selected")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: Plan

    @ViewBuilder
    private var planRows: some View {
        switch plan {
        case .none:
            HStack(spacing: 10) {
                ProgressView()
                Text("Working out the mix…").foregroundStyle(.secondary)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
        case .ready(let result):
            Text(result.summary)
                .fixedSize(horizontal: false, vertical: true)
            if let incoming = result.incoming {
                transitionRow(heading: "Into this song", transition: incoming)
            }
            if let outgoing = result.outgoing {
                transitionRow(heading: "Out of this song", transition: outgoing)
            }
        }
        switch claudeStatus {
        case .idle:
            EmptyView()
        case .asking:
            HStack(spacing: 10) {
                ProgressView()
                Text("Asking Claude…").foregroundStyle(.secondary)
            }
        case .used:
            Label("Claude chose these transitions", systemImage: "sparkles")
                .font(.footnote)
                .foregroundStyle(.secondary)
        case .failed(let message):
            Label("Claude couldn’t choose: \(message) Using the automatic plan.", systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func transitionRow(heading: String, transition: EncoreKit.Transition) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(heading)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(transition.lengthBars > 0 ? "\(transition.technique.displayName) · \(transition.lengthBars) bars"
                 : transition.technique.displayName)
                .font(.body)
            if !transition.reason.isEmpty {
                Text(transition.reason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Bottom actions

    private var bottomActions: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button(role: .cancel) {
                    dismiss()
                } label: {
                    Text(isFailed ? "Close" : "Cancel")
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .tint(.primary)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(isAdding)

                if isReady {
                    Button(action: add) {
                        Group {
                            if isAdding {
                                ProgressView()
                            } else {
                                Text("Add Song").fontWeight(.semibold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .disabled(!canAdd)
                    .accessibilityLabel("Add Song")
                }
            }
        }
    }

    private var isFailed: Bool { if case .failed = phase { true } else { false } }

    // MARK: Work

    private func analyse() async {
        model.ensureLoaded()
        guard let manifest = engine.manifest ?? model.manifest else {
            phase = .failed("There’s no party loaded to add it to. Open a party first.")
            return
        }
        if case .bench(let benchID) = source {
            guard let track = manifest.tracks[benchID] else {
                phase = .failed("That song isn’t in this party any more.")
                return
            }
            analyzed = AnalyzedTrack(track: track)
            title = track.title
            artist = track.artist
            bestSpot = engine.bestSpot(for: track)
            bestSpotAt = Date()
            choice = defaultChoice
            phase = .ready
            return
        }
        guard let source = file else { return }
        let id = SongInsertion.uniqueID(for: fileTitle, in: manifest)
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try SongStaging.stageAndAnalyse(source, id: id)
            }.value
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: result.url.deletingLastPathComponent())
                return
            }
            staged = result.url
            analyzed = result.analyzed
            title = result.analyzed.track.title.isEmpty ? fileTitle : result.analyzed.track.title
            artist = result.analyzed.track.artist
            // Only the analysed song matters for the best spot, not the title edits.
            bestSpot = engine.bestSpot(for: result.analyzed.track)
            bestSpotAt = Date()
            choice = defaultChoice
            phase = .ready
        } catch {
            if Task.isCancelled { return }
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            phase = .failed("“\(source.lastPathComponent)” couldn’t be read as music. \(message)")
        }
    }

    private func updatePlan() async {
        guard isReady else { return }
        // Typing a title shouldn't rework the plan on every key.
        if case .none = plan {} else {
            try? await Task.sleep(for: .milliseconds(250))
            if Task.isCancelled { return }
        }
        refreshPlan()
    }

    /// Previews where the song would go and how it would mix, using Claude's choices when they're for this spot.
    private func refreshPlan() {
        guard let song = edited() else { return }
        guard let placement = currentPlacement else {
            plan = .failed("There’s nothing playing to follow. Choose the end of a set instead.")
            return
        }
        let picked = claude.flatMap { $0.placement == placement ? $0 : nil }
        do {
            plan = .ready(try engine.previewInsertion(song, placement: placement,
                                                      incomingChoice: picked?.incoming, outgoingChoice: picked?.outgoing))
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if picked != nil, let automatic = try? engine.previewInsertion(song, placement: placement,
                                                                           incomingChoice: nil, outgoingChoice: nil) {
                claude = nil
                claudeStatus = .failed(message)
                plan = .ready(automatic)
            } else {
                plan = .failed(message)
            }
        }
    }

    private func askClaude() async {
        claude = nil
        guard isReady, useClaude, hasKey else {
            claudeStatus = .idle
            return
        }
        guard let key = PhoneClaudeSettings.apiKey, let placement = currentPlacement, let manifest,
              let song = edited(), let set = manifest.set(id: placement.setID) else {
            claudeStatus = .idle
            return
        }
        claudeStatus = .asking
        let neighbours = SongInsertion.neighbours(in: manifest, placement: placement)
        // Live: the mix out of the playing song can't start before the engine has had time to prepare it.
        let isLive = neighbours.previous != nil && neighbours.previous?.id == engine.currentTrack?.id
        let notBeforeBar = isLive ? engine.liveNotBeforeBar : nil
        let maxStretch = manifest.rules.maxStretchPercent
        do {
            let advisor = ClaudeMixAdvisor(apiKey: key)
            let choices = try await advisor.choose(previous: neighbours.previous, new: song.track, next: neighbours.next,
                                                   setName: set.name, setKind: set.kind,
                                                   maxStretchPercent: maxStretch, notBeforeBar: notBeforeBar)
            if Task.isCancelled { return }
            claude = ClaudePlan(placement: placement, incoming: choices.incoming, outgoing: choices.outgoing)
            claudeStatus = .used
            refreshPlan()
        } catch {
            if Task.isCancelled { return }
            claude = nil
            claudeStatus = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            refreshPlan()
        }
    }

    private func add() {
        guard canAdd, let song = edited(), let placement = currentPlacement else { return }
        let staged = self.staged
        guard isBench || staged != nil else { return }
        isAdding = true
        addError = nil
        let picked = claude.flatMap { $0.placement == placement ? $0 : nil }
        func attempt(_ incoming: TransitionChoice?, _ outgoing: TransitionChoice?) throws -> SongInsertion.Result {
            if let staged {
                return try engine.addSong(from: staged, analyzed: song, placement: placement, incomingChoice: incoming, outgoingChoice: outgoing)
            }
            return try engine.addBenchSong(song.track.id, placement: placement, incomingChoice: incoming, outgoingChoice: outgoing)
        }
        do {
            let result: SongInsertion.Result
            do {
                result = try attempt(picked?.incoming, picked?.outgoing)
            } catch where picked != nil {
                // Claude's plan didn't fit at the last moment: fall back to the automatic one.
                result = try attempt(nil, nil)
            }
            let name = result.manifest.tracks[result.trackID]?.title ?? song.track.title
            switch placement {
            case .after where choice == .bestSpot:
                if let spot = bestSpot {
                    model.songAdded("Added “\(name)” — after \(spot.afterTitle), about \(spot.startClock(from: bestSpotAt))")
                } else {
                    model.songAdded("Added “\(name)”")
                }
            case .after:
                model.songAdded("Added “\(name)” — plays next")
            case .endOfSet(let id):
                let setName = (manifest?.sets.count ?? 1) > 1 ? (manifest?.set(id: id)?.name ?? "the set") : "the mix"
                model.songAdded("Added “\(name)” — end of \(setName)")
            }
            dismiss()
        } catch {
            addError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            isAdding = false
        }
    }

    private func removeStaged() {
        guard let staged else { return }
        try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
        self.staged = nil
    }
}

// MARK: - Best spot wording

private extension PlaybackEngine.BestSpot {
    /// "After “Song”, in about 6 min" (minutes rounded up) or "…in under a minute".
    var subtitle: String {
        let when = startsIn < 60 ? "in under a minute" : "in about \(Int((startsIn / 60).rounded(.up))) min"
        return "After “\(afterTitle)”, \(when)"
    }

    /// The wall-clock time it is due (short local time), counted from when the spot was worked out.
    func startClock(from computedAt: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: computedAt.addingTimeInterval(startsIn))
    }
}
