import EncoreKit
import SwiftUI

@main
struct EncoreMacApp: App {
    @NSApplicationDelegateAdaptor(EncoreAppDelegate.self) private var appDelegate
    @State private var model = AppModel()
    @Environment(\.openWindow) private var openWindow

    private var library: LibraryStore { model.library }
    private var engine: PlaybackEngine { model.engine }

    var body: some Scene {
        WindowGroup("Encore") {
            Group {
                if let snapshot = DebugSnapshot.requested {
                    // Screen comparison harness (TODO.md › M9): render one screen, capture the window, quit.
                    DebugSnapshot.view(for: snapshot.screen, model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .task {
                            NSApp.windows.first?.setFrame(CGRect(origin: CGPoint(x: 0, y: 40), size: snapshot.size), display: true)
                            FileHandle.standardError.write(Data("[snap] task started\n".utf8))
                            await library.rescan()
                            try? await Task.sleep(for: .seconds(DebugSnapshot.settleSeconds(for: snapshot.screen)))
                            if let w = NSApp.windows.first(where: { $0.frame.width > 300 && $0.toolbar != nil }) {
                                FileHandle.standardError.write(Data("[snap] before \(w.frame.size) min \(w.minSize) contentMin \(w.contentMinSize)\n".utf8))
                                w.setFrame(CGRect(origin: CGPoint(x: 0, y: 40), size: snapshot.size), display: true)
                                try? await Task.sleep(for: .milliseconds(700))
                            }
                            FileHandle.standardError.write(Data("[snap] windows: \(NSApp.windows.map { "\($0.title) \(Int($0.frame.width))x\(Int($0.frame.height))" })\n".utf8))
                            if let window = NSApp.keyWindow ?? NSApp.windows.first { DebugSnapshot.capture(window: window, to: snapshot.out) }
                        }
                } else {
                    MacRootView()
                        .task {
                            await library.rescan()
                            library.startWatching()
                            // Debug: `-autoplay` opens Stage on the first party and plays (used for end-to-end tests).
                            if CommandLine.arguments.contains("-autoplay"), let party = library.parties.first {
                                model.openStage(party)
                                let args = CommandLine.arguments
                                if let i = args.firstIndex(of: "-seek"), i + 1 < args.count, let t = Double(args[i + 1]) { model.engine.cue(at: t) }
                                model.engine.play()
                            }
                        }
                        .frame(minWidth: 640, minHeight: 440)
                }
            }
            .environment(library)
            .environment(model)
            .onAppear { appDelegate.model = model }
        }
        .commands { EncoreCommands(model: model) }

        Window("New Party Brief", id: "new-brief") {
            NewPartyBriefView(saveFolder: library.briefsFolder)
                .frame(minWidth: 640, minHeight: 720)
        }

        Window("Party Night Guide", id: "guide") {
            HelpDocumentView(resource: "PARTY_NIGHT_GUIDE")
        }

        Window("Encore Updates", id: "updater") {
            UpdaterView()
                .onAppear { AppUpdater.shared.check() }
        }
        .windowResizability(.contentSize)

        Window("Format Spec", id: "format-spec") {
            HelpDocumentView(resource: "MIX_FORMAT_SPEC")
        }

        MenuBarExtra("Encore", systemImage: engine.mic.isOn ? "mic.fill" : "music.note.list") {
            MenuBarMiniPlayer(nowPlaying: engine.currentTrack, nextTrack: engine.nextTrack,
                              countdown: menuBarCountdown,
                              progress: engine.currentTrack.map { engine.trackPosition / max($0.duration, 1) } ?? 0,
                              isPlaying: engine.isPlaying, isMicOn: engine.mic.isOn,
                              onTogglePlayPause: engine.togglePlayPause, onToggleMic: model.toggleMic,
                              onSkipTo: { model.mode = .nowPlaying; model.showSkipPicker = true },
                              artURL: engine.currentTrack?.art.flatMap { model.stageParty?.url.appending(path: $0) },
                              setName: menuBarSetName, nextSetName: menuBarNextSetName,
                              isHoldingForSet: engine.holdingForSetID != nil,
                              onNextSet: { engine.goToNextSet() })
                .padding()
                .frame(width: 320)
        }
        .menuBarExtraStyle(.window)

        Settings {
            EncoreSettingsView(libraryRoot: library.root,
                               backupMixURL: (model.stageParty ?? library.parties.first)?.url.appending(path: "backup/full_mix.m4a"))
        }
    }

    /// Set names only for events with more than one set.
    private var menuBarSetName: String? {
        engine.manifest?.hasSets == true ? engine.currentSet?.name : nil
    }

    private var menuBarNextSetName: String? {
        guard engine.manifest?.hasSets == true, let id = engine.nextSetID else { return nil }
        return engine.manifest?.set(id: id)?.name
    }

    private var menuBarCountdown: String {
        if engine.mic.isOn { return "Mic on · music paused · \(ManifestSummary.clock(engine.micSeconds))" }
        guard let status = engine.transitionStatus else { return engine.package == nil ? "Not playing" : "" }
        return "\(status.transition.technique.displayName) in \(ManifestSummary.clock(status.secondsUntil))"
    }
}

/// The menu bar (B2.9).
struct EncoreCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { openWindow(id: "updater") }
        }
        CommandGroup(replacing: .newItem) {
            Button("New Party Brief…") { openWindow(id: "new-brief") }
                .keyboardShortcut("n")
            Button("Open Mix…") { openMix() }
                .keyboardShortcut("o")
            Button("Import Mix…") { openMix() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Add Song…") { model.chooseSongToAdd() }
                .keyboardShortcut("a", modifiers: [.command, .shift])
            Button("Add from Bench…") { model.chooseFromBench() }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(model.engine.benchTracks.isEmpty)
            Divider()
            Button("Save") { model.saveDocument() }
                .keyboardShortcut("s")
                .disabled(!model.documentEdited)
            Button("Save As…") { model.saveDocumentAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(model.documentURL == nil)
            Button("Revert to Saved") { model.revertDocument() }
                .disabled(!model.documentEdited)
            Divider()
            Button("Show Library Folder") { NSWorkspace.shared.open(model.library.root) }
            Button("Copy Mixing Prompt") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(PartyBrief().mixingPrompt(), forType: .string)
            }
            Menu("Export") {
                Button("Backup Mix") { renderBackup() }
                Button("Encore Archive (.encorez)") { exportArchive() }
                Menu("Set as Audio (.m4a)") {
                    ForEach(exportableSets, id: \.id) { set in
                        Button(set.name) { exportSetAudio(set) }
                    }
                }
            }
            .disabled(model.stageParty == nil)
            Button("Validate Mix") { validateMix() }
            Button("Re-render Changes") { renderBackup() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
        CommandMenu("Mix") {
            Button("Check Every Transition") { send(.checkEveryTransition) }
                .keyboardShortcut("k")
            Menu("Change Transition Style") {
                ForEach(Technique.allCases, id: \.self) { technique in
                    Button(technique.displayName) { send(.changeStyle(technique)) }
                }
            }
            Button("Lock Transition") { send(.toggleLock) }
                .keyboardShortcut("l")
            Button("Swap With Next Song") { send(.swapWithNext) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Button("Reset to Original Plan") { send(.resetToOriginalPlan) }
        }
        CommandMenu("Playback") {
            Button(model.engine.isPlaying ? "Pause" : "Play") { model.engine.togglePlayPause() }
                .keyboardShortcut(.space, modifiers: [])
            Button(model.engine.mic.isOn ? model.engine.mic.buttonTitle : "Mic On") { model.toggleMic() }
                .keyboardShortcut("m", modifiers: [])
            Button("Skip To…") { model.mode = .nowPlaying; model.showSkipPicker = true }
                .keyboardShortcut(.rightArrow, modifiers: .command)
            Button("Cancel Skip") { model.engine.cancelSkip() }
                .keyboardShortcut(.escape, modifiers: [])
                .disabled(model.engine.pendingSkip == nil)
            Button("Undo \(model.engine.transitionUndo.last?.label ?? "Live Change")") { model.engine.undoTransitionEdit() }
                .disabled(model.engine.transitionUndo.isEmpty)
            Divider()
            // Encore's own volume. The keyboard's volume keys stay with the Mac.
            Button("Volume Up") { model.engine.volume = VolumeControl.stepped(model.engine.volume, up: true) }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(model.engine.volume >= 1)
            Button("Volume Down") { model.engine.volume = VolumeControl.stepped(model.engine.volume, up: false) }
                .keyboardShortcut(.downArrow, modifiers: .command)
                .disabled(model.engine.volume <= 0)
            Divider()
            Menu("Review Speed") {
                ForEach(PlaybackEngine.reviewSpeeds, id: \.self) { speed in
                    Button(ReviewSpeedControl.label(speed) + (model.engine.reviewSpeed == speed ? "  ✓" : "")) {
                        model.engine.setReviewSpeed(speed)
                    }
                }
            }
            Button("Jump to Next Mix (−10 s)") { model.engine.jumpToNextTransition() }
                .disabled(model.engine.currentItem == nil || model.engine.mic.isOn)
            Button("Next Set") { model.engine.goToNextSet() }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .shift])
                .disabled(model.engine.nextSetID == nil)
            Divider()
            Button("Play Backup Mix") { playBackupMix() }
                .keyboardShortcut("b", modifiers: [.command, .option])
        }
        CommandGroup(before: .sidebar) {
            ForEach(MacMode.allCases) { mode in
                Button(mode.rawValue) { model.mode = mode }
                    .keyboardShortcut(mode.shortcut, modifiers: .command)
            }
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("Party Night Guide") { openWindow(id: "guide") }
            Button("Format Spec") { openWindow(id: "format-spec") }
        }
    }

    /// Mix commands act on the transition selected in Studio.
    private func send(_ request: StudioRequest) {
        model.mode = .studio
        model.studioRequest = request
    }

    private func openMix() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(exportedAs: "app.encore.mix"), .init(exportedAs: "app.encore.mix-zipped")]
        panel.treatsFilePackagesAsDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { try? await model.library.importMix(at: url) }
    }

    private func renderBackup() {
        guard let party = model.stageParty ?? model.library.parties.first else { return }
        Task.detached {
            guard let package = try? EncorePackage.loadWorking(from: party.url),
                  let output = try? MixRenderer().renderMix(package: package) else { return }
            try? AudioIO.writeAAC(output.channels, sampleRate: output.sampleRate, to: package.resolve("backup/full_mix.m4a"))
        }
    }

    /// File › Validate Mix: checks the open party and reports in an alert.
    private func validateMix() {
        guard let party = model.stageParty ?? model.library.parties.first else {
            showAlert(title: "Validate Mix", message: "Open a mix first.")
            return
        }
        // Validate the file on disk (not the cached manifest) so edits made in Studio are checked.
        let report = Validator.validate(package: party.url)
        showAlert(title: report.isValid ? "\(party.name): Valid" : "\(party.name): Needs Attention",
                  message: report.readableText, style: report.isValid ? .informational : .warning)
    }

    /// Playback › Play Backup Mix: only if a backup has been rendered.
    private func playBackupMix() {
        guard let party = model.stageParty ?? model.library.parties.first else {
            showAlert(title: "No Mix Open", message: "Open a mix first.")
            return
        }
        let backup = party.url.appending(path: "backup/full_mix.m4a")
        // With several sets the backup plays each song from its own file, so no recording is needed.
        guard party.manifest?.hasSets == true || FileManager.default.fileExists(atPath: backup.path(percentEncoded: false)) else {
            showAlert(title: "No backup mix yet",
                      message: "Render one first: use Studio › Re-render, or File › Re-render Changes. Then Play Backup Mix will work.",
                      style: .warning)
            return
        }
        guard model.engine.package?.url == party.url else {
            showAlert(title: "Open the mix in Now Playing first",
                      message: "Open “\(party.name)” in Now Playing, then choose Play Backup Mix.",
                      style: .warning)
            return
        }
        model.engine.playBackupMix()
    }

    private func showAlert(title: String, message: String, style: NSAlert.Style = .informational) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = style
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private var exportableSets: [MixSet] {
        guard let party = model.stageParty, let package = try? EncorePackage.loadWorking(from: party.url) else { return [] }
        return package.manifest.sets
    }

    private func exportSetAudio(_ set: MixSet) {
        guard let party = model.stageParty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Audio]
        panel.nameFieldStringValue = set.name + ".m4a"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let setID = set.id, name = set.name
        Task.detached(priority: .userInitiated) {
            do {
                let package = try EncorePackage.loadWorking(from: party.url)
                let output = try MixRenderer().renderSet(package: package, setID: setID)
                try? FileManager.default.removeItem(at: url)
                try AudioIO.writeAAC(output.channels, sampleRate: output.sampleRate, to: url)
                let minutes = Int(output.duration) / 60, seconds = Int(output.duration) % 60
                await MainActor.run {
                    showAlert(title: "Exported \"\(name)\"", message: "\(minutes):\(String(format: "%02d", seconds)) saved to \(url.lastPathComponent).", style: .informational)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            } catch {
                await MainActor.run { showAlert(title: "Couldn't export \"\(name)\"", message: error.localizedDescription, style: .warning) }
            }
        }
    }

    private func exportArchive() {
        guard let party = model.stageParty else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = party.url.deletingPathExtension().lastPathComponent + ".encorez"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? ZipArchive.pack(package: party.url, to: url)
    }
}

/// Help › Party Night Guide and Format Spec, rendered from the bundled Markdown.
struct HelpDocumentView: View {
    let resource: String

    private enum Block {
        case heading(Int, String)
        case bullet(String, indent: Int)
        case paragraph(String)
        case code(String)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    row(block)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 720, alignment: .leading)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 560, minHeight: 600)
    }

    @ViewBuilder
    private func row(_ block: Block) -> some View {
        switch block {
        case .heading(1, let text):
            Text(inline(text)).font(.largeTitle.bold()).padding(.top, 4)
        case .heading(2, let text):
            Text(inline(text)).font(.title2.bold()).padding(.top, 14)
        case .heading(_, let text):
            Text(inline(text)).font(.headline).padding(.top, 6)
        case .bullet(let text, let indent):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•").foregroundStyle(.secondary)
                Text(inline(text))
            }
            .padding(.leading, CGFloat(indent) * 18)
        case .paragraph(let text):
            Text(inline(text)).font(.body)
        case .code(let text):
            Text(text)
                .font(.system(.callout, design: .monospaced))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }

    private var blocks: [Block] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [.paragraph("Not found.")] }
        var result: [Block] = []
        var code: [String]?
        for raw in text.components(separatedBy: .newlines) {
            if raw.hasPrefix("```") {
                if let lines = code { result.append(.code(lines.joined(separator: "\n"))); code = nil } else { code = [] }
                continue
            }
            if code != nil { code?.append(raw); continue }
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("### ") {
                result.append(.heading(3, String(trimmed.dropFirst(4))))
            } else if trimmed.hasPrefix("## ") {
                result.append(.heading(2, String(trimmed.dropFirst(3))))
            } else if trimmed.hasPrefix("# ") {
                result.append(.heading(1, String(trimmed.dropFirst(2))))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                let leading = raw.prefix { $0 == " " }.count
                result.append(.bullet(String(trimmed.dropFirst(2)), indent: leading / 2))
            } else if trimmed.hasPrefix("|") {
                // Tables: show as plain monospaced rows, skipping the divider row.
                if trimmed.allSatisfy({ "|-: ".contains($0) }) { continue }
                result.append(.code(trimmed))
            } else {
                result.append(.paragraph(trimmed))
            }
        }
        if let lines = code { result.append(.code(lines.joined(separator: "\n"))) }
        return result
    }
}

// MARK: Library (B2.1)

enum SidebarItem: Hashable {
    case party(URL)
    case allSongs, shoppingList, needsReview
}

struct LibraryView: View {
    @Environment(LibraryStore.self) private var library
    @State private var selection: SidebarItem?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Parties") {
                    ForEach(library.parties) { party in
                        Label(party.name, systemImage: party.loadError == nil ? "music.note.list" : "exclamationmark.triangle")
                            .tag(SidebarItem.party(party.url))
                    }
                }
                Section("Library") {
                    Label("All Songs", systemImage: "music.note").tag(SidebarItem.allSongs)
                    Label("Shopping List", systemImage: "cart").tag(SidebarItem.shoppingList)
                    Label("Needs Review", systemImage: "eye").tag(SidebarItem.needsReview)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
            .safeAreaInset(edge: .bottom) {
                Label(library.isScanning ? "Checking folder…" : "Watching Encore folder", systemImage: "folder")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 12)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 10)
            }
        } detail: {
            switch selection {
            case .party(let url):
                if let party = library.parties.first(where: { $0.url == url }) {
                    PartyDetailView(party: party)
                } else {
                    ContentUnavailableView("Party Not Found", systemImage: "questionmark.folder")
                }
            case .shoppingList:
                ShoppingListScreen(parties: library.parties)
            case .allSongs, .needsReview:
                ContentUnavailableView("Coming in M3", systemImage: "hammer",
                                       description: Text("The song library arrives with auto-import."))
            case nil:
                EmptyLibraryView()
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await library.rescan() } }
                    .help("Rescan the Encore folder")
            }
        }
        .overlay(alignment: .top) {
            if let toast = library.toast {
                Label(toast, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(for: .seconds(4))
                        withAnimation { library.toast = nil }
                    }
            }
        }
        .animation(.spring, value: library.toast)
        .onChange(of: library.parties) { _, parties in
            if selection == nil, let first = parties.first { selection = .party(first.url) }
        }
    }
}

struct EmptyLibraryView: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        ContentUnavailableView {
            Label("No Mixes Yet", systemImage: "music.note.list")
        } description: {
            Text("When the AI DJ saves a .encore file to \(library.mixesFolder.path(percentEncoded: false)), it appears here.")
        } actions: {
            Button("Show Library Folder") { NSWorkspace.shared.open(library.root) }
                .buttonStyle(.glassProminent)
        }
    }
}

struct PartyDetailView: View {
    let party: PartyItem
    @State private var showChecklist = false
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let manifest = party.manifest, let summary = party.summary {
            List {
                Section {
                    HStack(spacing: 24) {
                        Stat(value: "\(summary.trackCount)", label: "Songs")
                        Stat(value: ManifestSummary.hoursMinutes(summary.totalDuration), label: "Run Time")
                        Stat(value: "\(manifest.moments.count)", label: "Moments")
                        Stat(value: "\(manifest.transitions.count)", label: "Transitions")
                    }
                    .padding(.vertical, 8)
                    Button("Party Checklist", systemImage: "checklist") { showChecklist = true }
                        .buttonStyle(.glass)
                }
                Section("The Night") {
                    let schedule = MixSchedule(manifest: manifest)
                    ForEach(manifest.timeline) { block in
                        let start = schedule.items.first { $0.blockID == block.id }?.start ?? block.plannedStart
                        HStack {
                            Text(start.clockString).monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                            VStack(alignment: .leading) {
                                Text(block.name).font(.headline)
                                Text(block.kind == .moment ? "Moment" : "\(block.entries.count) songs")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let energy = block.energyTarget {
                                Gauge(value: Double(energy), in: 0...10) { EmptyView() }
                                    .gaugeStyle(.accessoryLinearCapacity)
                                    .frame(width: 80)
                                    .accessibilityLabel("Energy \(energy) of 10")
                            }
                        }
                    }
                }
                if !manifest.moments.isEmpty {
                    Section("Moments") {
                        ForEach(manifest.moments) { moment in
                            LabeledContent {
                                Text(moment.duration.clockString).monospacedDigit()
                            } label: {
                                Text(moment.name)
                                Text(moment.holdBefore ? "Music waits before it starts" : moment.kind.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                            }
                        }
                    }
                }
                if !party.report.issues.isEmpty {
                    Section("Needs Your Eye") {
                        ForEach(Array(party.report.issues.enumerated()), id: \.offset) { _, issue in
                            Label(issue.message, systemImage: issue.severity == .error ? "xmark.octagon" : "exclamationmark.triangle")
                        }
                    }
                }
            }
            .sheet(isPresented: $showChecklist) { PartyChecklistSheet() }
            .navigationTitle(manifest.event.name)
            .navigationSubtitle("\(manifest.event.date)\(manifest.event.venue.map { " · \($0)" } ?? "")")
        } else {
            ContentUnavailableView {
                Label("Couldn’t Open This Mix", systemImage: "exclamationmark.triangle")
            } description: {
                Text(party.loadError ?? "Unknown error")
            } actions: {
                Button("Copy Errors") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(party.loadError ?? "", forType: .string)
                }
            }
        }
    }
}

struct Stat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold()).monospacedDigit()
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

// MARK: Shopping List (B2.3)

struct ShoppingListView: View {
    let parties: [PartyItem]

    var body: some View {
        let items = parties.flatMap { party in (party.manifest?.recommendations ?? []).map { (party.name, $0) } }
        Table(items.map(ShoppingRow.init)) {
            TableColumn("") { row in Image(systemName: row.item.star ? "star.fill" : "").foregroundStyle(.yellow) }
                .width(20)
            TableColumn("Song") { row in Text(row.item.title) }
            TableColumn("Artist") { row in Text(row.item.artist) }
            TableColumn("Version") { row in Text(row.item.version) }
            TableColumn("BPM") { row in Text(row.bpm).monospacedDigit() }
            TableColumn("Why It Fits") { row in Text(row.item.why).foregroundStyle(.secondary) }
            TableColumn("Status") { row in
                Text(row.item.status == .inFolder ? "In Folder" : "Missing")
                    .foregroundStyle(row.item.status == .inFolder ? .green : .orange)
            }
        }
        .navigationTitle("Shopping List")
    }
}

struct ShoppingRow: Identifiable {
    let party: String
    let item: Recommendation
    var id: String { party + item.id }
    var bpm: String {
        switch (item.bpmLow, item.bpmHigh) {
        case let (low?, high?): "\(Int(low))–\(Int(high))"
        case let (low?, nil): "\(Int(low))"
        default: "—"
        }
    }

    init(_ pair: (String, Recommendation)) {
        party = pair.0
        item = pair.1
    }
}

/// Asks to save unsaved mix edits before quitting.
final class EncoreAppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model else { return .terminateNow }
        for url in Drafts.shared.edited where model.library.parties.contains(where: { $0.url.standardizedFileURL == url }) {
            guard model.resolveUnsavedChanges(of: url, action: "quitting") else { return .terminateCancel }
        }
        return .terminateNow
    }
}
