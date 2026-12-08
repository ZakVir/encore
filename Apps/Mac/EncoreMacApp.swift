import EncoreKit
import SwiftUI

@main
struct EncoreMacApp: App {
    @State private var library = LibraryStore()

    var body: some Scene {
        WindowGroup("Encore") {
            LibraryView()
                .environment(library)
                .task { await library.rescan() }
                .frame(minWidth: 960, minHeight: 640)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                NewBriefButton()
            }
            CommandGroup(after: .newItem) {
                Button("Show Library Folder") { NSWorkspace.shared.open(library.root) }
                Button("Install Demo Mix") { Task { try? await library.installDemo() } }
            }
        }

        Window("New Party Brief", id: "new-brief") {
            NewPartyBriefView(saveFolder: library.briefsFolder)
                .frame(minWidth: 640, minHeight: 720)
        }

        MenuBarExtra("Encore", systemImage: "music.note.list") {
            // Playback state arrives with the live engine (M2/M3); for now this shows the first party's opening.
            let tracks = library.parties.first?.manifest.map { m in m.playOrder.compactMap { m.tracks[$0] } } ?? []
            MenuBarMiniPlayer(nowPlaying: tracks.first, nextTrack: tracks.dropFirst().first, countdown: "Not playing",
                              progress: 0, isPlaying: false, isMicOn: false,
                              onTogglePlayPause: {}, onToggleMic: {}, onSkipTo: {})
                .padding()
                .frame(width: 320)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
        }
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
                ShoppingListView(parties: library.parties)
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
        .onChange(of: library.parties) { _, parties in
            if selection == nil, let first = parties.first { selection = .party(first.url) }
        }
    }
}

struct NewBriefButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Party Brief…") { openWindow(id: "new-brief") }
            .keyboardShortcut("n")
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
            Button("Install Demo Mix") { Task { try? await library.installDemo() } }
                .buttonStyle(.glassProminent)
            Button("Show Library Folder") { NSWorkspace.shared.open(library.root) }
                .buttonStyle(.glass)
        }
    }
}

struct PartyDetailView: View {
    let party: PartyItem
    @State private var showChecklist = false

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
                    HStack {
                        Button("Open Stage", systemImage: "play.fill") {}
                            .buttonStyle(.glassProminent)
                        Button("Edit in Studio", systemImage: "slider.horizontal.3") {}
                            .buttonStyle(.glass)
                    }
                    .disabled(true)
                    .help("Stage and Studio arrive in milestones M3 and M4")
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

// MARK: Settings (B2.7, partial)

struct SettingsView: View {
    @AppStorage("mic.fadeOut") private var fadeOut = 1.5
    @AppStorage("mic.fadeIn") private var fadeIn = 2.0
    @AppStorage("mic.rewind") private var rewind = 0.0

    var body: some View {
        TabView {
            Tab("Mic", systemImage: "mic") {
                Form {
                    Slider(value: $fadeOut, in: 0.5...5, step: 0.5) { Text("Fade Out") } minimumValueLabel: { Text("0.5 s") } maximumValueLabel: { Text("5 s") }
                    Slider(value: $fadeIn, in: 0.5...5, step: 0.5) { Text("Fade In") } minimumValueLabel: { Text("0.5 s") } maximumValueLabel: { Text("5 s") }
                    Slider(value: $rewind, in: 0...2, step: 0.5) { Text("Rewind on Resume") } minimumValueLabel: { Text("0 s") } maximumValueLabel: { Text("2 s") }
                }
                .formStyle(.grouped)
            }
        }
        .frame(width: 460, height: 260)
    }
}
