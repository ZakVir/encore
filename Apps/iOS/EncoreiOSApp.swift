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
    @State private var selectedTab = 0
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
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: 0) { NavigationStack { HomeView() } }
            Tab("Library", systemImage: "square.grid.2x2", value: 1) { NavigationStack { PartiesView() } }
            Tab("Moments", systemImage: "star", value: 2) { NavigationStack { MomentsView() } }
            Tab("Mac", systemImage: "display", value: 3) { NavigationStack { MacView() } }
            Tab(value: 4, role: .search) {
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
                MiniPlayerView(title: now.title, subtitle: nil,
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
                let schedule = MixSchedule(manifest: manifest)
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        TonightCard(party: party, manifest: manifest, schedule: schedule)
                            .padding(.horizontal)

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
                } actions: {
                    Button("Install Demo Mix") { Task { try? await library.installDemo() } }
                        .buttonStyle(.glassProminent)
                }
            }
        }
        .navigationTitle("Home")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Party", systemImage: "plus") {}
                    .tint(.primary)
            }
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

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [Color(red: 0.42, green: 0.2, blue: 0.48), Color(red: 0.72, green: 0.22, blue: 0.38),
                                    Color(red: 0.55, green: 0.3, blue: 0.25)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TONIGHT").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                    Text(manifest.event.name).font(.title.bold()).foregroundStyle(.white)
                    Text("\(PartyClock.day(manifest.event)) · \(PartyClock.length(schedule.totalDuration))")
                        .font(.body).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button("Play", systemImage: "play.fill") {}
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

struct ArtImage: View {
    let url: URL?

    var body: some View {
        if let url, let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Rectangle().fill(.quaternary).overlay { Image(systemName: "music.note").foregroundStyle(.secondary) }
        }
    }
}

/// Clock times for the party, from the event's start time and time zone.
enum PartyClock {
    static func startDate(_ event: Event) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: event.timezone)
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: "\(event.date) \(event.startTime ?? "18:00")")
    }

    static func time(_ event: Event, offset: Double) -> String {
        guard let start = startDate(event) else { return ManifestSummary.clock(offset) }
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: event.timezone)
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: start.addingTimeInterval(offset))
    }

    static func day(_ event: Event) -> String {
        guard let start = startDate(event) else { return event.date }
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: event.timezone)
        formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: start)
    }

    static func length(_ seconds: Double) -> String {
        let minutes = Int(seconds.rounded()) / 60
        return minutes >= 60 ? "\(minutes / 60) hr \(minutes % 60) min" : "\(minutes) min"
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
