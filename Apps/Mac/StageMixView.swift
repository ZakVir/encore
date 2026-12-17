import EncoreKit
import SwiftUI

enum StageMode: String, CaseIterable, Identifiable, Sendable {
    case mix = "Mix"
    case lyrics = "Lyrics"
    case queue = "Queue"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .mix: "waveform.path.ecg"
        case .lyrics: "quote.bubble"
        case .queue: "list.bullet"
        }
    }
}

struct StageUpcomingMoment: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let countdown: String

    init(id: String, name: String, countdown: String) {
        self.id = id
        self.name = name
        self.countdown = countdown
    }
}

struct StageTransitionInfo: Hashable, Sendable {
    let countdownText: String
    /// "until mix" before the mix starts, "left in mix" while it is in progress.
    var caption: String = "until mix"
    let progress: Double
    let techniqueName: String
    let detailText: String
    let fromKey: String
    let toKey: String
    let fromBPM: Int
    let toBPM: Int
}

struct StageMixView: View {
    let nowPlaying: Track
    let upNext: Track?
    let transition: StageTransitionInfo?
    let queue: [QueueSong]

    /// One line of the Play Queue: a song or moment in its set (the same song in two sets is two lines).
    struct QueueSong: Identifiable {
        let id: String
        let track: Track
        var isCurrent = false
        var isNext = false
    }
    /// The party package folder; cover art paths are resolved against it.
    var partyURL: URL?
    var upcomingMoments: [StageUpcomingMoment] = []
    let elapsed: Double
    var mixStartFraction: Double = 0.78
    let isPlaying: Bool
    let isMicOn: Bool
    /// When the mic went on (drives the live "Music paused at … · m:ss" timer).
    var micSince: Date?
    /// Set when the mic is held at a hold point: the moment the button will start.
    var holdMomentName: String?
    /// Set when a set-end hold waits: the set "Start <set>" begins (and the closure that starts it).
    var holdSetName: String?
    var onStartSet: (() -> Void)?
    @Binding var stageMode: StageMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onTogglePlayPause: () -> Void
    let onToggleMic: () -> Void
    let onSkipTo: () -> Void
    let onSkipToTrack: (QueueSong) -> Void
    /// Scrubbing the progress bar: a position in the song's audio file (seconds).
    var onSeek: (Double) -> Void = { _ in }
    var onPrevious: () -> Void = {}
    /// Styles the next transition can switch to live (empty once it started).
    var transitionOptions: [Technique] = []
    var onChooseTransition: (Technique) -> Void = { _ in }
    /// Dragging the yellow mix-start marker: a time in the song (seconds); nil when the mix can't move any more.
    var onMoveMixStart: ((Double) -> Void)?
    /// Where the playing song started from (0…1 of its file); the part before it is dimmed (never played).
    var playFromFraction: Double = 0
    /// Where the next song comes in (seconds into its file), and moving it; nil when it can't move.
    var upNextEntry: Double?
    var onMoveEntry: ((Double) -> Void)?
    /// A reason to confirm before moving the mix start or the entry (effects baked into the audio, a tease).
    var moveWarning: (TransitionMove.Edge) -> String? = { _ in nil }
    /// The last live transition edit that can be undone ("Mix Start", "Comes In", "Style").
    var undoLabel: String?
    var onUndo: () -> Void = {}
    /// "Start Here": make the playing song come in at the playhead's phrase from now on (nil when it can't).
    var onStartHere: (() -> Void)?
    /// Review speed and "Next Mix −10s" (Now Playing passes these in).
    var reviewControls: AnyView?
    @State private var markerDrag: Double?
    /// Mix points are locked unless this is on, so dragging on the bar always seeks.
    @State private var editMixPoints = false
    @State private var entryDrag: Double?
    @State private var pendingMove: PendingMove?

    private struct PendingMove: Identifiable {
        let id = UUID()
        let edge: TransitionMove.Edge
        let time: Double
        let warning: String
    }

    /// Applies a dropped marker, asking first if moving it would strand baked-in effects.
    private func requestMove(_ edge: TransitionMove.Edge, time: Double) {
        if let warning = moveWarning(edge) {
            pendingMove = PendingMove(edge: edge, time: time, warning: warning)
        } else {
            perform(edge, time: time)
        }
    }

    private func perform(_ edge: TransitionMove.Edge, time: Double) {
        if edge == .start { onMoveMixStart?(time) } else { onMoveEntry?(time) }
    }

    private func artURL(_ track: Track?) -> URL? {
        guard let art = track?.art else { return nil }
        return partyURL?.appending(path: art)
    }

    private var micButtonTitle: String {
        guard isMicOn else { return "Mic" }
        if let holdMomentName { return "Start \(holdMomentName)" }
        return "Resume Music"
    }

    var body: some View {
        ZStack {
            stageBackground
                .ignoresSafeArea()

            GeometryReader { geo in
                let m = StageMetrics(size: geo.size, hasMoments: !upcomingMoments.isEmpty, micOn: isMicOn, hasEntry: upNextEntry != nil, editing: editMixPoints)
                HStack(spacing: 16) {
                    ScrollView(.vertical) {
                        VStack(spacing: 14) {
                            // Upcoming moments sit quietly above the decks, clear of the transport and action row.
                            if m.showsMoments { momentsStrip }
                            stageCenterColumn(m)
                        }
                        .padding(.top, m.topPadding)
                        .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.never)

                    // Small windows: the decks get the room; the queue is one click away in the Queue view.
                    if let queueWidth = m.queueWidth {
                        queueSidebar
                            .frame(width: queueWidth)
                            .padding(.vertical, 12)
                            .padding(.trailing, 12)
                    }
                }
            }
        }
        .alert("Move this transition?", isPresented: Binding(get: { pendingMove != nil }, set: { if !$0 { pendingMove = nil } }),
               presenting: pendingMove) { move in
            Button("Move Anyway") { perform(move.edge, time: move.time) }
            Button("Cancel", role: .cancel) {}
        } message: { move in
            Text(move.warning)
        }
        .toolbar {
            // The centre of the toolbar holds the Tonight · Now Playing · Studio switcher.
            ToolbarItem(placement: .automatic) {
                Picker("Stage View", selection: $stageMode) {
                    ForEach(StageMode.allCases) { mode in
                        Label(mode.rawValue, systemImage: mode.systemImage)
                            .labelStyle(.iconOnly)
                            .tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Stage view mode")
            }
        }
    }

    // MARK: - Background (Content Layer)

    private var stageBackground: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
                [0.0, 1.0], [0.5, 1.0], [1.0, 1.0],
            ],
            colors: [
                Color(red: 0.61, green: 0.54, blue: 0.47),
                Color(red: 0.50, green: 0.54, blue: 0.63),
                Color(red: 0.50, green: 0.59, blue: 0.55),
                Color(red: 0.56, green: 0.45, blue: 0.50),
                Color(red: 0.63, green: 0.48, blue: 0.53),
                Color(red: 0.48, green: 0.55, blue: 0.58),
                Color(red: 0.49, green: 0.58, blue: 0.50),
                Color(red: 0.58, green: 0.52, blue: 0.49),
                Color(red: 0.63, green: 0.54, blue: 0.49),
            ]
        )
        .overlay(Color.black.opacity(isMicOn ? 0.28 : 0.14))
    }

    // MARK: - Center Stage

    private func stageCenterColumn(_ m: StageMetrics) -> some View {
        VStack(spacing: m.spacing) {
            if isMicOn {
                micActiveBanner
            }

            HStack(alignment: m.fullCard ? .top : .center, spacing: m.deckSpacing) {
                deckView(
                    heading: m.tight ? nil : "Now Playing",
                    track: nowPlaying,
                    style: .nowPlaying,
                    size: m.deck
                )

                if let transition {
                    transitionCard(transition, full: m.fullCard)
                        .contextMenu {
                            if !transitionOptions.isEmpty {
                                Section("Change the transition") {
                                    ForEach(transitionOptions, id: \.self) { t in
                                        Button(t.displayName) { onChooseTransition(t) }
                                    }
                                }
                            }
                        }
                        .padding(.top, m.fullCard && !m.tight ? 28 : 0)
                        .opacity(isMicOn ? 0.6 : 1)
                }

                if let upNext {
                    VStack(spacing: 10) {
                        deckView(
                            heading: m.tight ? nil : "Up Next",
                            track: upNext,
                            style: .upNext,
                            size: m.deck
                        )
                        if m.showsEntry, let upNextEntry { entryStrip(upNext, entry: upNextEntry, width: max(110, m.deck - 20)) }
                    }
                }
            }

            transportCapsule(width: m.transport)

            actionRow(tight: m.tight)
        }
        .padding(.horizontal, m.sidePadding)
        .padding(.vertical, m.edge)
    }

    private var micActiveBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "mic.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(.red))
                .accessibilityLabel("Mic active")

            VStack(alignment: .leading, spacing: 2) {
                if let holdSetName {
                    Text("Set finished")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Next: \(holdSetName) · waiting")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let holdMomentName {
                    Text("Hold point")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Before \(holdMomentName) · waiting")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Mic on")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let seconds = micSince.map { max(0, context.date.timeIntervalSince($0)) } ?? 0
                        Text("Music paused at \(elapsed.clockString) · \(ManifestSummary.clock(seconds))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .glassEffect(.regular, in: .capsule)
    }

    private var momentsStrip: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(upcomingMoments) { moment in
                    Label {
                        Text("\(moment.name) · \(moment.countdown)")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                    } icon: {
                        Image(systemName: "sparkles")
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
                }
            }
        }
    }

    /// Every size in this view, worked out from the window: the decks take the height the rest leaves, a short window
    /// gets a compact card and one row of buttons, and the queue steps aside when it's narrow.
    struct StageMetrics {
        let queueWidth: CGFloat?
        let deck: CGFloat
        let deckSpacing: CGFloat
        let transport: CGFloat
        let topPadding: CGFloat
        let spacing: CGFloat
        let edge: CGFloat
        let sidePadding: CGFloat
        let tight: Bool
        let fullCard: Bool
        let showsMoments: Bool
        let showsEntry: Bool

        init(size: CGSize, hasMoments: Bool, micOn: Bool, hasEntry: Bool, editing: Bool) {
            tight = size.height < 680
            spacing = tight ? 10 : 20
            edge = tight ? 10 : 20
            showsMoments = hasMoments && !(tight && micOn)
            showsEntry = hasEntry && (!tight || editing)
            queueWidth = size.width >= 960 ? min(420, max(260, size.width * 0.26)) : nil
            sidePadding = size.width < 760 ? 14 : 24
            let room = size.width - (queueWidth.map { $0 + 28 } ?? 0) - sidePadding * 2
            deckSpacing = room < 720 ? 14 : 28

            // Heights of everything that isn't the deck row.
            let actions: CGFloat = tight ? 40 : (micOn ? 34 + 18 + 42 : 34)
            var other = edge * 2 + spacing * 2 + 98 + actions
            if showsMoments { other += 28 + 14 }
            if micOn { other += 50 + spacing }
            let row = size.height - other
            fullCard = row >= 380
            let card: CGFloat = fullCard ? 360 : 176
            let extras: CGFloat = (tight ? 0 : 30) + 12 + 46 + (showsEntry ? 58 : 0)
            deck = min(620, max(84, min((room - 210 - deckSpacing * 2) / 2, row - extras)))
            // Centred in a tall window, a touch above the middle.
            topPadding = max(0, (row - max(card, deck + extras)) * 0.45)
            transport = min(room, max(420, min(620, deck * 1.6)))
        }
    }

    private enum DeckArtStyle {
        case nowPlaying
        case upNext
    }

    /// The next song's length with a marker where it comes in; drag the marker to change it (snaps to a phrase).
    private func entryStrip(_ track: Track, entry: Double, width: CGFloat) -> some View {
        let duration = max(track.duration, 1)
        let fraction = entryDrag ?? min(max(entry / duration, 0), 1)
        return VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.25)).frame(height: 5)
                    Capsule().fill(.black.opacity(0.45)).frame(width: geo.size.width * fraction, height: 5)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(.orange)
                        .frame(width: entryDrag == nil ? 3 : 5, height: entryDrag == nil ? 13 : 18)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                        .offset(x: max(-6, geo.size.width * fraction - 1.5 - 6))
                        .gesture(onMoveEntry == nil || !editMixPoints ? nil : DragGesture(minimumDistance: 6)
                            .onChanged { value in
                                entryDrag = min(max(value.location.x / max(geo.size.width, 1), 0), 1)
                            }
                            .onEnded { value in
                                if let f = entryDrag, abs(value.translation.width) >= 8 {
                                    requestMove(.entry, time: f * duration)
                                }
                                entryDrag = nil
                            })
                }
                .frame(maxHeight: .infinity)
            }
            .frame(width: width, height: 18)
            .help(onMoveEntry == nil ? "Where \(track.title) comes in"
                  : "Where \(track.title) comes in. Drag to change it; it snaps to the nearest phrase.")
            .accessibilityLabel("\(track.title) comes in at \((fraction * duration).clockString)")

            HStack(spacing: 8) {
                Text("Comes in at \((fraction * duration).clockString)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let undoLabel {
                    Button("Undo \(undoLabel)", action: onUndo)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.glass)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .help("Put the coming transition back the way it was")
                }
            }
        }
    }

    private func deckView(heading: String?, track: Track, style: DeckArtStyle, size: CGFloat) -> some View {
        VStack(spacing: 12) {
            if let heading {
                Text(heading)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            artworkTile(style: style, track: track)
                // Mic on: the decks step back (frame MacMic).
                .opacity(isMicOn ? 0.55 : 1)
                .saturation(isMicOn ? 0.6 : 1)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: isMicOn)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.28), radius: 22, y: 12)
                .accessibilityLabel("\(style == .nowPlaying ? "Now Playing" : "Up Next") album art for \(track.title)")

            VStack(spacing: 4) {
                Text(track.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            // Small covers still leave the title room to read.
            .frame(width: max(size, 130))
        }
    }

    @ViewBuilder
    private func artworkTile(style: DeckArtStyle, track: Track) -> some View {
        if let url = artURL(track), NSImage(contentsOf: url) != nil {
            CoverImage(url: url)
        } else {
            placeholderTile(style: style)
        }
    }

    @ViewBuilder
    private func placeholderTile(style: DeckArtStyle) -> some View {
        switch style {
        case .nowPlaying:
            ZStack {
                AngularGradient(
                    colors: [.pink, .orange, .yellow, .mint, .cyan, .indigo, .purple, .pink],
                    center: .center
                )
                Circle()
                    .fill(Color(red: 0.08, green: 0.08, blue: 0.09))
                    .padding(32)
                Circle()
                    .stroke(Color.orange.opacity(0.9), lineWidth: 3)
                    .padding(62)
                Circle()
                    .stroke(Color.cyan.opacity(0.9), lineWidth: 3)
                    .padding(84)
                Circle()
                    .stroke(Color.pink.opacity(0.9), lineWidth: 3)
                    .padding(104)
                Circle()
                    .fill(Color.yellow)
                    .frame(width: 18, height: 18)
            }
        case .upNext:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.95, green: 0.65, blue: 0.35),
                        Color(red: 0.79, green: 0.34, blue: 0.44),
                        Color(red: 0.42, green: 0.25, blue: 0.66),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .stroke(.white.opacity(0.7), lineWidth: 3)
                    .padding(38)
                Circle()
                    .fill(.white.opacity(0.85))
                    .padding(86)
            }
        }
    }

    // MARK: - Glass Transition Card

    private func transitionCard(_ info: StageTransitionInfo, full: Bool) -> some View {
        VStack(spacing: full ? 12 : 8) {
            ZStack {
                Circle()
                    .stroke(.primary.opacity(0.2), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: min(max(info.progress, 0), 1))
                    .stroke(.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 1) {
                    Text(info.countdownText)
                        .font(full ? .title2.bold() : .headline)
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text(info.caption)
                        .font(full ? .caption2 : .system(size: 8))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: full ? 92 : 66, height: full ? 92 : 66)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(info.countdownText) \(info.caption)")

            VStack(spacing: 2) {
                Text(info.techniqueName)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(info.detailText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if full, info.techniqueName != "Next Song" {
                CrossfadeCurveView()
                    .frame(width: 170, height: 40)
                    .accessibilityLabel("Crossfade curve: outgoing track fades out as incoming track enters")
            }

            if !transitionOptions.isEmpty {
                Menu("Change") {
                    ForEach(transitionOptions, id: \.self) { t in
                        Button(t.displayName) { onChooseTransition(t) }
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .controlSize(.small)
                .fixedSize()
                .help("Swap the style of the coming transition, live")
            }

            if full { VStack(spacing: 6) {
                HStack {
                    Text("Key")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(info.fromKey) → \(info.toKey)")
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                }
                HStack {
                    Text("Tempo")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(info.fromBPM) → \(info.toBPM)")
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }
            .font(.caption) }
        }
        .padding(.horizontal, full ? 18 : 12)
        .padding(.vertical, full ? 20 : 12)
        .frame(width: 210)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    // MARK: - Transport Capsule

    private func transportCapsule(width: CGFloat) -> some View {
        let fraction = nowPlaying.duration > 0 ? min(max(elapsed / nowPlaying.duration, 0), 1) : 0

        return VStack(spacing: 10) {
            GlassEffectContainer(spacing: 20) {
                HStack(spacing: 20) {
                    Button(action: onToggleMic) {
                        Image(systemName: "mic.fill")
                            .modifier(MicBounce(trigger: isMicOn))
                            .foregroundStyle(isMicOn ? Color.red : Color.primary)
                            .frame(width: 22, height: 22)
                            .accessibilityLabel(isMicOn ? "Resume Music" : "Mic")
                    }
                    .buttonStyle(.pressable)
                    .buttonBorderShape(.circle)
                    .tint(isMicOn ? .red : .primary)
                    .help("Mic: fade music out for an announcement (M)")

                    Button(action: onPrevious) {
                        Image(systemName: "backward.fill")
                            .frame(width: 22, height: 22)
                            .accessibilityLabel("Previous")
                    }
                    .buttonStyle(.pressable)
                    .buttonBorderShape(.circle)
                    .help("Previous: back to the start, or the song before (Command-Left Arrow)")
                    .keyboardShortcut(.leftArrow, modifiers: .command)

                    Button(action: onTogglePlayPause) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(Circle().fill(.black.opacity(0.7)))
                            .accessibilityLabel(isPlaying ? "Pause" : "Play")
                    }
                    .buttonStyle(.pressable)
                    .buttonBorderShape(.circle)
                    .help(isPlaying ? "Pause (Space)" : "Play (Space)")

                    Button(action: onSkipTo) {
                        Image(systemName: "forward.fill")
                            .frame(width: 22, height: 22)
                            .accessibilityLabel("Skip To")
                    }
                    .buttonStyle(.pressable)
                    .buttonBorderShape(.circle)
                    .help("Skip To… (Command-Right Arrow)")

                    if let onStartHere {
                        Button(action: onStartHere) {
                            Image(systemName: "flag.fill")
                                .frame(width: 22, height: 22)
                                .accessibilityLabel("Start Here")
                        }
                        .buttonStyle(.pressable)
                        .buttonBorderShape(.circle)
                        .help("Start Here: from now on this song comes in at the phrase nearest the playhead (an unsaved edit; Playback › Undo puts it back)")
                    }

                    if onMoveMixStart != nil || onMoveEntry != nil || editMixPoints {
                        Button { editMixPoints.toggle() } label: {
                            Image(systemName: editMixPoints ? "pencil.circle.fill" : "pencil")
                                .frame(width: 22, height: 22)
                                .foregroundStyle(editMixPoints ? Color.orange : Color.primary)
                                .accessibilityLabel(editMixPoints ? "Done editing mix points" : "Edit mix points")
                        }
                        .buttonStyle(.pressable)
                        .buttonBorderShape(.circle)
                        .help(editMixPoints ? "Done: lock the mix points again" : "Edit Mix Points: unlock the yellow mix-start marker and where the next song comes in, to drag them")
                    }
                }
            }

            HStack(spacing: 10) {
                Text(elapsed.clockString)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.primary.opacity(0.25))
                            .frame(height: 5)

                        if playFromFraction > 0.002 {
                            Capsule()
                                .fill(.black.opacity(0.45))
                                .frame(width: geo.size.width * min(playFromFraction, 1), height: 5)
                                .help("Not played: this song comes in at \((playFromFraction * nowPlaying.duration).clockString)")
                        }

                        Capsule()
                            .fill(.primary)
                            .frame(width: geo.size.width * fraction, height: 5)

                        let markerFraction = markerDrag ?? min(max(mixStartFraction, 0), 1)
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(.orange)
                            .frame(width: markerDrag == nil ? (editMixPoints ? 5 : 3) : 6, height: markerDrag == nil ? (editMixPoints ? 16 : 13) : 18)
                            .padding(.horizontal, 6)
                            .contentShape(Rectangle())
                            .offset(x: max(-6, geo.size.width * markerFraction - 1.5 - 6))
                            .highPriorityGesture(onMoveMixStart == nil || !editMixPoints ? nil : DragGesture(minimumDistance: 6)
                                .onChanged { value in
                                    markerDrag = min(max(value.location.x / max(geo.size.width, 1), 0), 1)
                                }
                                .onEnded { value in
                                    // A nudge of a few points is a slip, not a move.
                                    if let f = markerDrag, abs(value.translation.width) >= 8 {
                                        requestMove(.start, time: f * nowPlaying.duration)
                                    }
                                    markerDrag = nil
                                })
                            .help(onMoveMixStart == nil ? "Mix starts" : editMixPoints ? "Mix starts here. Drag to move it; it snaps to the nearest phrase." : "Mix starts here. Turn on Edit Mix Points (pencil) to move it.")
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                        let f = min(max(value.location.x / max(geo.size.width, 1), 0), 1)
                        onSeek(f * nowPlaying.duration)
                    })
                }
                .frame(height: 14)
                .help("Click or drag to jump in the song")
                .accessibilityLabel("Playback progress")

                Text(nowPlaying.duration.clockString)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(width: width)
        .tint(.primary) // controls inside the glass capsule are white, like the reference
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    // MARK: - Action Row

    /// Mic · Skip To row (frame Mix); with the mic on, a red "Resume Music  M" capsule appears below it (frame MacMic).
    /// A short window keeps one row: the mic and skip are already in the transport above.
    private func actionRow(tight: Bool) -> some View {
        VStack(spacing: 18) {
            if !(tight && isMicOn) { HStack(spacing: 10) {
                if !tight {
                Button(action: onToggleMic) {
                    Label("Mic", systemImage: "mic.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .accessibilityLabel(micButtonTitle)
                .help("M fades the music out · press again to fade back in")

                Button(action: onSkipTo) {
                    Label("Skip To…", systemImage: "forward.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .accessibilityLabel("Skip To")
                }

                if let reviewControls {
                    reviewControls
                } else {
                    Text("M fades the music out · press again to fade back in")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } }

            if isMicOn, let holdSetName, let onStartSet {
                StartSetButton(setName: holdSetName, action: onStartSet)
            } else if isMicOn {
                Button(action: onToggleMic) {
                    HStack(spacing: 8) {
                        Image(systemName: "mic.fill")
                        Text(micButtonTitle)
                        Text("M").font(.caption.weight(.semibold)).opacity(0.7)
                    }
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .tint(.red)
                .accessibilityLabel(micButtonTitle)
                .transition(.scale.combined(with: .opacity))
            }
        }
    }

    // MARK: - Glass Queue Sidebar

    private var queueSidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Play Queue")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Text(queue.count == 1 ? "1 track" : "\(queue.count) tracks")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.top, 14)

            ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    let currentIndex = queue.firstIndex(where: \.isCurrent) ?? 0
                    ForEach(Array(queue.enumerated()), id: \.element.id) { index, song in
                        let track = song.track
                        let isCurrent = song.isCurrent
                        let isNext = song.isNext
                        let isPlayed = index < currentIndex

                        Button {
                            onSkipToTrack(song)
                        } label: {
                            HStack(spacing: 10) {
                                Group {
                                    if isCurrent {
                                        Image(systemName: "play.fill")
                                            .font(.caption2)
                                            .accessibilityLabel("Now playing")
                                    } else {
                                        Text("\(index + 1)")
                                            .font(.caption)
                                            .monospacedDigit()
                                    }
                                }
                                .foregroundStyle(.secondary)
                                .frame(width: 22, alignment: .leading)

                                if let url = artURL(track) {
                                    CoverImage(url: url)
                                        .frame(width: 34, height: 34)
                                        .clipShape(.rect(cornerRadius: 6))
                                        .accessibilityHidden(true)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(track.artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 6)

                                if isNext {
                                    Text(transition?.techniqueName == "Next Song" ? "Up next" : "Mixing in")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(.white))
                                        .foregroundStyle(.black)
                                }

                                Text(track.duration.clockString)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isCurrent ? Color.encorePink.opacity(0.35) : .clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isCurrent ? Color.encorePink : .clear, lineWidth: 1.5)
                            )
                            .opacity(isPlayed ? 0.45 : 1)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(song.id)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
            .onAppear { if let id = queue.first(where: \.isCurrent)?.id { proxy.scrollTo(id, anchor: .center) } }
            .onChange(of: queue.first(where: \.isCurrent)?.id) { _, id in
                guard let id else { return }
                withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(id, anchor: .center) }
            }
            }
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

private struct CrossfadeCurveView: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let top = h * 0.14
            let bottom = h * 0.86

            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: top))
                    path.addCurve(
                        to: CGPoint(x: w, y: bottom),
                        control1: CGPoint(x: w * 0.39, y: top),
                        control2: CGPoint(x: w * 0.55, y: bottom)
                    )
                }
                .stroke(.primary, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

                Path { path in
                    path.move(to: CGPoint(x: 0, y: bottom))
                    path.addCurve(
                        to: CGPoint(x: w, y: top),
                        control1: CGPoint(x: w * 0.45, y: bottom),
                        control2: CGPoint(x: w * 0.61, y: top)
                    )
                }
                .stroke(.orange, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        }
    }
}

private enum StageMixPreviewData {
    static let grid = Beatgrid(beats: [0, 0.5, 1.0, 1.5], downbeats: [0])
    static let tracks: [Track] = [
        Track(id: "t1", title: "Saffron Skies", artist: "Arjun Mehra", duration: 223, bpm: 124, key: "A minor", camelot: "8A", energy: 7, genre: "Desi House", file: "tracks/t1.flac", beatgrid: grid),
        Track(id: "t2", title: "Golden Hour Bhangra", artist: "Kiran Dhillon", duration: 229, bpm: 126, key: "E minor", camelot: "9A", energy: 8, genre: "Bhangra", file: "tracks/t2.flac", beatgrid: grid),
        Track(id: "t3", title: "Dil Nachda", artist: "Your pick", duration: 258, bpm: 126, key: "G major", camelot: "9B", energy: 8, genre: "Bhangra", cleanStatus: .explicit, userAdded: true, file: "tracks/t3.flac", beatgrid: grid),
        Track(id: "t4", title: "Dhol Diaries", artist: "Sukh Brar", duration: 282, bpm: 127, key: "D major", camelot: "10B", energy: 9, genre: "Bhangra", file: "tracks/t4.flac", beatgrid: grid),
        Track(id: "t5", title: "Punjab Nights", artist: "Harleen Gill", duration: 263, bpm: 128, key: "B minor", camelot: "10A", energy: 9, genre: "Bhangra", file: "tracks/t5.flac", beatgrid: grid),
        Track(id: "t6", title: "Rooftop Giddha", artist: "Mehak & Co.", duration: 267, bpm: 128, key: "F# minor", camelot: "11A", energy: 8, genre: "Bhangra", file: "tracks/t6.flac", beatgrid: grid),
    ]
    static let transition = StageTransitionInfo(
        countdownText: "0:42",
        caption: "until mix",
        progress: 0.74,
        techniqueName: "Echo Out",
        detailText: "8 bars, on the next phrase",
        fromKey: "8A",
        toKey: "9A",
        fromBPM: 124,
        toBPM: 126
    )
    static let moments = [
        StageUpcomingMoment(id: "m1", name: "Couple Dance", countdown: "in 12:40"),
    ]
}

#Preview("Stage Mix") {
    @Previewable @State var mode: StageMode = .mix
    StageMixView(
        nowPlaying: StageMixPreviewData.tracks[0],
        upNext: StageMixPreviewData.tracks[1],
        transition: StageMixPreviewData.transition,
        queue: StageMixPreviewData.tracks.enumerated().map { .init(id: $1.id, track: $1, isCurrent: $0 == 0, isNext: $0 == 1) },
        upcomingMoments: StageMixPreviewData.moments,
        elapsed: 67,
        isPlaying: true,
        isMicOn: false,
        stageMode: $mode,
        onTogglePlayPause: {},
        onToggleMic: {},
        onSkipTo: {},
        onSkipToTrack: { _ in }
    )
    .frame(width: 1280, height: 820)
}

#Preview("Stage Mix — Mic On") {
    @Previewable @State var mode: StageMode = .mix
    StageMixView(
        nowPlaying: StageMixPreviewData.tracks[0],
        upNext: StageMixPreviewData.tracks[1],
        transition: StageMixPreviewData.transition,
        queue: StageMixPreviewData.tracks.enumerated().map { .init(id: $1.id, track: $1, isCurrent: $0 == 0, isNext: $0 == 1) },
        upcomingMoments: StageMixPreviewData.moments,
        elapsed: 67,
        isPlaying: false,
        isMicOn: true,
        micSince: .now.addingTimeInterval(-24),
        stageMode: $mode,
        onTogglePlayPause: {},
        onToggleMic: {},
        onSkipTo: {},
        onSkipToTrack: { _ in }
    )
    .frame(width: 1280, height: 820)
}
