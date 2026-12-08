import EncoreKit
import SwiftUI

struct QueueItem: Identifiable, Sendable {
    var id: String { track.id }
    let track: Track
    let transitionLabel: String?
    let artColor: Color
    var artURL: URL? = nil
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

    var body: some View {
        ZStack {
            meshBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                currentHeader
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .padding(.bottom, 18)

                HStack(alignment: .firstTextBaseline) {
                    Text("Playing Next")
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(blockName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 6)

                List {
                    ForEach(items) { item in
                        queueRow(for: item)
                            .listRowBackground(Color.clear)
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
                    .onMove { source, destination in
                        onMove?(source, destination)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)

                utilityRow
                    .padding(.horizontal, 48)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var meshBackground: some View {
        ZStack {
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                    [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
                    [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                ],
                colors: [
                    currentArtColor.opacity(0.55), currentArtColor.opacity(0.3), Color.indigo.opacity(0.45),
                    currentArtColor.opacity(0.4), Color.purple.opacity(0.4), Color.indigo.opacity(0.4),
                    Color.black.opacity(0.88), currentArtColor.opacity(0.25), Color.black.opacity(0.92)
                ]
            )
            LinearGradient(
                colors: [.black.opacity(0.15), .black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )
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

                    Image(systemName: "line.3.horizontal")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .accessibilityLabel("Reorder \(item.track.title)")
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
            .buttonStyle(.plain)
            .accessibilityLabel("Lyrics")

            Spacer()

            Button(action: onAirPlay) {
                Image(systemName: "airplayaudio")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Audio Output")

            Spacer()

            Button(action: onCloseQueue) {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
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
