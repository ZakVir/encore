import EncoreKit
import SwiftUI

/// Stage › Queue view: large Now Playing artwork and Liquid Glass transport on the left,
/// with a Play Queue sidebar on the right showing planned transitions, skipped state, and Skip Here.
struct StageQueueView: View {
    struct QueueRow: Identifiable, Sendable, Equatable {
        let id: String
        let index: Int
        let title: String
        let artist: String
        let duration: Double
        let isPlaying: Bool
        let isSkipped: Bool
        let transitionLabel: String?
        var artURL: URL? = nil
        var canSkip = true
        /// Set only for events with more than one set: the queue groups rows under a header per set.
        var setID: String? = nil
        var setName: String? = nil
        var setDetail: String? = nil
        var setLoops = false
        var setIsCurrent = false
    }

    private struct QueueGroup: Identifiable {
        let id: Int
        let first: QueueRow
        var rows: [QueueRow]
    }

    let nowPlayingTitle: String
    let nowPlayingArtist: String
    var nowPlayingArtURL: URL?
    let currentTime: Double
    let duration: Double
    let isPlaying: Bool
    let isMicOn: Bool
    let queue: [QueueRow]
    /// Set when a set-end hold waits: the set "Start <set>" begins (and the closure that starts it).
    var holdSetName: String?
    var onStartSet: (() -> Void)?

    let onTogglePlay: () -> Void
    let onToggleMic: () -> Void
    let onOpenSkipPicker: () -> Void
    let onSkipTo: (String) -> Void
    let onSeek: (Double) -> Void
    @State private var scrub: Double?

    var body: some View {
        // Same structure as Mix: content on the left, a floating glass Play Queue on the right.
        GeometryReader { geo in
        let sidebar = min(420, max(250, geo.size.width * 0.3))
        HStack(spacing: 16) {
            nowPlayingPane(tight: geo.size.height < 560)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            queueSidebar
                .frame(width: sidebar)
                .frame(maxHeight: .infinity, alignment: .top)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
                .padding(.vertical, 12)
                .padding(.trailing, 12)
        }
        }
    }

    // MARK: - Left: Artwork + Transport

    /// Text, transport and buttons keep their natural height; the cover fills what's left, so the column always fits.
    private func nowPlayingPane(tight: Bool) -> some View {
        VStack(spacing: tight ? 12 : 20) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { artwork }
                .frame(minWidth: 60, maxWidth: 640, minHeight: 60, maxHeight: 640)
                .layoutPriority(-1)
                .clipShape(.rect(cornerRadius: 14))
                .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
                .accessibilityLabel("Now playing album art for \(nowPlayingTitle)")

            VStack(spacing: 4) {
                Text(nowPlayingTitle)
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(nowPlayingArtist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            transportCapsule
                .frame(maxWidth: 480)

            if isMicOn, let holdSetName, let onStartSet {
                StartSetButton(setName: holdSetName, action: onStartSet)
            }
        }
        .padding(.horizontal, tight ? 16 : 28)
        .padding(.vertical, tight ? 12 : 28)
    }

    @ViewBuilder
    private var artwork: some View {
        if let url = nowPlayingArtURL, NSImage(contentsOf: url) != nil {
            CoverImage(url: url)
        } else {
            artworkPlaceholder
        }
    }

    private var artworkPlaceholder: some View {
        ZStack {
            AngularGradient(
                colors: [.pink, .orange, .yellow, .mint, .cyan, .indigo, .purple, .pink],
                center: .center
            )
            Circle()
                .fill(Color.black.opacity(0.88))
                .padding(44)
            Circle()
                .stroke(Color.orange.opacity(0.85), lineWidth: 3)
                .padding(80)
            Circle()
                .stroke(Color.cyan.opacity(0.85), lineWidth: 3)
                .padding(108)
            Circle()
                .stroke(Color.pink.opacity(0.85), lineWidth: 3)
                .padding(134)
            Circle()
                .fill(Color.yellow.opacity(0.9))
                .frame(width: 24, height: 24)
        }
    }

    private var transportCapsule: some View {
        GlassEffectContainer(spacing: 16) {
            VStack(spacing: 10) {
                HStack(spacing: 20) {
                    Button(action: onToggleMic) {
                        Image(systemName: "mic.fill")
                            .modifier(MicBounce(trigger: isMicOn))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.pressable)
                    .foregroundStyle(isMicOn ? Color.red : Color.primary)
                    .accessibilityLabel(isMicOn ? "Resume Music" : "Mic: fade music out for an announcement")
                    .keyboardShortcut("m", modifiers: [])

                    Button(action: onTogglePlay) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(.black.opacity(0.7)))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(isPlaying ? "Pause" : "Play")
                    .keyboardShortcut(.space, modifiers: [])

                    Button(action: onOpenSkipPicker) {
                        Image(systemName: "forward.fill")
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Skip To")
                    .keyboardShortcut(.rightArrow, modifiers: .command)
                }

                HStack(spacing: 10) {
                    Text(Self.formatTime(currentTime))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    GeometryReader { geo in
                        let fraction = scrub ?? min(max(currentTime / max(duration, 1), 0), 1)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.primary.opacity(0.25)).frame(height: 5)
                            Capsule().fill(.primary).frame(width: geo.size.width * fraction, height: 5)
                        }
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { scrub = min(max($0.location.x / max(geo.size.width, 1), 0), 1) }
                            .onEnded { _ in if let scrub { onSeek(scrub * duration) }; scrub = nil })
                    }
                    .frame(height: 14)
                    .help("Click or drag to jump in the song")
                    .accessibilityLabel("Playback Position")
                    Text(Self.formatTime(duration))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .tint(.primary) // controls inside the glass capsule are white, like the reference
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
        }
    }

    // MARK: - Right: Play Queue

    private var queueSidebar: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Play Queue")
                    .font(.headline)
                Spacer()
                Text(queue.count == 1 ? "1 track" : "\(queue.count) tracks")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ScrollViewReader { proxy in
            List {
                if queue.contains(where: { $0.setName != nil }) {
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.rows) { row in queueRow(row) }
                        } header: {
                            setHeader(group.first)
                        }
                    }
                } else {
                    ForEach(queue) { row in queueRow(row) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .onAppear { if let id = playingRowID { proxy.scrollTo(id, anchor: .center) } }
            .onChange(of: playingRowID) { _, id in
                guard let id else { return }
                withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(id, anchor: .center) }
            }
            }
        }
    }

    private var playingRowID: String? { queue.first(where: \.isPlaying)?.id }

    /// Rows before the playing one have already played this pass (dimmed).
    private func isPlayed(_ row: QueueRow) -> Bool {
        guard let current = queue.firstIndex(where: \.isPlaying), let index = queue.firstIndex(where: { $0.id == row.id }) else { return false }
        return index < current
    }

    /// The queue split into runs of the same set (one header each). Only used when rows carry set names.
    private var groups: [QueueGroup] {
        var result: [QueueGroup] = []
        for row in queue {
            if let last = result.last, last.first.setID == row.setID {
                result[result.count - 1].rows.append(row)
            } else {
                result.append(QueueGroup(id: result.count, first: row, rows: [row]))
            }
        }
        return result
    }

    private func setHeader(_ row: QueueRow) -> some View {
        HStack(spacing: 8) {
            Image(systemName: row.setLoops ? "repeat" : "rectangle.stack")
                .font(.caption.weight(.semibold))
                .foregroundStyle(row.setIsCurrent ? Color.encorePink : Color.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.setName ?? "")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let detail = row.setDetail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if row.setIsCurrent {
                Text("Playing")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color.encorePink))
            }
        }
        .textCase(nil)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Set: \(row.setName ?? "")\(row.setIsCurrent ? ", playing" : "")")
    }

    @ViewBuilder
    private func queueRow(_ row: QueueRow) -> some View {
        queueRowBody(row)
            .id(row.id)
            .opacity(isPlayed(row) ? 0.45 : 1)
            .listRowBackground(row.isPlaying ? RoundedRectangle(cornerRadius: 10).fill(Color.encorePink.opacity(0.3)).padding(.horizontal, 6) : nil)
    }

    private func queueRowBody(_ row: QueueRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Group {
                    if row.isPlaying {
                        Image(systemName: "play.fill")
                            .font(.caption2)
                            .accessibilityLabel("Playing")
                    } else {
                        Text("\(row.index)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 20, alignment: .center)

                if let url = row.artURL {
                    CoverImage(url: url)
                        .frame(width: 36, height: 36)
                        .clipShape(.rect(cornerRadius: 6))
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.body.weight(row.isPlaying ? .semibold : .regular))
                        .foregroundStyle(row.isSkipped ? .tertiary : .primary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(row.artist)
                            .font(.caption)
                            .foregroundStyle(row.isSkipped ? .tertiary : .secondary)
                            .lineLimit(1)
                        if row.isSkipped {
                            Text("Skipped")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                Text(Self.formatTime(row.duration))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(row.isSkipped ? .tertiary : .secondary)
            }
            .padding(.vertical, 4)

            if let transitionLabel = row.transitionLabel {
                Text(transitionLabel)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 30)
            }
        }
        .listRowSeparator(.hidden)
        .listRowBackground(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(row.isPlaying ? Color.black.opacity(0.35) : Color.clear)
                .padding(.horizontal, 4)
        )
        .contextMenu {
            if row.canSkip, !row.isPlaying {
                Button {
                    onSkipTo(row.id)
                } label: {
                    Label("Skip Here", systemImage: "forward.end.fill")
                }
            }
        }
    }

    private static func formatTime(_ seconds: Double) -> String {
        let clamped = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", clamped / 60, clamped % 60)
    }
}

#Preview {
    StageQueueView(
        nowPlayingTitle: "Saffron Skies",
        nowPlayingArtist: "Arjun Mehra",
        currentTime: 67,
        duration: 223,
        isPlaying: true,
        isMicOn: false,
        queue: [
            .init(id: "saffron-skies", index: 1, title: "Saffron Skies", artist: "Arjun Mehra", duration: 223, isPlaying: true, isSkipped: false, transitionLabel: "Echo Out · 8 bars"),
            .init(id: "golden-hour-bhangra", index: 2, title: "Golden Hour Bhangra", artist: "Kiran Dhillon", duration: 229, isPlaying: false, isSkipped: false, transitionLabel: "Quick Blend · 4 bars"),
            .init(id: "dil-nachda", index: 3, title: "Dil Nachda", artist: "Your pick", duration: 258, isPlaying: false, isSkipped: true, transitionLabel: nil),
            .init(id: "dhol-diaries", index: 4, title: "Dhol Diaries", artist: "Sukh Brar", duration: 282, isPlaying: false, isSkipped: false, transitionLabel: "Filter Sweep · 4 bars")
        ],
        onTogglePlay: {},
        onToggleMic: {},
        onOpenSkipPicker: {},
        onSkipTo: { _ in },
        onSeek: { _ in }
    )
    .frame(width: 960, height: 640)
}
