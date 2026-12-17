import EncoreKit
import SwiftUI

struct StudioView: View {
    let party: PartyItem
    /// Called with the id of the outgoing transition of the clip the user selects, so the editor's card follows it.
    var onSelectTransition: (String) -> Void = { _ in }
    /// The set whose songs the lane and list show (nil = the first set). Only matters when the event has several sets.
    var selectedSetID: Binding<String?> = .constant(nil)
    /// Called with (track id, target set id) when a song is dropped on a set or moved from its context menu.
    var onMoveSong: (String, String) -> Void = { _, _ in }
    /// Opens the song editor (trims, cuts, fade) for a song in a playlist set.
    var onEditSong: (String) -> Void = { _ in }
    /// Moves a song up (-1) or down (+1) in the selected set.
    var onReorderSong: (String, Int) -> Void = { _, _ in }
    /// Puts a song of the selected set just before another one (a drag in Up Next).
    var onPlaceSong: (String, String) -> Void = { _, _ in }
    /// Audio files dropped on Studio.
    var onDropFiles: ([URL]) -> Void = { _ in }
    /// Dragging the mix start (top lane) or where the next song comes in (bottom lane): transition id, edge, seconds.
    var onMoveTransition: (String, TransitionMove.Edge, Double) -> Void = { _, _, _ in }

    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "caf", "alac", "mp4"]

    @State private var selectedIndex: Int = 0
    /// The playhead in the selected song when the engine isn't playing it (seconds into the file).
    @State private var studioCursor: Double = 0
    @State private var handleDrag: CGFloat?
    @State private var entryDragX: CGFloat?
    @State private var dropTargetSetID: String?
    @Environment(AppModel.self) private var model
    @State private var outgoingWaveform: WaveformFile?
    @State private var incomingWaveform: WaveformFile?

    private let pointsPerSecond: CGFloat = 2.4

    private var manifest: Manifest? { party.manifest }

    /// The set the editor is showing: the selected one, else the first in order.
    private var selectedSet: MixSet? {
        guard let manifest else { return nil }
        return selectedSetID.wrappedValue.flatMap(manifest.set(id:)) ?? manifest.orderedSets.first
    }

    /// With several sets, just the selected set's own songs; a one-set (v1) file plays the whole night as before.
    private var schedule: MixSchedule? {
        guard let manifest else { return nil }
        if manifest.hasSets, let set = selectedSet {
            return MixSchedule(manifest: manifest, setID: set.id, chain: false)
        }
        return MixSchedule(manifest: manifest)
    }

    private var visibleBlocks: [Block] { selectedSet?.timeline ?? manifest?.timeline ?? [] }

    private var scheduledTracks: [(item: MixSchedule.Item, track: Track)] {
        guard let manifest, let schedule else { return [] }
        return schedule.items.compactMap { item in
            guard let track = manifest.tracks[item.trackID] else { return nil }
            return (item, track)
        }
    }

    private var activeTrack: Track? {
        guard scheduledTracks.indices.contains(selectedIndex) else { return scheduledTracks.first?.track }
        return scheduledTracks[selectedIndex].track
    }

    private var nextTrack: Track? {
        let nextIdx = selectedIndex + 1
        guard scheduledTracks.indices.contains(nextIdx) else { return nil }
        return scheduledTracks[nextIdx].track
    }

    private var activeTransition: EncoreKit.Transition? {
        guard let manifest, let activeTrack, let nextTrack else { return nil }
        return manifest.transitions.first { $0.from == activeTrack.id && $0.to == nextTrack.id }
    }

    /// True only when the engine is playing this party and the selected clip is the track it is on right now.
    private var selectedIsEngineCurrent: Bool {
        guard model.engine.package?.url == party.url, let current = model.engine.currentItem, let active = activeTrack else { return false }
        return current.trackID == active.id
    }

    var body: some View {
        Group {
            if let manifest, let schedule {
                ZStack {
                    studioBackground
                        .ignoresSafeArea()

                    GeometryReader { geo in
                        let sidebar = StudioLayout.sidebar(for: geo.size.width)
                        HStack(spacing: 16) {
                            ScrollView(.vertical) {
                                VStack(alignment: .leading, spacing: 20) {
                                    if manifest.hasSets { setPickerRow(manifest: manifest) }
                                    deckHeaderRow
                                    dualWaveformSection
                                    timelineSection(manifest: manifest, schedule: schedule)
                                }
                                .padding(.leading, sidebar == nil ? 16 : 28)
                                .padding(.trailing, sidebar == nil ? 16 : 0)
                                .padding(.top, 20)
                                // Room to scroll everything clear of the floating transition card.
                                .padding(.bottom, StudioLayout.cardRoom)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                            .scrollBounceBehavior(.basedOnSize)
                            .scrollIndicators(.automatic)

                            if let sidebar {
                                upNextSidebar(schedule: schedule)
                                    .frame(width: sidebar)
                                    .padding(.vertical, 12)
                                    .padding(.trailing, 12)
                            }
                        }
                    }
                }
                .task(id: "\(activeTrack?.id ?? "")-\(nextTrack?.id ?? "")") {
                    await loadWaveforms()
                }
                .onChange(of: selectedSet?.id) { _, _ in selectedIndex = 0 }
                .onChange(of: scheduledTracks.count) { _, count in
                    if selectedIndex >= count { selectedIndex = max(0, count - 1) }
                }
            } else {
                ContentUnavailableView(
                    "Mix Unavailable",
                    systemImage: "waveform.slash",
                    description: Text(party.loadError ?? "This .encore package could not be loaded.")
                )
            }
        }
        .onAppear { if let id = activeTransition?.id { onSelectTransition(id) } }
        .dropDestination(for: URL.self) { urls, _ in
            let audio = urls.filter { Self.audioExtensions.contains($0.pathExtension.lowercased()) }
            guard !audio.isEmpty else { return false }
            onDropFiles(audio)
            return true
        }
        .onChange(of: activeTransition?.id) { _, id in
            if let id { onSelectTransition(id) }
        }
    }

    // MARK: - Background (Content Layer)

    private var studioBackground: some View {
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
        .overlay(Color.black.opacity(0.14))
    }

    // MARK: - Now / Next Header + Transition Chip

    private var deckHeaderRow: some View {
        HStack(spacing: 16) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        AngularGradient(
                            colors: [.pink, .orange, .yellow, .mint, .cyan, .indigo, .purple, .pink],
                            center: .center
                        )
                    )
                    .frame(width: 60, height: 60)
                    .overlay {
                        Circle()
                            .fill(Color(red: 0.08, green: 0.08, blue: 0.09))
                            .padding(8)
                    }
                    .accessibilityLabel(selectedIsEngineCurrent ? "Now Playing artwork" : "Selected track artwork")

                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedIsEngineCurrent ? "Now Playing" : "Selected")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(activeTrack?.title ?? "No Track Selected")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let track = activeTrack {
                        Text("\(Int(track.bpm.rounded())) BPM · \(track.camelot) · −\(track.duration.clockString)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            transitionChip

            HStack(spacing: 12) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Up Next")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(nextTrack?.title ?? "End of Mix")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let track = nextTrack {
                        Text("\(Int(track.bpm.rounded())) BPM · \(track.camelot) · \(track.duration.clockString)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.orange, .pink, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 60, height: 60)
                    .accessibilityLabel("Up Next artwork")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var transitionChip: some View {
        let label: String
        if let t = activeTransition {
            // Countdown when this is the transition the engine is heading into (reference: "Echo Out · 8 bars · 0:42").
            if model.engine.package?.url == party.url, let status = model.engine.transitionStatus, status.transition.id == t.id, status.progress == 0 {
                label = "\(displayTechnique(t.technique)) · \(t.lengthBars) bars · \(ManifestSummary.clock(status.secondsUntil))"
            } else {
                label = "\(displayTechnique(t.technique)) · \(t.lengthBars) bars"
            }
        } else {
            label = "No Transition"
        }

        return Label {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        } icon: {
            Image(systemName: "waveform.path.ecg")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .accessibilityLabel("Active transition: \(label)")
    }

    // MARK: - Dual Waveform with Bar Numbers

    /// Where the playhead sits in the selected song (seconds into its file): the engine's position while it plays this
    /// song, else the spot the person last clicked.
    private var playheadTime: Double {
        if selectedIsEngineCurrent { return model.engine.trackPosition }
        return studioCursor
    }

    private var dualWaveformSection: some View {
        let duration = max(activeTrack?.duration ?? 1, 1)
        let bars = max(1, activeTrack?.beatgrid.downbeats.count ?? 1)
        let barStep = max(1, Int((Double(bars) / 8).rounded(.up) / 4) * 4)
        let barNumbers = stride(from: 1, through: bars, by: barStep).map { $0 }
        let zone: ClosedRange<Double>? = {
            guard let t = activeTransition, let track = activeTrack, let start = track.time(ofBar: t.outBar) else { return nil }
            let end = track.time(ofBar: t.outBar + t.lengthBars) ?? track.duration
            return (start / duration)...(min(end, duration) / duration)
        }()
        let isPlayingHere = selectedIsEngineCurrent && model.engine.isPlaying

        return HStack(alignment: .center, spacing: 14) {
            Button { togglePlayFromStudio() } label: {
                Image(systemName: isPlayingHere ? "pause.fill" : "play.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(.black.opacity(0.65)))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .help(isPlayingHere ? "Pause (Space)" : "Play \(activeTrack?.title ?? "this song") from the playhead (Space)")
            .accessibilityLabel(isPlayingHere ? "Pause" : "Play from playhead")

            VStack(spacing: 6) {
                HStack {
                    ForEach(barNumbers, id: \.self) { bar in
                        Text("\(bar)")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if bar != barNumbers.last { Spacer() }
                    }
                }
                .padding(.horizontal, 2)

                GeometryReader { geo in
                    DualWaveformCanvas(
                        outgoingPeaks: outgoingWaveform?.peaks ?? Self.fallbackPeaks(seed: 1),
                        incomingPeaks: incomingWaveform?.peaks ?? Self.fallbackPeaks(seed: 2),
                        playhead: min(max(playheadTime / duration, 0), 1),
                        zone: zone
                    )
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            studioCursor = min(max(value.location.x / max(geo.size.width, 1), 0), 1) * duration
                        }
                        .onEnded { value in
                            let time = min(max(value.location.x / max(geo.size.width, 1), 0), 1) * duration
                            studioCursor = time
                            if selectedIsEngineCurrent { model.engine.seek(toTrackPosition: time) }
                        })
                    .overlay(alignment: .topLeading) { transitionHandles(width: geo.size.width, height: geo.size.height, duration: duration) }
                    .coordinateSpace(name: "studioWave")
                }
                .frame(height: 96)
                .help("Click or drag to move the playhead")
                .accessibilityLabel("Waveforms of the selected song and the next one")

                HStack {
                    Text(playheadTime.clockString)
                    Spacer()
                    ReviewSpeedControl(engine: model.engine, showsJump: false)
                        .controlSize(.small)
                    Spacer()
                    Text("−" + max(0, duration - playheadTime).clockString)
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
    }

    /// Handles on the waveforms: the mix start in the selected song (top) and where the next song comes in (bottom).
    /// Dragging one moves it; the editor snaps it to a phrase and saves (Undo puts it back).
    @ViewBuilder
    private func transitionHandles(width: CGFloat, height: CGFloat, duration: Double) -> some View {
        if selectedSet?.isPlaylist != true, let t = activeTransition, !t.locked, let out = activeTrack, let next = nextTrack,
           let start = out.time(ofBar: t.outBar), let entry = next.time(ofBar: t.inBar) {
            let nextDuration = max(next.duration, 1)
            ZStack(alignment: .topLeading) {
                handle(x: width * min(start / duration, 1), y: 0, height: height * 0.48,
                       drag: $handleDrag, edge: .start, width: width, scale: duration, id: t.id,
                       help: "Mix starts at bar \(t.outBar). Drag to move it; it snaps to a phrase.")
                // The part of the next song before it comes in never plays.
                Rectangle()
                    .fill(.black.opacity(0.25))
                    .frame(width: width * min((entryDragX.map { $0 / width } ?? entry / nextDuration), 1), height: height * 0.46)
                    .offset(y: height * 0.52)
                    .allowsHitTesting(false)
                handle(x: width * min(entry / nextDuration, 1), y: height * 0.52, height: height * 0.46,
                       drag: $entryDragX, edge: .entry, width: width, scale: nextDuration, id: t.id,
                       help: "\(next.title) comes in at bar \(t.inBar). Drag to change it; it snaps to a phrase.")
            }
        }
    }

    private func handle(x: CGFloat, y: CGFloat, height: CGFloat, drag: Binding<CGFloat?>, edge: TransitionMove.Edge,
                        width: CGFloat, scale: Double, id: String, help: String) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(edge == .start ? Color.yellow : Color.cyan)
            .frame(width: drag.wrappedValue == nil ? 4 : 6, height: height)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .offset(x: (drag.wrappedValue ?? x) - 8, y: y)
            .highPriorityGesture(DragGesture(minimumDistance: 6, coordinateSpace: .named("studioWave"))
                .onChanged { drag.wrappedValue = min(max($0.location.x, 0), width) }
                .onEnded { value in
                    if let x = drag.wrappedValue, abs(value.translation.width) >= 8 {
                        onMoveTransition(id, edge, Double(x / max(width, 1)) * scale)
                    }
                    drag.wrappedValue = nil
                })
            .help(help)
    }

    /// Plays or pauses. On another song (or another party), plays the selected song from the playhead.
    private func togglePlayFromStudio() {
        let engine = model.engine
        if selectedIsEngineCurrent {
            engine.togglePlayPause()
            return
        }
        guard let track = activeTrack, scheduledTracks.indices.contains(selectedIndex) else { return }
        let setID = scheduledTracks[selectedIndex].item.setID
        // Another song of this party is playing: blend into this one at its planned start, like the queue does.
        if blendIn(track.id, setID: setID) { return }
        if engine.package?.url != party.url { model.openStage(party) }
        engine.jump(to: track.id, setID: setID, at: studioCursor)
    }

    /// While this party plays another song: mixes into `trackID` at its planned start (beat-matched when it can,
    /// else an echo or fade, never a hard cut) and carries on with the set from there. False if nothing is playing.
    @discardableResult
    private func blendIn(_ trackID: String, setID: String?) -> Bool {
        let engine = model.engine
        guard engine.package?.url == party.url, engine.isPlaying, let current = engine.currentItem,
              current.trackID != trackID, let plan = engine.planSkip(to: trackID, timing: .nextBar) else { return false }
        engine.confirmSkip(plan)
        return true
    }

    // MARK: - Full-Night Timeline

    private func timelineSection(manifest: Manifest, schedule: MixSchedule) -> some View {
        let activeBlockID = scheduledTracks.indices.contains(selectedIndex)
            ? scheduledTracks[selectedIndex].item.blockID
            : visibleBlocks.first?.id
        let totalWidth = max(720, CGFloat(schedule.totalDuration) * pointsPerSecond + 80)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(manifest.hasSets ? (selectedSet?.name ?? "Tonight") : "Tonight")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                HStack(spacing: 14) {
                    ForEach(visibleBlocks) { block in
                        Text(block.name)
                            .font(.caption.weight(block.id == activeBlockID ? .semibold : .regular))
                            .foregroundStyle(block.id == activeBlockID ? .primary : .secondary)
                    }
                }
            }
            .padding(.bottom, 8)
            .overlay(alignment: .bottom) {
                Divider()
            }

            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 12) {
                    // Block & Moment bands
                    ZStack(alignment: .leading) {
                        ForEach(visibleBlocks) { block in
                            let range = blockTimeRange(block: block, schedule: schedule)
                            let x = CGFloat(range.start) * pointsPerSecond + 24
                            let w = max(64, CGFloat(range.end - range.start) * pointsPerSecond - 4)
                            let isMoment = block.kind == .moment

                            HStack(spacing: 6) {
                                if isMoment {
                                    Image(systemName: "sparkles")
                                        .font(.caption2)
                                        .accessibilityHidden(true)
                                }
                                Text(block.name)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .frame(width: w, height: 22, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isMoment ? Color.orange.opacity(0.35) : Color.primary.opacity(0.12))
                            )
                            .offset(x: x)
                        }
                    }
                    .frame(width: totalWidth, height: 24, alignment: .leading)

                    // Two-lane (A / B) tracks + transition crossfades
                    ZStack(alignment: .topLeading) {
                        Text("A")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .offset(x: 0, y: 16)

                        Text("B")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .offset(x: 0, y: 86)

                        // Track clips
                        ForEach(Array(scheduledTracks.enumerated()), id: \.offset) { index, entry in
                            let laneY: CGFloat = index.isMultiple(of: 2) ? 0 : 70
                            let x = CGFloat(entry.item.start) * pointsPerSecond + 24
                            let w = max(90, CGFloat(entry.item.end - entry.item.start) * pointsPerSecond)
                            let isSelected = index == selectedIndex
                            let hasIncomingOverlap = index > 0 && scheduledTracks[index - 1].item.end > entry.item.start

                            Button {
                                selectedIndex = index
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.track.title)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(clipSubtitle(track: entry.track, isPlaying: isSelected))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                        .lineLimit(1)
                                }
                                .padding(.leading, hasIncomingOverlap ? 42 : 12)
                                .padding(.trailing, 12)
                                .padding(.vertical, 8)
                                .frame(width: w, height: 50, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? Color.black.opacity(0.45) : Color.primary.opacity(0.14))
                                )
                            }
                            .buttonStyle(.plain)
                            .modifier(SongDraggable(trackID: entry.item.trackID, enabled: canMove(entry.item)))
                            .contextMenu { songMenu(for: entry.item, index: index) }
                            .simultaneousGesture(TapGesture(count: 2).onEnded { if selectedSet?.isPlaylist == true { onEditSong(entry.item.trackID) } else { blendIn(entry.item.trackID, setID: entry.item.setID) } })
                            .offset(x: x, y: laneY)
                        }

                        // Transition crossfade overlays where consecutive items overlap
                        ForEach(0..<max(0, scheduledTracks.count - 1), id: \.self) { index in
                            let current = scheduledTracks[index].item
                            let next = scheduledTracks[index + 1].item
                            let overlapStart = next.start
                            let overlapEnd = min(current.end, next.end)
                            if overlapEnd > overlapStart {
                                let x = CGFloat(overlapStart) * pointsPerSecond + 24
                                let w = max(28, CGFloat(overlapEnd - overlapStart) * pointsPerSecond)
                                TimelineCrossfadeOverlay(fromLaneA: index.isMultiple(of: 2))
                                    .frame(width: w, height: 120)
                                    .offset(x: x, y: 0)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                    .frame(width: totalWidth, height: 132, alignment: .topLeading)
                }
                .padding(.vertical, 6)
            }
        }
    }

    // MARK: - Up Next Sidebar

    private func upNextSidebar(schedule: MixSchedule) -> some View {
        let totalMinutes = Int((schedule.totalDuration / 60).rounded())

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Up Next")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(scheduledTracks.count) songs · \(totalMinutes) min")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.top, 14)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(scheduledTracks.enumerated()), id: \.offset) { index, entry in
                        let isSelected = index == selectedIndex
                        Button {
                            selectedIndex = index
                        } label: {
                            HStack(spacing: 10) {
                                Group {
                                    if isSelected {
                                        Image(systemName: "play.fill")
                                            .font(.caption2)
                                            .accessibilityLabel("Selected track")
                                    } else {
                                        Text("\(index + 1)")
                                            .font(.caption)
                                            .monospacedDigit()
                                    }
                                }
                                .foregroundStyle(.secondary)
                                .frame(width: 22, alignment: .leading)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.track.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(entry.track.artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 8)

                                if selectedSet?.isPlaylist == true, entry.item.momentID == nil {
                                    Color.clear.frame(width: 22, height: 1)
                                }

                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("\(Int(entry.track.bpm.rounded()))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    Text(entry.track.camelot)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? Color.primary.opacity(0.14) : .clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .modifier(SongDraggable(trackID: entry.item.trackID, enabled: canMove(entry.item)))
                        .contextMenu { songMenu(for: entry.item, index: index) }
                        .overlay(alignment: .trailing) {
                            if selectedSet?.isPlaylist == true, entry.item.momentID == nil {
                                Button { onEditSong(entry.item.trackID) } label: {
                                    Image(systemName: "scissors").frame(width: 22, height: 22).contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .padding(.trailing, 52)
                                .help("Edit song: trim, cut sections, fade")
                                .accessibilityLabel("Edit \(entry.track.title)")
                            }
                        }
                        .dropDestination(for: String.self) { items, _ in
                            guard selectedSet?.isPlaylist == true, let item = items.first, item.hasPrefix(SongDraggable.prefix) else { return false }
                            let moving = String(item.dropFirst(SongDraggable.prefix.count))
                            guard moving != entry.item.trackID else { return false }
                            onPlaceSong(moving, entry.item.trackID)
                            return true
                        }
                            .simultaneousGesture(TapGesture(count: 2).onEnded { if selectedSet?.isPlaylist == true { onEditSong(entry.item.trackID) } else { blendIn(entry.item.trackID, setID: entry.item.setID) } })
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }

    // MARK: - Song menu

    @ViewBuilder private func songMenu(for item: MixSchedule.Item, index: Int) -> some View {
        if item.momentID == nil, selectedSet?.isPlaylist == false {
            Button("Mute Words…") { onEditSong(item.trackID) }
            Divider()
        }
        if item.momentID == nil, selectedSet?.isPlaylist == true {
            Button("Edit Song (Trim, Cut, Fade, Mute)…") { onEditSong(item.trackID) }
            Divider()
            Button("Move Up") { onReorderSong(item.trackID, -1) }.disabled(index == 0)
            Button("Move Down") { onReorderSong(item.trackID, 1) }.disabled(index >= scheduledTracks.count - 1)
            Divider()
        }
        moveMenu(for: item)
    }

    // MARK: - Set Picker

    /// One glass segment per set, in the order the night moves through them. Dropping a song on a segment moves it there.
    private func setPickerRow(manifest: Manifest) -> some View {
        let current = selectedSet
        // Many sets wrap onto more rows, with the summary under them.
        return VStack(alignment: .leading, spacing: 8) {
            GlassEffectContainer(spacing: 8) {
                WrappingRow(spacing: 8) {
                    ForEach(manifest.orderedSets) { set in
                        setSegment(set, isSelected: set.id == current?.id)
                    }
                }
            }
            if let current {
                Text(setSummary(current, in: manifest))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func setSegment(_ set: MixSet, isSelected: Bool) -> some View {
        Group {
            if isSelected {
                Button { selectedSetID.wrappedValue = set.id } label: { setSegmentLabel(set) }
                    .buttonStyle(.glassProminent)
                    .tint(.encorePink)
            } else {
                Button { selectedSetID.wrappedValue = set.id } label: { setSegmentLabel(set) }
                    .buttonStyle(.glass)
            }
        }
        .overlay {
            if dropTargetSetID == set.id {
                Capsule().strokeBorder(Color.encorePink, lineWidth: 2)
            }
        }
        .accessibilityLabel("\(set.name) set")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help("Drop a song here to move it to \(set.name)")
        .dropDestination(for: String.self) { items, _ in
            guard let payload = items.first(where: { $0.hasPrefix(SongDraggable.prefix) }),
                  set.id != selectedSet?.id else { return false }
            onMoveSong(String(payload.dropFirst(SongDraggable.prefix.count)), set.id)
            return true
        } isTargeted: { targeted in
            if targeted {
                dropTargetSetID = set.id
            } else if dropTargetSetID == set.id {
                dropTargetSetID = nil
            }
        }
    }

    private func setSegmentLabel(_ set: MixSet) -> some View {
        HStack(spacing: 6) {
            Image(systemName: Self.icon(for: set.kind))
                .accessibilityHidden(true)
            Text(set.name)
                .lineLimit(1)
        }
        .font(.subheadline.weight(.semibold))
    }

    private func setSummary(_ set: MixSet, in manifest: Manifest) -> String {
        let start = set.startDescription(previous: manifest.previousSet(before: set.id))
        return "\(set.kind.displayName) · \(start) · \(set.levelLabel)"
    }

    private static func icon(for kind: MixSet.Kind) -> String {
        switch kind {
        case .background: "cup.and.saucer"
        case .dance: "figure.dance"
        case .performance: "music.mic"
        case .ceremony: "party.popper"
        case .entrance: "door.left.hand.open"
        case .groupDance: "person.3"
        case .slow: "heart"
        case .custom: "music.note.list"
        }
    }

    /// A song (not a moment) in a multi-set event can be dragged or moved to another set.
    private func canMove(_ item: MixSchedule.Item) -> Bool {
        item.momentID == nil && (manifest?.hasSets ?? false)
    }

    @ViewBuilder
    private func moveMenu(for item: MixSchedule.Item) -> some View {
        if canMove(item), let manifest {
            ForEach(manifest.orderedSets.filter { $0.id != selectedSet?.id }) { set in
                Button("Move to \(set.name)") { onMoveSong(item.trackID, set.id) }
            }
        }
    }

    // MARK: - Helpers

    private func blockTimeRange(block: Block, schedule: MixSchedule) -> (start: Double, end: Double) {
        let items = schedule.items.filter { $0.blockID == block.id }
        if let first = items.first, let last = items.last {
            return (first.start, last.end)
        }
        return (block.plannedStart, block.plannedStart + 60)
    }

    private func clipSubtitle(track: Track, isPlaying: Bool) -> String {
        var parts = ["\(Int(track.bpm.rounded()))", track.camelot]
        if isPlaying {
            parts.append("Playing")
        } else if track.userAdded {
            parts.append("Your pick")
        }
        return parts.joined(separator: " · ")
    }

    private func displayTechnique(_ technique: Technique) -> String {
        technique.rawValue
            .split(separator: "_")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    private func loadWaveforms() async {
        let packageURL = party.url
        let outTrack = activeTrack
        let inTrack = nextTrack

        outgoingWaveform = await Self.loadWaveform(for: outTrack, in: packageURL)
        incomingWaveform = await Self.loadWaveform(for: inTrack, in: packageURL)
    }

    private static func loadWaveform(for track: Track?, in packageURL: URL) async -> WaveformFile? {
        guard let track else { return nil }
        let relativePath = track.waveform ?? "waveforms/\(track.id).json"
        let fileURL = packageURL.appending(path: relativePath)
        return await Task.detached(priority: .utility) {
            guard let data = try? Data(contentsOf: fileURL) else { return nil }
            return try? JSONDecoder().decode(WaveformFile.self, from: data)
        }.value
    }

    private static func fallbackPeaks(seed: Int) -> [Float] {
        (0..<180).map { i in
            let x = Double(i) * 0.23 + Double(seed) * 1.7
            let v = 0.28 + 0.58 * abs(sin(x) * cos(x * 0.37))
            return Float(min(max(v, 0.08), 0.96))
        }
    }
}

/// Makes a song draggable onto a set segment in the picker (a text payload, so nothing else accepts it by accident).
private struct SongDraggable: ViewModifier {
    static let prefix = "encore-song:"
    let trackID: String
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.draggable(Self.prefix + trackID)
        } else {
            content
        }
    }
}

/// Studio's sizes, worked out from the window (shared with the cards StudioEditor floats over it).
enum StudioLayout {
    static let cardRoom: CGFloat = 270
    /// The song list's width; nil when the window is too narrow to keep it beside the timeline.
    static func sidebar(for width: CGFloat) -> CGFloat? { width >= 900 ? min(380, max(260, width * 0.26)) : nil }
    /// Space the floating cards leave on the right.
    static func cardTrailing(for width: CGFloat) -> CGFloat { sidebar(for: width).map { $0 + 36 } ?? 16 }
}

private struct DualWaveformCanvas: View {
    let outgoingPeaks: [Float]
    let incomingPeaks: [Float]
    /// 0…1 across the selected song.
    var playhead: Double = 0.5
    /// The planned mix out of the selected song (0…1), if any.
    var zone: ClosedRange<Double>?

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height

            if let zone {
                let zoneRect = CGRect(x: w * zone.lowerBound, y: 0, width: max(4, w * (zone.upperBound - zone.lowerBound)), height: h)
                context.fill(Path(roundedRect: zoneRect, cornerRadius: 12), with: .color(.white.opacity(0.12)))
            }

            drawWave(peaks: outgoingPeaks, in: CGRect(x: 0, y: 4, width: w, height: h * 0.44),
                     color: .white.opacity(0.92), context: &context)
            drawWave(peaks: incomingPeaks, in: CGRect(x: 0, y: h * 0.52, width: w, height: h * 0.44),
                     color: Color(red: 0.17, green: 0.15, blue: 0.13).opacity(0.55), context: &context)

            let playheadRect = CGRect(x: w * playhead - 1.25, y: 0, width: 2.5, height: h)
            context.fill(Path(roundedRect: playheadRect, cornerRadius: 1), with: .color(.orange))
        }
    }

    private func drawWave(peaks: [Float], in rect: CGRect, color: Color, context: inout GraphicsContext) {
        guard !peaks.isEmpty else { return }
        let barCount = min(peaks.count, max(60, Int(rect.width / 4)))
        let step = Double(peaks.count) / Double(barCount)
        let barWidth = max(2, rect.width / CGFloat(barCount) - 1)
        let midY = rect.midY

        for i in 0..<barCount {
            let sampleIndex = min(peaks.count - 1, Int(Double(i) * step))
            let amp = CGFloat(min(max(peaks[sampleIndex], 0.05), 1.0))
            let barHeight = max(2, amp * rect.height)
            let x = rect.minX + CGFloat(i) * (rect.width / CGFloat(barCount))
            let barRect = CGRect(x: x, y: midY - barHeight / 2, width: barWidth, height: barHeight)
            context.fill(Path(roundedRect: barRect, cornerRadius: barWidth / 2), with: .color(color))
        }
    }
}

private struct TimelineCrossfadeOverlay: View {
    let fromLaneA: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.orange.opacity(0.28))

                Path { path in
                    let startY: CGFloat = fromLaneA ? 4 : h - 44
                    let endY: CGFloat = fromLaneA ? 46 : h - 2
                    path.move(to: CGPoint(x: 0, y: startY))
                    path.addCurve(
                        to: CGPoint(x: w, y: endY),
                        control1: CGPoint(x: w * 0.43, y: startY),
                        control2: CGPoint(x: w * 0.57, y: endY)
                    )
                }
                .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))

                Path { path in
                    let startY: CGFloat = fromLaneA ? h - 2 : 46
                    let endY: CGFloat = fromLaneA ? h - 44 : 4
                    path.move(to: CGPoint(x: 0, y: startY))
                    path.addCurve(
                        to: CGPoint(x: w, y: endY),
                        control1: CGPoint(x: w * 0.43, y: startY),
                        control2: CGPoint(x: w * 0.57, y: endY)
                    )
                }
                .stroke(Color(red: 0.17, green: 0.15, blue: 0.13), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
    }
}

#Preview {
    let downbeats: [Double] = (0..<120).map { Double($0) * 1.935 }
    let grid = Beatgrid(beats: downbeats, downbeats: downbeats)
    let t0 = Track(id: "t0", title: "Tum Hi Ho Remix", artist: "Classic", duration: 180, bpm: 122, key: "D minor", camelot: "7A", energy: 6, genre: "Bollywood", file: "tracks/t0.flac", beatgrid: grid)
    let t1 = Track(id: "t1", title: "Saffron Skies", artist: "Arjun Mehra", duration: 223, bpm: 124, key: "A minor", camelot: "8A", energy: 7, genre: "Desi House", file: "tracks/t1.flac", beatgrid: grid)
    let t2 = Track(id: "t2", title: "Golden Hour Bhangra", artist: "Kiran Dhillon", duration: 229, bpm: 126, key: "E minor", camelot: "9A", energy: 8, genre: "Bhangra", file: "tracks/t2.flac", beatgrid: grid)
    let t3 = Track(id: "t3", title: "Dil Nachda", artist: "Your pick", duration: 258, bpm: 126, key: "G major", camelot: "9B", energy: 8, genre: "Bhangra", cleanStatus: .explicit, userAdded: true, file: "tracks/t3.flac", beatgrid: grid)

    let tr1 = EncoreKit.Transition(id: "tr1", from: "t0", to: "t1", technique: .blend, outBar: 70, inBar: 1, lengthBars: 8, reason: "Smooth warm-up blend")
    let tr2 = EncoreKit.Transition(id: "tr2", from: "t1", to: "t2", technique: .echoOut, outBar: 88, inBar: 1, lengthBars: 8, reason: "Echo out on phrase boundary", dirty: true)
    let tr3 = EncoreKit.Transition(id: "tr3", from: "t2", to: "t3", technique: .quickBlend, outBar: 92, inBar: 1, lengthBars: 4, reason: "Keep energy high")

    let block1 = Block(
        id: "b1",
        name: "Bhangra Peak",
        kind: .main,
        plannedStart: 0,
        energyTarget: 9,
        entries: [
            BlockEntry(trackID: "t0"),
            BlockEntry(trackID: "t1"),
            BlockEntry(trackID: "t2"),
            BlockEntry(trackID: "t3"),
        ],
        transitionIDs: ["tr1", "tr2", "tr3"]
    )

    let manifest = Manifest(
        createdBy: CreatedBy(tool: "Claude Code", model: "Opus"),
        createdAt: Date(),
        event: Event(name: "Cousin's Party", date: "2026-12-20", timezone: "America/Chicago"),
        tracks: ["t0": t0, "t1": t1, "t2": t2, "t3": t3],
        timeline: [block1],
        transitions: [tr1, tr2, tr3]
    )
    let party = PartyItem(
        url: URL(fileURLWithPath: "/Users/demo/Music/Encore/Mixes/Cousin's Party.encore"),
        manifest: manifest,
        report: ValidationReport(issues: []),
        loadError: nil
    )

    StudioView(party: party)
        .frame(width: 1280, height: 820)
}
