import EncoreKit
import SwiftUI

struct QueueItem: Identifiable, Sendable {
    /// Place in the queue: a song can come up twice (a looping set).
    var position = 0
    var id: String { "\(position)/\(track.id)" }
    let track: Track
    let transitionLabel: String?
    let artColor: Color
    var artURL: URL? = nil
    /// The set this song plays in; nil for events with a single set (no headers).
    var setID: String? = nil
    var setName: String? = nil
    /// Already played (shown dimmed above the current song).
    var isPlayed = false
    /// The song playing now (highlighted; the list scrolls to it).
    var isCurrent = false
}

struct QueueView: View {
    let currentTitle: String
    let currentArtist: String
    let currentArtColor: Color
    var currentArtURL: URL? = nil
    let blockName: String
    let items: [QueueItem]
    let onSkipHere: (Track) -> Void
    let onMove: ((IndexSet, Int) -> Void)?
    let onLyrics: () -> Void
    let onAirPlay: () -> Void
    let onCloseQueue: () -> Void

    @Environment(\.verticalSizeClass) private var heightClass

    var body: some View {
        ZStack {
            ArtMeshBackground(url: currentArtURL)

            VStack(spacing: 0) {
                // Sideways there's little height: the highlighted row already shows what's playing.
                if heightClass != .compact {
                    currentHeader
                        .padding(.horizontal, 24)
                        .padding(.top, 24)
                        .padding(.bottom, 18)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("Queue")
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(blockName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 6)

                ScrollViewReader { proxy in
                List {
                    if groups.contains(where: { $0.setName != nil }) {
                        // Events with sets: a header per set, then its songs, in play order.
                        ForEach(groups) { group in
                            if let setName = group.setName {
                                setHeader(setName)
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 24, bottom: 0, trailing: 24))
                            }
                            ForEach(group.items) { item in queueListRow(item) }
                        }
                    } else {
                        ForEach(items) { item in queueListRow(item) }
                            .onMove { source, destination in
                                onMove?(source, destination)
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onAppear { scrollToCurrent(proxy, animated: false) }
                .onChange(of: currentID) { _, _ in scrollToCurrent(proxy, animated: true) }
                }

                utilityRow
                    .padding(.horizontal, 48)
                    .padding(.top, 10)
                    .padding(.bottom, heightClass == .compact ? 4 : 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var currentID: String? { items.first(where: \.isCurrent)?.id }

    private func scrollToCurrent(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let id = currentID else { return }
        if animated { withAnimation(.easeInOut(duration: 0.4)) { proxy.scrollTo(id, anchor: .center) } }
        else { DispatchQueue.main.async { proxy.scrollTo(id, anchor: .center) } }
    }

    /// Consecutive songs of one set make a group.
    private struct SetGroup: Identifiable {
        let id: Int
        let setName: String?
        var items: [QueueItem]
    }

    private var groups: [SetGroup] {
        var result: [SetGroup] = []
        for item in items {
            if let last = result.last, last.setName == item.setName {
                result[result.count - 1].items.append(item)
            } else {
                result.append(SetGroup(id: result.count, setName: item.setName, items: [item]))
            }
        }
        return result
    }

    private func setHeader(_ name: String) -> some View {
        Text(name.uppercased())
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
            .accessibilityAddTraits(.isHeader)
    }

    private func queueListRow(_ item: QueueItem) -> some View {
        queueRow(for: item)
            .id(item.id)
            .opacity(item.isPlayed ? 0.5 : 1)
            .listRowBackground(item.isCurrent ? AnyView(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.14)).padding(.horizontal, 12))
                                              : AnyView(Color.clear))
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button {
                    onSkipHere(item.track)
                } label: {
                    Label("Skip Here", systemImage: "forward.end.fill")
                }
                .tint(.accentColor)
            }
    }

    private var currentHeader: some View {
        HStack(spacing: 12) {
            artworkTile(url: currentArtURL, color: currentArtColor, size: 64, cornerRadius: 8)
                .accessibilityLabel("Now Playing Artwork for \(currentTitle)")

            VStack(alignment: .leading, spacing: 2) {
                Text(currentTitle)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(currentArtist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func queueRow(for item: QueueItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let transitionLabel = item.transitionLabel {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.caption2)
                        .accessibilityHidden(true)
                    Text(transitionLabel)
                        .font(.caption)
                }
                .foregroundStyle(.tertiary)
                .frame(height: 26)
                .accessibilityLabel("Planned transition: \(transitionLabel)")
            }

            Button {
                onSkipHere(item.track)
            } label: {
                HStack(spacing: 12) {
                    artworkTile(url: item.artURL, color: item.artColor, size: 48, cornerRadius: 6)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.track.title)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(item.track.artist)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    if item.isCurrent {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative)
                            .foregroundStyle(Color.accentColor)
                            .accessibilityLabel("Playing now")
                    }

                    if onMove != nil {
                        Image(systemName: "line.3.horizontal")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                            .accessibilityLabel("Reorder \(item.track.title)")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(height: 56)
            .overlay(alignment: .bottom) {
                Divider()
                    .padding(.leading, 60)
            }
        }
    }

    private func artworkTile(url: URL?, color: Color, size: CGFloat, cornerRadius: CGFloat) -> some View {
        Group {
            if let url, let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [color, color.opacity(0.6), .indigo.opacity(0.8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var utilityRow: some View {
        HStack {
            Button(action: onLyrics) {
                Image(systemName: "quote.bubble")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Lyrics")

            Spacer()

            Button(action: onAirPlay) {
                Image(systemName: "airplayaudio")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Audio Output")

            Spacer()

            Button(action: onCloseQueue) {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Close Queue")
        }
    }
}

#Preview {
    func sampleTrack(_ id: String, _ title: String, _ artist: String, bpm: Double) -> Track {
        Track(
            id: id,
            title: title,
            artist: artist,
            duration: 240,
            bpm: bpm,
            key: "A minor",
            camelot: "8A",
            energy: 8,
            genre: "Bhangra",
            file: "audio/\(id).m4a",
            beatgrid: .steady(bpm: bpm, duration: 240)
        )
    }

    let items: [QueueItem] = [
        QueueItem(track: sampleTrack("t2", "Golden Hour Bhangra", "Kiran Dhillon", bpm: 126), transitionLabel: "Echo Out · 8 bars", artColor: .orange),
        QueueItem(track: sampleTrack("t3", "Dil Nachda", "Your pick", bpm: 126), transitionLabel: "Quick Blend · 4 bars", artColor: .pink),
        QueueItem(track: sampleTrack("t4", "Dhol Diaries", "Sukh Brar", bpm: 127), transitionLabel: "Bass Swap · 16 bars", artColor: .orange),
        QueueItem(track: sampleTrack("t5", "Punjab Nights", "Harleen Gill", bpm: 128), transitionLabel: "Cut on the Drop", artColor: .pink),
        QueueItem(track: sampleTrack("t6", "Rooftop Giddha", "Mehak & Co.", bpm: 128), transitionLabel: "Filter Sweep · 8 bars", artColor: .orange)
    ]

    return QueueView(
        currentTitle: "Saffron Skies",
        currentArtist: "Arjun Mehra",
        currentArtColor: .pink,
        blockName: "Bhangra Peak",
        items: items,
        onSkipHere: { _ in },
        onMove: { _, _ in },
        onLyrics: {},
        onAirPlay: {},
        onCloseQueue: {}
    )
}
