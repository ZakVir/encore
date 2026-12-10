import AppKit
import EncoreKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Request, settings and app-level plumbing

/// A song the host dropped on the window or picked with File › Add Song…. `preAnalyzed` skips the analysis
/// (used by the AddSong snapshot only).
struct AddSongRequest: Identifiable {
    /// Where the song comes from: a dropped/chosen file, a song already on the bench, or the bench list to pick from.
    enum Mode {
        case file(URL)
        case bench(String)
        case benchPicker
    }

    let id = UUID()
    let mode: Mode
    var preAnalyzed: AnalyzedTrack?

    init(url: URL, preAnalyzed: AnalyzedTrack? = nil) {
        mode = .file(url)
        self.preAnalyzed = preAnalyzed
    }

    init(mode: Mode) {
        self.mode = mode
    }

    var fileURL: URL? {
        if case .file(let url) = mode { return url }
        return nil
    }
}

/// The host's Claude settings: the API key lives in the Keychain store, the switch in UserDefaults.
enum ClaudeSettings {
    static let preferenceKey = "claude.chooseTransitions"

    static var apiKey: String? {
        let key = KeychainStore.string(for: KeychainStore.anthropicAPIKeyAccount)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return key?.isEmpty == false ? key : nil
    }

    /// On unless the host turned it off in Settings (only matters when a key is saved).
    static var choosesTransitions: Bool {
        UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true
    }
}

extension AppModel {
    static func isAudioFile(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .audio)
    }

    static func isMixFile(_ url: URL) -> Bool {
        [EncorePackage.fileExtension, EncorePackage.zippedExtension].contains(url.pathExtension.lowercased())
    }

    /// Opens the Add Song sheet for `url`, or says a party has to be open first.
    func beginAddSong(_ url: URL) {
        guard engine.manifest != nil else {
            presentAddSongAlert(title: "Open a party first", message: "Songs are added to the party that's open. Open one in Tonight, then add your song.")
            return
        }
        guard addSongRequest == nil else { return }
        addSongRequest = AddSongRequest(url: url)
    }

    /// File › Add Song… and the Add Song buttons.
    func chooseSongToAdd() {
        guard engine.manifest != nil else {
            presentAddSongAlert(title: "Open a party first", message: "Songs are added to the party that's open. Open one in Tonight, then add your song.")
            return
        }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a song to add to the party (MP3, M4A, WAV, FLAC or AIFF)."
        panel.prompt = "Add Song"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        beginAddSong(url)
    }

    /// File › Add from Bench… and the Add from Bench button: pick a song that no set plays yet, then place it.
    func chooseFromBench() {
        guard engine.manifest != nil else {
            presentAddSongAlert(title: "Open a party first", message: "Songs are added to the party that's open. Open one in Tonight, then add your song.")
            return
        }
        guard !engine.benchTracks.isEmpty else {
            presentAddSongAlert(title: "The bench is empty", message: "Every song in this party is already in a set.")
            return
        }
        guard addSongRequest == nil else { return }
        addSongRequest = AddSongRequest(mode: .benchPicker)
    }

    /// Files dropped on the window: a mix imports as before, an audio file opens Add Song. Returns whether it was used.
    func handleWindowDrop(_ urls: [URL]) -> Bool {
        if let mix = urls.first(where: Self.isMixFile) {
            Task {
                do { try await library.importMix(at: mix) } catch {
                    presentAddSongAlert(title: "Couldn't import the mix", message: error.localizedDescription)
                }
            }
            return true
        }
        let songs = urls.filter(Self.isAudioFile)
        guard let first = songs.first else { return false }
        beginAddSong(first)
        if songs.count > 1, addSongRequest != nil { toast = "Adding “\(first.deletingPathExtension().lastPathComponent)” — drop the others one at a time." }
        return true
    }

    private func presentAddSongAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}

// MARK: - The sheet

/// Add Song: analyses the dropped file, shows the song, where it goes and how it mixes in and out, then adds it live.
struct AddSongSheet: View {
    let request: AddSongRequest
    let engine: PlaybackEngine
    /// Called after the song went in, with the line for the toast.
    let onAdded: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    private enum Phase: Equatable {
        case picking
        case analysing
        case ready
        case failed(String)
    }

    private enum PlacementChoice: Hashable {
        case bestSpot
        case playNext
        case endOfSet(String)
    }

    private enum ClaudeStatus: Equatable {
        case idle
        case asking
        case fellBack(String)
    }

    private struct AdvisorChoices {
        var incoming: TransitionChoice?
        var outgoing: TransitionChoice?
    }

    private struct PlanKey: Hashable {
        var ready: Bool
        var selection: PlacementChoice
        var useClaude: Bool
    }

    @State private var phase: Phase
    @State private var analyzed: AnalyzedTrack?
    /// The bench song chosen in the list (bench-picker mode only).
    @State private var benchSelection: String?
    @State private var benchSearch = ""
    @State private var bestSpot: PlaybackEngine.BestSpot?
    /// When `bestSpot` was worked out, so the toast can say what time the song is due.
    @State private var bestSpotAt = Date()
    @State private var title = ""
    @State private var artist = ""
    @State private var selection: PlacementChoice
    @State private var useClaude: Bool
    @State private var claudeStatus: ClaudeStatus = .idle
    @State private var claudeChoices: [PlacementChoice: AdvisorChoices] = [:]
    @State private var activeChoices: AdvisorChoices?
    @State private var preview: SongInsertion.Result?
    @State private var planError: String?
    @State private var isAdding = false
    @State private var errorMessage: String?

    init(request: AddSongRequest, engine: PlaybackEngine, onAdded: @escaping (String) -> Void) {
        self.request = request
        self.engine = engine
        self.onAdded = onAdded
        if case .benchPicker = request.mode { _phase = State(initialValue: .picking) } else { _phase = State(initialValue: .analysing) }
        _selection = State(initialValue: engine.playNextPlacement != nil ? .playNext : Self.defaultSetChoice(engine))
        _useClaude = State(initialValue: ClaudeSettings.apiKey != nil && ClaudeSettings.choosesTransitions)
    }

    /// With nothing playing: the set the night is in, else the first set that takes songs.
    private static func defaultSetChoice(_ engine: PlaybackEngine) -> PlacementChoice {
        guard let manifest = engine.manifest else { return .playNext }
        let addable = manifest.sets.filter { $0.kind != .performance }
        if let current = engine.currentSet, current.kind != .performance { return .endOfSet(current.id) }
        return addable.first.map { .endOfSet($0.id) } ?? .playNext
    }

    // MARK: Derived

    private var manifest: Manifest? { engine.manifest }
    /// The bench song this sheet places, if it isn't a file.
    private var benchID: String? {
        switch request.mode {
        case .file: nil
        case .bench(let id): id
        case .benchPicker: benchSelection
        }
    }
    private var isBench: Bool { benchID != nil || request.fileURL == nil }
    private var fallbackTitle: String { request.fileURL?.deletingPathExtension().lastPathComponent ?? analyzed?.track.title ?? "" }
    private var fileName: String { request.fileURL?.lastPathComponent ?? analyzed?.track.title ?? "" }
    private var hasAPIKey: Bool { ClaudeSettings.apiKey != nil }
    private var addableSets: [MixSet] { manifest?.sets.filter { $0.kind != .performance } ?? [] }

    private var playNextTitle: String? {
        guard case .after(let trackID, _) = engine.playNextPlacement else { return nil }
        return manifest?.tracks[trackID]?.title
    }

    private var placement: SongInsertion.Placement? {
        switch selection {
        case .bestSpot: bestSpot?.placement
        case .playNext: engine.playNextPlacement
        case .endOfSet(let id): .endOfSet(id)
        }
    }

    private var targetSet: MixSet? {
        guard let placement else { return nil }
        return manifest?.set(id: placement.setID)
    }

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The analysed song with the host's title and artist edits.
    private var edited: AnalyzedTrack? {
        guard var result = analyzed else { return nil }
        // A bench song is already in the file: its title and artist stay as they are.
        if isBench { return result }
        result.track.title = cleanTitle.isEmpty ? fallbackTitle : cleanTitle
        result.track.artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    private var planKey: PlanKey { PlanKey(ready: phase == .ready, selection: selection, useClaude: useClaude && hasAPIKey) }

    private var canAdd: Bool {
        phase == .ready && preview != nil && planError == nil && claudeStatus != .asking && !isAdding && !cleanTitle.isEmpty
    }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            switch phase {
            case .picking:
                benchPicker
            case .analysing:
                analysingPanel
            case .failed(let message):
                failedPanel(message)
            case .ready:
                songCard
                placementSection
                transitionsSection
            }

            buttons
        }
        .padding(24)
        .frame(width: 540)
        .task { await analyse() }
        .task(id: benchSelection) { await analyseBenchSelection() }
        .task(id: planKey) { await refreshPlan() }
        .task(id: title + "\u{1F}" + artist) {
            // Edits change the names in the plan; wait for a pause in typing.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, phase == .ready, claudeStatus != .asking else { return }
            computePreview(with: activeChoices)
        }
        .alert("Couldn't add the song", isPresented: Binding { errorMessage != nil } set: { if !$0 { errorMessage = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(phase == .picking ? "Add from Bench" : "Add Song")
                .font(.title2.bold())
            Text(phase == .picking ? "Songs in this file that no set plays yet." : (isBench ? "From the bench: \(fileName)" : fileName))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    // MARK: Analysing and failure

    private var analysingPanel: some View {
        HStack(spacing: 14) {
            ProgressView()
                .controlSize(.regular)
            VStack(alignment: .leading, spacing: 2) {
                Text("Analysing \(fileName)…")
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("Finding the tempo, beats, phrases and key. This takes a few seconds.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
    }

    private func failedPanel(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Couldn't read this song")
                    .font(.body.weight(.medium))
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
    }

    // MARK: Song card

    private var songCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if isBench {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.title3.bold())
                        .lineLimit(1)
                    if !artist.isEmpty {
                        Text(artist)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            } else {
                HStack(spacing: 12) {
                    field("Title", text: $title, prompt: "Song title")
                    field("Artist", text: $artist, prompt: "Artist")
                }
            }

            if let track = analyzed?.track {
                HStack(alignment: .top, spacing: 12) {
                    statTile("Tempo", value: "\(Int(track.bpm.rounded())) BPM")
                    statTile("Key", value: track.key.isEmpty ? track.camelot : track.key, detail: track.key.isEmpty ? nil : "Camelot \(track.camelot)")
                    statTile("Energy", value: "\(track.energy) of 10")
                    statTile("Length", value: ManifestSummary.clock(track.duration))
                }

                if !track.vocalActivity.isEmpty || track.bpmConfidence < 0.6 {
                    Label(estimateNote(track), systemImage: "waveform.badge.magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
    }

    private func estimateNote(_ track: Track) -> String {
        track.bpmConfidence < 0.6
            ? "Estimated: the tempo and vocal parts are best guesses for this song. Give the mix-in a listen."
            : "Estimated: vocal parts are worked out from the audio, so they can be a little off."
    }

    private func field(_ label: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(label, text: text, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.background.opacity(0.6), in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.quaternary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statTile(_ label: String, value: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail ?? " ")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Where it goes

    private var placementSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Where It Goes")
                .font(.subheadline.weight(.semibold))

            if engine.playNextPlacement == nil, addableSets.isEmpty, bestSpot == nil {
                Text("None of this party's sets take extra songs. A performance plays exactly as cut.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if let spot = bestSpot {
                placementRow(.bestSpot, title: "Best Spot", subtitle: spot.subtitle)
            }
            if engine.playNextPlacement != nil {
                placementRow(.playNext, title: "Play Next",
                             subtitle: playNextTitle.map { "Right after \($0), mixed in live" })
            }
            ForEach(addableSets) { set in
                placementRow(.endOfSet(set.id), title: "End of \(set.name)",
                             subtitle: set.id == engine.currentSetID ? "The set that's playing now" : set.kind.displayName)
            }
        }
    }

    private func placementRow(_ choice: PlacementChoice, title: String, subtitle: String?) -> some View {
        Button {
            selection = choice
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: selection == choice ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selection == choice ? Color.encorePink : Color.secondary)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.body.weight(.semibold))
                if let subtitle {
                    Text("· \(subtitle)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(AddSongRowButtonStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(selection == choice ? .isSelected : [])
    }

    // MARK: Transitions

    private var transitionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("Transitions")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if hasAPIKey {
                    Toggle("Let Claude choose", isOn: $useClaude)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(.encorePink)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                if claudeStatus == .asking {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Asking Claude…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                } else if let planError {
                    Label(planError, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let preview {
                    Text(preview.summary)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    if preview.incoming == nil, preview.outgoing == nil {
                        Text("Nothing around it yet, so there's nothing to mix with.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let incoming = preview.incoming {
                        transitionRow(label: "In", icon: "arrow.down.right", transition: incoming, manifest: preview.manifest)
                    }
                    if let outgoing = preview.outgoing {
                        transitionRow(label: "Out", icon: "arrow.up.right", transition: outgoing, manifest: preview.manifest)
                    }
                } else {
                    Text("Pick a spot to see the plan.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if case .fellBack(let message) = claudeStatus {
                    Label("Claude couldn't help (\(message)). Using the automatic plan.", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
        }
    }

    private func transitionRow(label: String, icon: String, transition: EncoreKit.Transition, manifest: Manifest) -> some View {
        let from = manifest.tracks[transition.from]?.title ?? transition.from
        let to = manifest.tracks[transition.to]?.title ?? transition.to
        let bars = transition.lengthBars
        let reason: String? = transition.reason
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Color.encorePink)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(label)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text("\(transition.technique.displayName) · \(bars) \(bars == 1 ? "bar" : "bars")")
                        .font(.callout.weight(.medium))
                }
                Text("\(from) bar \(transition.outBar) → \(to) bar \(transition.inBar)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let reason, !reason.isEmpty {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack {
            Spacer()
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button("Cancel") { dismiss() }
                        .buttonStyle(.glass)
                        .keyboardShortcut(.cancelAction)

                    if case .benchPicker = request.mode, benchSelection != nil {
                        Button("Back") { backToBench() }
                            .buttonStyle(.glass)
                            .disabled(isAdding)
                    }

                    if phase == .ready {
                        Button {
                            add()
                        } label: {
                            if isAdding {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Add Song")
                            }
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.encorePink)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canAdd)
                    }
                }
            }
        }
    }

    private var isFailed: Bool {
        if case .failed = phase { return true }
        return false
    }

    // MARK: Work

    private func analyse() async {
        if let pre = request.preAnalyzed {
            apply(pre)
            return
        }
        guard let manifest = engine.manifest else {
            phase = .failed("Open a party first.")
            return
        }
        guard let url = request.fileURL else {
            // A bench song needs no analysis; the picker mode waits for a choice.
            if case .bench(let id) = request.mode { chooseBench(id) }
            return
        }
        let id = SongInsertion.uniqueID(for: url.deletingPathExtension().lastPathComponent, in: manifest)
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try TrackAnalyzer().analyze(url: url, id: id)
            }.value
            apply(result)
        } catch {
            if !Task.isCancelled { phase = .failed(error.localizedDescription) }
        }
    }

    private func apply(_ result: AnalyzedTrack) {
        analyzed = result
        title = result.track.title.isEmpty ? fallbackTitle : result.track.title
        artist = result.track.artist
        // Only the analysed song matters for the best spot, not the title edits.
        bestSpot = engine.bestSpot(for: result.track)
        bestSpotAt = Date()
        if bestSpot != nil { selection = .bestSpot }
        phase = .ready
    }

    /// A bench song picked from the list (or given up front): no analysis, it is already in the file.
    private func chooseBench(_ id: String) {
        guard let track = engine.manifest?.tracks[id] else {
            phase = .failed("That song isn't in this party any more.")
            return
        }
        claudeChoices = [:]
        activeChoices = nil
        preview = nil
        planError = nil
        claudeStatus = .idle
        selection = engine.playNextPlacement != nil ? .playNext : Self.defaultSetChoice(engine)
        apply(AnalyzedTrack(track: track))
    }

    private func analyseBenchSelection() async {
        guard case .benchPicker = request.mode, let id = benchSelection else { return }
        chooseBench(id)
    }

    private func backToBench() {
        benchSelection = nil
        analyzed = nil
        bestSpot = nil
        preview = nil
        planError = nil
        claudeChoices = [:]
        activeChoices = nil
        claudeStatus = .idle
        phase = .picking
    }

    /// Plans the song in and out for the chosen spot, asking Claude first when that's on.
    private func refreshPlan() async {
        let placement = self.placement
        let manifest = self.manifest
        guard phase == .ready, let placement, let manifest, let song = edited else {
            preview = nil
            planError = phase == .ready ? "That spot isn't playing a song right now. Pick another." : nil
            return
        }
        claudeStatus = .idle
        var choices: AdvisorChoices?
        if useClaude, let key = ClaudeSettings.apiKey {
            if let cached = claudeChoices[selection] {
                choices = cached
            } else {
                claudeStatus = .asking
                do {
                    let spot = SongInsertion.neighbours(in: manifest, placement: placement)
                    let set = manifest.set(id: placement.setID)
                    let advisor = ClaudeMixAdvisor(apiKey: key)
                    let answer = try await advisor.choose(
                        previous: spot.previous, new: song.track, next: spot.next,
                        setName: set?.name ?? "", setKind: set?.kind ?? .custom,
                        maxStretchPercent: manifest.rules.maxStretchPercent,
                        notBeforeBar: selection == .playNext ? engine.liveNotBeforeBar : nil)
                    let picked = AdvisorChoices(incoming: answer.incoming, outgoing: answer.outgoing)
                    claudeChoices[selection] = picked
                    choices = picked
                    claudeStatus = .idle
                } catch {
                    // A newer pick cancelled this one: leave the state to it.
                    if Task.isCancelled { return }
                    claudeStatus = .fellBack(error.localizedDescription)
                }
            }
        }
        activeChoices = choices
        computePreview(with: choices)
    }

    private func computePreview(with choices: AdvisorChoices?) {
        let placement = self.placement
        guard let placement, let song = edited else { return }
        do {
            preview = try engine.previewInsertion(song, placement: placement,
                                                  incomingChoice: choices?.incoming, outgoingChoice: choices?.outgoing)
            planError = nil
        } catch {
            preview = nil
            planError = error.localizedDescription
        }
    }

    private func add() {
        let placement = self.placement
        guard let placement, let song = edited, canAdd else { return }
        isAdding = true
        do {
            if let url = request.fileURL {
                _ = try engine.addSong(from: url, analyzed: song, placement: placement,
                                       incomingChoice: activeChoices?.incoming, outgoingChoice: activeChoices?.outgoing)
            } else {
                _ = try engine.addBenchSong(song.track.id, placement: placement,
                                            incomingChoice: activeChoices?.incoming, outgoingChoice: activeChoices?.outgoing)
            }
            let name = song.track.title
            switch selection {
            case .bestSpot:
                if let spot = bestSpot {
                    onAdded("Added “\(name)” — after \(spot.afterTitle), about \(spot.startClock(from: bestSpotAt))")
                } else {
                    onAdded("Added “\(name)”")
                }
            case .playNext: onAdded("Added “\(name)” — plays next")
            case .endOfSet: onAdded("Added “\(name)” — at the end of \(targetSet?.name ?? "the set")")
            }
            dismiss()
        } catch {
            isAdding = false
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Bench list

extension AddSongSheet {
    /// The bench songs, filtered by the search field.
    fileprivate var benchMatches: [Track] {
        let all = engine.benchTracks
        let query = benchSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query) }
    }

    @ViewBuilder
    fileprivate var benchPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search the bench", text: $benchSearch)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.background.opacity(0.6), in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.quaternary))

            let matches = benchMatches
            if matches.isEmpty {
                Text(benchSearch.isEmpty ? "The bench is empty." : "No bench songs match “\(benchSearch)”.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(matches) { track in
                            benchRow(track)
                            if track.id != matches.last?.id { Divider() }
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
    }

    private func benchRow(_ track: Track) -> some View {
        Button {
            benchSelection = track.id
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Text("\(Int(track.bpm.rounded())) BPM · \(track.camelot) · Energy \(track.energy)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.encorePink)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
        }
        .buttonStyle(AddSongRowButtonStyle())
        .accessibilityLabel("\(track.title), \(Int(track.bpm.rounded())) BPM, \(track.camelot), energy \(track.energy)")
    }
}

// MARK: - Best spot wording

extension PlaybackEngine.BestSpot {
    /// "After “Song”, in about 6 min" (minutes rounded up) or "…in under a minute".
    fileprivate var subtitle: String {
        let when = startsIn < 60 ? "in under a minute" : "in about \(Int((startsIn / 60).rounded(.up))) min"
        return "After “\(afterTitle)”, \(when)"
    }

    /// The wall-clock time it is due (short local time), counted from when the spot was worked out.
    fileprivate func startClock(from computedAt: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: computedAt.addingTimeInterval(startsIn))
    }
}

/// A plain row that dims while pressed.
private struct AddSongRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 3)
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}
