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
    @Environment(LibraryStore.self) private var library
    @State private var search = ""
    @State private var showNowPlaying = false
    // UI state until the live engine and Mac connection arrive (M2, M7).
    @State private var isPlaying = false
    @State private var micOn = false
    @State private var volume = 0.7

    private var tracks: [Track] {
        guard let manifest = library.parties.first?.manifest else { return [] }
        return manifest.playOrder.compactMap { manifest.tracks[$0] }
    }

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
        .tabViewBottomAccessory(isEnabled: tracks.first != nil) {
            if let now = tracks.first {
                MiniPlayerView(title: now.title, subtitle: tracks.dropFirst().first.map { "Up Next: \($0.title)" },
                               artColor: .pink, isPlaying: isPlaying, micOn: micOn,
                               onTap: { showNowPlaying = true },
                               onPlayPause: { isPlaying.toggle() },
                               onMicToggle: { micOn.toggle() })
            }
        }
        .sheet(isPresented: $showNowPlaying) {
            if let now = tracks.first {
                let next = tracks.dropFirst().first
                NowPlayingView(title: now.title, artist: now.artist, artColor: .pink, elapsed: 0, duration: now.duration,
                               isPlaying: isPlaying, micOn: micOn, micElapsed: 0, nextSongTitle: next?.title,
                               nextTransitionStyle: library.parties.first?.manifest?.transitions.first?.technique.displayName,
                               secondsUntilMix: nil, volume: $volume,
                               onPlayPause: { isPlaying.toggle() }, onMicToggle: { micOn.toggle() }, onSkip: {},
                               onSeek: { _ in }, onLyrics: {}, onAirPlay: {}, onQueue: {}, onMore: {})
            }
        }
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
