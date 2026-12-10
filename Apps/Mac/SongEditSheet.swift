import AVFoundation
import EncoreKit
import SwiftUI

/// The mini editor for one song in a playlist set: where it starts and ends, sections cut out of the middle, and a
/// fade at the end. Nothing else. The audio file is never changed; the edit is saved on the set's entry.
struct SongEditSheet: View {
    let track: Track
    let packageURL: URL
    let onSave: (BlockEntry) -> Void
    let onCancel: () -> Void

    @State private var entry: BlockEntry
    @State private var peaks: [Float] = []
    /// A drag on the waveform: the section the next "Cut Selection" removes.
    @State private var selection: ClosedRange<Double>?
    @State private var playhead: Double = 0
    @State private var player: AVAudioPlayer?
    @State private var isRendering = false
    @State private var problem: String?
    @State private var tick = Date()
    private enum Grab { case start, end, selection }
    @State private var grabbed: Grab?

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(track: Track, entry: BlockEntry, packageURL: URL, onSave: @escaping (BlockEntry) -> Void, onCancel: @escaping () -> Void) {
        self.track = track
        self.packageURL = packageURL
        self.onSave = onSave
        self.onCancel = onCancel
        _entry = State(initialValue: entry)
    }

    private var start: Double { entry.playFrom ?? 0 }
    private var end: Double { entry.playTo ?? track.duration }
    private var cuts: [BlockEntry.Cut] { entry.keptCuts(from: start, to: end) }
    private var editedLength: Double { max(0, end - start - cuts.reduce(0) { $0 + $1.length }) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.title3.weight(.semibold))
                    Text(track.artist).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Self.clock(editedLength)).font(.title3.monospacedDigit().weight(.semibold))
                    Text("of \(Self.clock(track.duration))").font(.caption).foregroundStyle(.secondary)
                }
            }

            waveform
                .frame(height: 140)

            HStack(spacing: 12) {
                Button { preview(from: 0) } label: { Label("Play Edit", systemImage: "play.fill") }
                Button { preview(fromTrackTime: playhead - 3) } label: { Label("Play from Playhead", systemImage: "play.circle") }
                if player?.isPlaying == true {
                    Button { stopPreview() } label: { Label("Stop", systemImage: "stop.fill") }
                }
                if isRendering { ProgressView().controlSize(.small) }
                Spacer()
                Text("Playhead \(Self.clock(playhead))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Start").foregroundStyle(.secondary)
                    HStack {
                        Text(Self.clock(start)).monospacedDigit().frame(width: 60, alignment: .leading)
                        Button("Set to Playhead") { setStart(playhead) }
                        Button("Reset") { entry.playFrom = nil }.disabled(entry.playFrom == nil)
                    }
                }
                GridRow {
                    Text("End").foregroundStyle(.secondary)
                    HStack {
                        Text(Self.clock(end)).monospacedDigit().frame(width: 60, alignment: .leading)
                        Button("Set to Playhead") { setEnd(playhead) }
                        Button("Reset") { entry.playTo = nil }.disabled(entry.playTo == nil)
                    }
                }
                GridRow {
                    Text("Cuts").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        Button("Cut Selection") { cutSelection() }
                            .disabled(selection == nil)
                            .help("Drag across the waveform to select a section, then cut it out.")
                        if cuts.isEmpty {
                            Text("Drag across the waveform to select a section to remove.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(Array(cuts.enumerated()), id: \.offset) { index, cut in
                            HStack {
                                Image(systemName: "scissors").foregroundStyle(.red)
                                Text("\(Self.clock(cut.from)) – \(Self.clock(cut.to))  (\(Self.clock(cut.length)))")
                                    .monospacedDigit()
                                Button { preview(fromTrackTime: cut.from - 4) } label: { Image(systemName: "play.circle") }
                                    .buttonStyle(.borderless)
                                    .help("Hear the jump")
                                Button(role: .destructive) { removeCut(index) } label: { Image(systemName: "xmark.circle") }
                                    .buttonStyle(.borderless)
                                    .help("Put this section back")
                            }
                        }
                    }
                }
                GridRow {
                    Text("Mutes").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        Button("Mute Selection") { muteSelection() }
                            .disabled(selection == nil)
                            .help("Silence the selected moment (e.g. a swear word). The song keeps its length.")
                        ForEach(Array((entry.mutes ?? []).enumerated()), id: \.offset) { index, mute in
                            HStack {
                                Image(systemName: "speaker.slash").foregroundStyle(.blue)
                                Text(String(format: "%@ – %@  (%.1f s)", Self.precise(mute.from), Self.precise(mute.to), mute.length))
                                    .monospacedDigit()
                                Button { preview(fromTrackTime: mute.from - 3) } label: { Image(systemName: "play.circle") }
                                    .buttonStyle(.borderless)
                                Button(role: .destructive) {
                                    entry.mutes?.remove(at: index)
                                    if entry.mutes?.isEmpty == true { entry.mutes = nil }
                                } label: { Image(systemName: "xmark.circle") }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                GridRow {
                    Text("Ending").foregroundStyle(.secondary)
                    HStack {
                        Picker("Ending", selection: fadeBinding) {
                            Text("Hard Stop").tag(0.0)
                            ForEach([1.0, 2, 3, 4, 5, 8, 10, 15], id: \.self) { Text("Fade \(Int($0)) s").tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 140)
                        Button { preview(fromTrackTime: end - max(6, (entry.fadeOutSeconds ?? 0) + 3)) } label: { Image(systemName: "play.circle") }
                            .buttonStyle(.borderless)
                            .help("Hear the ending")
                    }
                }
            }

            if let problem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }

            HStack {
                Button("Reset All") { entry = BlockEntry(trackID: track.id); selection = nil }
                Spacer()
                Button("Cancel", role: .cancel) { stopPreview(); onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { stopPreview(); onSave(cleaned()) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(editedLength < 1)
            }
        }
        .padding(20)
        .frame(minWidth: 720)
        .tint(.encorePink)
        .task { await loadPeaks() }
        .onReceive(timer) { now in
            tick = now
            if let player, player.isPlaying { playhead = trackTime(atEditTime: player.currentTime) }
        }
        .onDisappear { stopPreview() }
    }

    // MARK: Waveform

    private var waveform: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let toX = { (t: Double) in CGFloat(t / max(track.duration, 0.001)) * width }
            let toTime = { (x: CGFloat) in min(max(Double(x / max(width, 1)) * track.duration, 0), track.duration) }
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let bars = max(1, Int(size.width / 3))
                    let mid = size.height / 2
                    for i in 0..<bars {
                        let t = Double(i) / Double(bars) * track.duration
                        let amp = peaks.isEmpty ? 0.3 : CGFloat(peaks[min(peaks.count - 1, Int(Double(i) / Double(bars) * Double(peaks.count)))])
                        let h = max(2, amp * size.height * 0.9)
                        let kept = t >= start && t <= end && !cuts.contains { t >= $0.from && t < $0.to }
                        let rect = CGRect(x: CGFloat(i) * 3, y: mid - h / 2, width: 2, height: h)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1),
                                     with: .color(kept ? .primary.opacity(0.85) : .secondary.opacity(0.25)))
                    }
                }
                // Trimmed-off ends
                Rectangle().fill(.black.opacity(0.25)).frame(width: toX(start))
                Rectangle().fill(.black.opacity(0.25)).frame(width: max(0, width - toX(end))).offset(x: toX(end))
                // Cuts
                ForEach(Array(cuts.enumerated()), id: \.offset) { _, cut in
                    Rectangle().fill(.red.opacity(0.18))
                        .overlay(Rectangle().stroke(.red.opacity(0.6), lineWidth: 1))
                        .frame(width: max(2, toX(cut.to) - toX(cut.from)))
                        .offset(x: toX(cut.from))
                }
                // Mutes
                ForEach(Array((entry.mutes ?? []).enumerated()), id: \.offset) { _, mute in
                    Rectangle().fill(.blue.opacity(0.3))
                        .frame(width: max(2, toX(mute.to) - toX(mute.from)))
                        .offset(x: toX(mute.from))
                }
                // Fade ramp
                if let fade = entry.fadeOutSeconds, fade > 0 {
                    Path { path in
                        let x0 = toX(max(start, end - fade)), x1 = toX(end)
                        path.move(to: CGPoint(x: x0, y: 4))
                        path.addLine(to: CGPoint(x: x1, y: geo.size.height - 4))
                    }
                    .stroke(Color.encorePink, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                }
                // Selection
                if let selection {
                    Rectangle().fill(Color.accentColor.opacity(0.25))
                        .frame(width: max(2, toX(selection.upperBound) - toX(selection.lowerBound)))
                        .offset(x: toX(selection.lowerBound))
                }
                // Playhead
                Rectangle().fill(.orange).frame(width: 2).offset(x: toX(playhead) - 1)
                // Trim handles
                handle(at: toX(start), label: "Start")
                handle(at: toX(end), label: "End")
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let a = toTime(value.startLocation.x), b = toTime(value.location.x)
                        // A drag that starts on a handle moves it.
                        if grabbed == nil, abs(value.translation.width) >= 3 {
                            if abs(value.startLocation.x - toX(start)) <= 10 { grabbed = .start }
                            else if abs(value.startLocation.x - toX(end)) <= 10 { grabbed = .end }
                            else { grabbed = .selection }
                        }
                        if grabbed == .start { setStart(b); return }
                        if grabbed == .end { setEnd(b); return }
                        if abs(value.translation.width) < 3 {
                            playhead = a
                            selection = nil
                        } else {
                            selection = min(a, b)...max(a, b)
                        }
                    }
                    .onEnded { _ in grabbed = nil }
            )
            .clipShape(.rect(cornerRadius: 10))
            .background(RoundedRectangle(cornerRadius: 10).fill(.primary.opacity(0.06)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Waveform of \(track.title). Drag to select a section; click to move the playhead.")
    }

    private func handle(at x: CGFloat, label: String) -> some View {
        Capsule()
            .fill(Color.encorePink)
            .frame(width: 6)
            .overlay(alignment: .top) {
                Text(label).font(.caption2.weight(.semibold)).fixedSize()
                    .padding(.horizontal, 3).background(Color.encorePink, in: .capsule).foregroundStyle(.white)
            }
            .offset(x: x - 3)
            .allowsHitTesting(false)
    }

    // MARK: Edits

    private var fadeBinding: Binding<Double> {
        Binding(get: { entry.fadeOutSeconds ?? 0 }, set: { entry.fadeOutSeconds = $0 > 0 ? $0 : nil })
    }

    private func setStart(_ time: Double) {
        let value = min(max(0, time), end - 1)
        entry.playFrom = value < 0.05 ? nil : value
    }

    private func setEnd(_ time: Double) {
        let value = max(min(track.duration, time), start + 1)
        entry.playTo = value > track.duration - 0.05 ? nil : value
    }

    private func cutSelection() {
        guard let selection, selection.upperBound - selection.lowerBound >= 0.2 else { return }
        var all = entry.cuts ?? []
        all.append(BlockEntry.Cut(from: selection.lowerBound, to: selection.upperBound))
        entry.cuts = all
        entry.cuts = entry.keptCuts(from: 0, to: track.duration)
        self.selection = nil
        playhead = selection.lowerBound
    }

    private func muteSelection() {
        guard let selection, selection.upperBound - selection.lowerBound >= 0.05 else { return }
        var all = entry.mutes ?? []
        all.append(BlockEntry.Cut(from: selection.lowerBound, to: selection.upperBound))
        entry.mutes = all.sorted { $0.from < $1.from }
        self.selection = nil
    }

    static func precise(_ seconds: Double) -> String {
        String(format: "%d:%05.2f", Int(seconds) / 60, seconds.truncatingRemainder(dividingBy: 60))
    }

    private func removeCut(_ index: Int) {
        let shown = cuts
        guard shown.indices.contains(index) else { return }
        let target = shown[index]
        entry.cuts = (entry.cuts ?? []).filter { !($0.from < target.to && $0.to > target.from) }
        if entry.cuts?.isEmpty == true { entry.cuts = nil }
    }

    /// Drops cuts outside the trimmed range and empty values, so the file stays tidy.
    private func cleaned() -> BlockEntry {
        var value = entry
        let kept = value.keptCuts(from: start, to: end)
        value.cuts = kept.isEmpty ? nil : kept
        if value.mutes?.isEmpty == true { value.mutes = nil }
        return value
    }

    // MARK: Preview

    /// Where an edit-time position (seconds into the edited song) is in the track.
    private func trackTime(atEditTime time: Double) -> Double {
        var position = start + time
        for cut in cuts where position >= cut.from { position += cut.length }
        return min(position, end)
    }

    /// The edit-time position of a track time (inside a cut: where the cut lands).
    private func editTime(atTrackTime time: Double) -> Double {
        let clamped = min(max(time, start), end)
        var removed = 0.0
        for cut in cuts where cut.from < clamped { removed += min(clamped, cut.to) - cut.from }
        return max(0, clamped - start - removed)
    }

    private func preview(fromTrackTime time: Double) { preview(from: editTime(atTrackTime: time)) }

    private func preview(from editPosition: Double) {
        stopPreview()
        problem = nil
        isRendering = true
        let edited = cleaned(), track = track, url = packageURL.appending(path: track.file)
        Task {
            let file = await Task.detached(priority: .userInitiated) { () -> URL? in
                let rate = 44_100.0
                guard let source = try? AudioIO.read(url, at: rate) else { return nil }
                let channels = MixRenderer.renderEdited(edited, track: track, source: source, sampleRate: rate)
                let out = FileManager.default.temporaryDirectory.appending(path: "encore-song-edit-\(UUID().uuidString).m4a")
                guard (try? AudioIO.writeAAC(channels, sampleRate: rate, to: out)) != nil else { return nil }
                return out
            }.value
            isRendering = false
            guard let file, let made = try? AVAudioPlayer(contentsOf: file) else {
                problem = "Couldn’t play this song’s audio."
                return
            }
            made.currentTime = min(max(0, editPosition), max(0, made.duration - 0.5))
            player = made
            made.play()
        }
    }

    private func stopPreview() {
        player?.stop()
        player = nil
    }

    private func loadPeaks() async {
        let path = track.waveform ?? "waveforms/\(track.id).json"
        let url = packageURL.appending(path: path)
        let loaded = await Task.detached(priority: .utility) { () -> [Float] in
            guard let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(WaveformFile.self, from: data) else { return [] }
            return file.peaks
        }.value
        peaks = loaded
    }

    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
