import EncoreKit
import SwiftUI

@main
struct EncoreiOSApp: App {
    @State private var library = LibraryStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(library)
                .tint(.pink)
                .task { await library.rescan() }
        }
    }
}

/// The Music-style shell (C2). Now Playing, the mini player and the mix animation arrive in M5–M6.
struct RootTabView: View {
    @State private var search = ""

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") { NavigationStack { HomeView() } }
            Tab("Library", systemImage: "square.stack.fill") { NavigationStack { PartiesView() } }
            Tab("Moments", systemImage: "sparkles") { NavigationStack { MomentsView() } }
            Tab("Mac", systemImage: "macbook") { NavigationStack { MacView() } }
            Tab(role: .search) {
                NavigationStack {
                    List {}
                        .navigationTitle("Search")
                        .searchable(text: $search, prompt: "Songs, Artists, Moments")
                }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}

struct HomeView: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        Group {
            if let party = library.parties.first, let manifest = party.manifest {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("TONIGHT").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(manifest.event.name).font(.title2.bold())
                            if let summary = party.summary {
                                Text("\(summary.trackCount) songs · \(ManifestSummary.hoursMinutes(summary.totalDuration))")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    Section("The Night") {
                        ForEach(manifest.timeline) { block in
                            LabeledContent(block.name, value: block.kind == .moment ? "Moment" : "\(block.entries.count) songs")
                        }
                    }
                }
                .listStyle(.insetGrouped)
            } else {
                ContentUnavailableView {
                    Label("No Party Yet", systemImage: "music.note.list")
                } description: {
                    Text("Connect to your Mac, or open a .encore file from Files or AirDrop.")
                } actions: {
                    Button("Install Demo Mix") { Task { try? await library.installDemo() } }
                        .buttonStyle(.glassProminent)
                }
            }
        }
        .navigationTitle("Home")
    }
}

struct PartiesView: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        List(library.parties) { party in
            VStack(alignment: .leading) {
                Text(party.name).font(.headline)
                if let summary = party.summary {
                    Text("\(summary.trackCount) songs · \(ManifestSummary.hoursMinutes(summary.totalDuration))")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else if let error = party.loadError {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
        }
        .overlay {
            if library.parties.isEmpty { ContentUnavailableView("No Mixes", systemImage: "square.stack") }
        }
        .navigationTitle("Library")
        .refreshable { await library.rescan() }
    }
}

struct MomentsView: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let moments = library.parties.first?.manifest?.moments ?? []
        List(moments) { moment in
            LabeledContent {
                Text(moment.duration.clockString).monospacedDigit()
            } label: {
                Text(moment.name)
                Text(moment.holdBefore ? "Music waits" : moment.kind.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
            }
        }
        .listStyle(.insetGrouped)
        .overlay { if moments.isEmpty { ContentUnavailableView("No Moments", systemImage: "sparkles") } }
        .navigationTitle("Moments")
    }
}

struct MacView: View {
    var body: some View {
        List {
            Section {
                Label("Not Connected", systemImage: "macbook")
            } footer: {
                Text("Connecting to your Mac over the party Wi-Fi arrives in milestone M7. See the Party Network guide.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Mac")
    }
}
