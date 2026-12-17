import AppKit
import EncoreKit
import SwiftUI

// Song sets on the Mac: the Tonight Sets shelf, the set bands on the hero timeline, the Now Playing set chip
// and Sets popover, and the shared status helpers. Every view here is only shown when `manifest.hasSets`.

// MARK: - Status and helpers

enum SetStatus: Equatable {
    case playing, upNext, done, later

    var label: String? {
        switch self {
        case .playing: "Playing"
        case .upNext: "Up Next"
        case .done: "Done"
        case .later: nil
        }
    }
}

@MainActor
enum SetsUI {
    /// Playing (the current set), Up Next (the next set, or one a change is moving to), Done (earlier in order).
    static func status(of set: MixSet, manifest: Manifest, engine: PlaybackEngine) -> SetStatus {
        if engine.currentSetID == set.id { return .playing }
        if engine.nextSetID == set.id || engine.pendingSetID == set.id { return .upNext }
        let order = manifest.orderedSets.map(\.id)
        if let current = engine.currentSetID, let currentIndex = order.firstIndex(of: current),
           let index = order.firstIndex(of: set.id), index < currentIndex {
            return .done
        }
        return .later
    }

    /// The set's own art, else its first song's art; nil when neither file exists (the card draws a gradient).
    static func artURL(for set: MixSet, manifest: Manifest, packageURL: URL?) -> URL? {
        guard let packageURL else { return nil }
        var paths: [String] = []
        if let art = set.art { paths.append(art) }
        if let first = set.firstTrackID, let art = manifest.tracks[first]?.art { paths.append(art) }
        for path in paths {
            let url = packageURL.appending(path: path)
            if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { return url }
        }
        return nil
    }

    /// "At 8:15 PM", "When you tap", "After Dinner".
    static func startText(_ set: MixSet, manifest: Manifest) -> String {
        set.startDescription(previous: manifest.previousSet(before: set.id))
    }

    static func kindSymbol(_ kind: MixSet.Kind) -> String {
        switch kind {
        case .background: "speaker.wave.2"
        case .dance: "music.note.list"
        case .performance: "star"
        case .ceremony: "sparkles"
        case .entrance: "figure.walk"
        case .groupDance: "person.3"
        case .slow: "heart"
        case .custom: "rectangle.stack"
        }
    }

    /// "Start Dance Party" while that set is waiting on a set-end hold, else "Go to Dance Party".
    static func goTitle(for set: MixSet, engine: PlaybackEngine) -> String {
        engine.holdingForSetID == set.id ? "Start \(set.name)" : "Go to \(set.name)"
    }

    /// A stable string that changes when the sets, their blocks or the transitions change (keys the band cache).
    static func signature(_ manifest: Manifest) -> String {
        guard manifest.hasSets else { return "" }
        let sets = manifest.orderedSets.map { set in
            "\(set.id):\(set.timeline.map { "\($0.id)#\($0.entries.count)" }.joined(separator: ","))"
        }
        return manifest.event.name + "|" + sets.joined(separator: ";") + "|\(manifest.transitions.count)"
    }
}

// MARK: - Art

/// A set's art, or a soft gradient (hue from the set id) when it has none.
struct SetArtView: View {
    let url: URL?
    let seed: String

    var body: some View {
        if let url {
            CoverImage(url: url)
        } else {
            let hue = Double(seed.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
            LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.78),
                                    Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.70, brightness: 0.42)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    Image(systemName: "music.note.list")
                        .font(.title)
                        .foregroundStyle(.white.opacity(0.65))
                        .accessibilityHidden(true)
                }
        }
    }
}

/// Pressed state for the big shelf cards: a light dim and shrink.
private struct SetCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

// MARK: - Wrapping rows

/// Lays its views out left to right and starts a new row when the width runs out, so nothing sits past the window's edge.
struct WrappingRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(in: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(in width: CGFloat, subviews: Subviews) -> [CGRect] {
        var result: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            // One view wider than the whole row: shrink it (its text truncates).
            if size.width > width { size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            // Half a point of slack: a row measured at its exact width must not wrap from rounding.
            if x > 0, x + size.width > width + 0.5 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            result.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return result
    }
}

// MARK: - Tonight: Sets shelf

struct SetsShelf: View {
    let manifest: Manifest
    let packageURL: URL?
    /// The set the Night shelf shows.
    let selectedSetID: String?
    let onSelect: (String) -> Void
    let onGo: (String) -> Void
    @Environment(AppModel.self) private var model

    /// What the Tonight page scrolls to.
    static func cardID(_ setID: String) -> String { "set-card-\(setID)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sets")
                .font(.title2.bold())
                .foregroundStyle(.primary)

            // Every set is on the page (more rows, not a row running off the side): all the Go buttons stay reachable.
            WrappingRow(spacing: 16) {
                    ForEach(manifest.orderedSets) { set in
                        SetCard(set: set, manifest: manifest, packageURL: packageURL,
                                status: SetsUI.status(of: set, manifest: manifest, engine: model.engine),
                                isSelected: set.id == selectedSetID,
                                goTitle: SetsUI.goTitle(for: set, engine: model.engine),
                                isHolding: model.engine.holdingForSetID == set.id,
                                onSelect: { onSelect(set.id) }, onGo: { onGo(set.id) })
                            // The scroll target reaches below the card, so it stops clear of the floating player.
                            .background { Color.clear.padding(.bottom, -100).id(Self.cardID(set.id)) }
                    }
            }
        }
    }
}

struct SetCard: View {
    let set: MixSet
    let manifest: Manifest
    let packageURL: URL?
    let status: SetStatus
    let isSelected: Bool
    let goTitle: String
    let isHolding: Bool
    let onSelect: () -> Void
    let onGo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 8) {
                    SetArtView(url: SetsUI.artURL(for: set, manifest: manifest, packageURL: packageURL), seed: set.id)
                        .frame(width: 200, height: 112)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(alignment: .topLeading) { badge.padding(8) }
                        .overlay(alignment: .topTrailing) { if set.end.mode == .loop { loopGlyph.padding(8) } }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(set.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(set.kind.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(SetsUI.startText(set, manifest: manifest))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .frame(width: 200, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SetCardPressStyle())
            .accessibilityLabel("\(set.name), \(set.kind.displayName), \(SetsUI.startText(set, manifest: manifest))\(status.label.map { ", \($0)" } ?? ""), show songs")

            goControl
        }
        .padding(10)
        .frame(width: 220, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(isSelected ? Color.encorePink : Color.white.opacity(0.12), lineWidth: isSelected ? 2 : 1)
                )
        )
        .contextMenu {
            Button(goTitle, systemImage: "arrow.right.circle", action: onGo)
                .disabled(status == .playing)
            Button("Show Songs", systemImage: "music.note.list", action: onSelect)
        }
    }

    @ViewBuilder private var badge: some View {
        switch status {
        case .playing:
            Text("Playing")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(Color.encorePink))
        case .upNext:
            Text("Up Next")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(.white))
        case .done:
            Text("Done")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.55)))
        case .later:
            EmptyView()
        }
    }

    private var loopGlyph: some View {
        Image(systemName: "repeat")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(Circle().fill(Color.black.opacity(0.5)))
            .accessibilityLabel("Loops")
    }

    @ViewBuilder private var goControl: some View {
        if status == .playing && !isHolding {
            Text("Playing now")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 26)
        } else if isHolding {
            Button(action: onGo) {
                Text(goTitle).lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(Color.encorePink)
            .controlSize(.small)
        } else {
            Button(action: onGo) {
                Text(goTitle).lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
    }
}

// MARK: - Tonight: set bands on the hero timeline

/// One set's planned length, laid out on its own (not chained), for the hero timeline.
struct SetBand: Identifiable, Equatable {
    let id: String
    let set: MixSet
    let duration: Double
    /// This set's planned items, starting at 0.
    let items: [MixSchedule.Item]

    var loops: Bool { self.set.end.mode == .loop }

    static func make(manifest: Manifest) -> [SetBand] {
        guard manifest.hasSets else { return [] }
        return manifest.orderedSets.map { set in
            let schedule = MixSchedule(manifest: manifest, setID: set.id, chain: false)
            return SetBand(id: set.id, set: set, duration: schedule.totalDuration,
                           items: schedule.items.filter { $0.setID == set.id })
        }
    }
}

/// The night as labelled bands, one per set (width = the set's planned length, ↻ for loops). The playing set's
/// band holds its block segments and moment diamonds; the playhead moves inside it.
struct SetBandsTimeline: View {
    let manifest: Manifest
    let bands: [SetBand]
    let segmentColor: (Block, Int) -> Color
    @Environment(AppModel.self) private var model

    private var engine: PlaybackEngine { model.engine }
    private let gap: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            let weights = bands.map { max($0.duration, 1) }
            let totalWeight = max(weights.reduce(0, +), 1)
            let usable = max(geo.size.width - gap * CGFloat(max(bands.count - 1, 0)), 1)
            let widths = weights.map { CGFloat($0 / totalWeight) * usable }
            let xs = offsets(widths)

            ZStack(alignment: .topLeading) {
                ForEach(Array(bands.enumerated()), id: \.element.id) { index, band in
                    bandView(band, width: widths[index])
                        .offset(x: xs[index])
                }

                if let index = bands.firstIndex(where: { $0.id == engine.currentSetID }) {
                    let x = xs[index] + widths[index] * CGFloat(playFraction(in: bands[index]))
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2, height: 22)
                        .offset(x: max(0, min(geo.size.width - 2, x - 1)), y: 13)
                        .accessibilityLabel("Playhead in \(bands[index].set.name)")
                }
            }
        }
        .frame(height: 40)
    }

    private func offsets(_ widths: [CGFloat]) -> [CGFloat] {
        var result: [CGFloat] = []
        var cursor: CGFloat = 0
        for width in widths {
            result.append(cursor)
            cursor += width + gap
        }
        return result
    }

    private func bandView(_ band: SetBand, width: CGFloat) -> some View {
        let isCurrent = band.id == engine.currentSetID
        let status = SetsUI.status(of: band.set, manifest: manifest, engine: engine)
        return VStack(alignment: .leading, spacing: 4) {
            Text(band.loops ? "↻ \(band.set.name)" : band.set.name)
                .font(.caption2.weight(isCurrent ? .semibold : .regular))
                .foregroundStyle(isCurrent ? Color.primary : Color.secondary)
                .lineLimit(1)
                .frame(width: width, height: 14, alignment: .leading)
                .help("\(band.set.name) · \(band.set.kind.displayName)\(band.loops ? " · loops" : "")")

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(status == .done ? 0.24 : isCurrent ? 0.14 : 0.10))
                    .frame(width: width, height: 12)

                if isCurrent { segments(for: band, width: width) }
            }
            .frame(width: width, height: 12, alignment: .leading)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(band.set.name)\(band.loops ? ", loops" : "")\(status.label.map { ", \($0)" } ?? "")")
    }

    @ViewBuilder
    private func segments(for band: SetBand, width: CGFloat) -> some View {
        let total = max(band.duration, 1)
        let mainBlocks = band.set.timeline.filter { $0.kind == .main }
        ForEach(Array(mainBlocks.enumerated()), id: \.element.id) { index, block in
            let span = blockSpan(block, in: band)
            let startX = CGFloat(span.start / total) * width
            let segWidth = max(6, CGFloat((span.end - span.start) / total) * width - 2)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(segmentColor(block, index))
                .frame(width: segWidth, height: 12)
                .offset(x: min(startX, max(0, width - segWidth)))
                .help("\(block.name) · \(block.entries.count) songs")
        }

        ForEach(momentMarkers(in: band)) { marker in
            Rectangle()
                .fill(Color.white)
                .frame(width: 9, height: 9)
                .rotationEffect(.degrees(45))
                .shadow(color: .black.opacity(0.5), radius: 2)
                .offset(x: max(0, min(width - 9, CGFloat(marker.start / total) * width - 4.5)))
                .help(marker.moment.name)
                .accessibilityLabel("\(marker.moment.name) moment marker")
        }
    }

    private func blockSpan(_ block: Block, in band: SetBand) -> (start: Double, end: Double) {
        let items = band.items.filter { $0.blockID == block.id }
        if let first = items.first, let last = items.last { return (first.start, last.end) }
        return (0, 0)
    }

    private struct MomentMarker: Identifiable {
        let moment: Moment
        let start: Double
        var id: String { moment.id }
    }

    private func momentMarkers(in band: SetBand) -> [MomentMarker] {
        manifest.moments.compactMap { moment in
            guard let block = band.set.timeline.first(where: { $0.momentID == moment.id })
                ?? band.set.timeline.first(where: { $0.id == moment.blockID }) else { return nil }
            return MomentMarker(moment: moment, start: blockSpan(block, in: band).start)
        }
    }

    /// How far through its band's planned length the night is (a looping set wraps each pass).
    private func playFraction(in band: SetBand) -> Double {
        guard band.duration > 0, let current = engine.currentItem else { return 0 }
        let items = engine.timeline
        guard var index = items.firstIndex(where: { $0.id == current.id }) else { return 0 }
        while index > 0, items[index - 1].setID == band.id { index -= 1 }
        let offset = max(0, engine.mixTime - items[index].start)
        let position = band.loops ? offset.truncatingRemainder(dividingBy: band.duration) : min(offset, band.duration)
        return position / band.duration
    }
}

// MARK: - Now Playing: set chip and Sets popover

/// The current set's name, in the Now Playing toolbar.
struct SetNameChip: View {
    let set: MixSet

    var body: some View {
        // Not the kind's symbol: a background set's is a speaker, which reads as a second volume button.
        Label(set.name, systemImage: "rectangle.stack")
            .labelStyle(.titleAndIcon)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .accessibilityLabel("Sets. Current set: \(set.name)")
    }
}

/// Every set with its state and "Go to", the timing for the change, and the pending / timed change rows.
struct SetsPopover: View {
    @Environment(AppModel.self) private var model
    /// nil = each set's own `entry.timing`.
    @State private var timingChoice: MixSet.Entry.Timing?

    private var engine: PlaybackEngine { model.engine }

    var body: some View {
        if let manifest = engine.manifest {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Sets").font(.headline)
                    Spacer()
                    Picker("Change at", selection: $timingChoice) {
                        Text("Set's Default").tag(MixSet.Entry.Timing?.none)
                        ForEach(MixSet.Entry.Timing.allCases, id: \.self) { timing in
                            Text(timing.displayName).tag(MixSet.Entry.Timing?.some(timing))
                        }
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    .accessibilityLabel("When to change sets")
                }

                pendingRow(manifest)
                scheduledRow(manifest)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(manifest.orderedSets) { set in
                                row(set, manifest: manifest).id(set.id)
                            }
                        }
                    }
                    .scrollIndicators(.visible)
                    .frame(maxHeight: 380)
                    // Opens with the playing set at the top, so the next one shows right under it.
                    .onAppear { if let id = engine.currentSetID { proxy.scrollTo(id, anchor: .top) } }
                    .onChange(of: engine.currentSetID) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .top) } }
                    }
                }
            }
            .padding(16)
            .frame(width: 380)
        }
    }

    // MARK: Rows

    private func row(_ set: MixSet, manifest: Manifest) -> some View {
        let status = SetsUI.status(of: set, manifest: manifest, engine: engine)
        let isHolding = engine.holdingForSetID == set.id
        let timing = (timingChoice ?? set.entry.timing).skipTiming
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                SetArtView(url: SetsUI.artURL(for: set, manifest: manifest, packageURL: model.stageParty?.url), seed: set.id)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(set.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text("\(set.kind.displayName) · \(SetsUI.startText(set, manifest: manifest))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if let label = status.label {
                    Text(label)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .foregroundStyle(status == .playing ? Color.white : status == .upNext ? Color.black : Color.primary)
                        .background(Capsule().fill(status == .playing ? Color.encorePink : status == .upNext ? Color.white : Color.primary.opacity(0.14)))
                }
            }

            if isHolding {
                Button { engine.goToSet(set.id) } label: {
                    Label(SetsUI.goTitle(for: set, engine: engine), systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Color.encorePink)
            } else if status != .playing {
                Button { engine.goToSet(set.id, timing: timing) } label: {
                    Text(SetsUI.goTitle(for: set, engine: engine)).lineLimit(1).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .help("Move to \(set.name) \(timingChoice == nil ? "at its own timing" : "on \(timing.displayName.lowercased())")")
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
    }

    @ViewBuilder
    private func pendingRow(_ manifest: Manifest) -> some View {
        if let pendingID = engine.pendingSetID, let set = manifest.set(id: pendingID) {
            banner {
                Label("Moving to \(set.name) in \(ManifestSummary.clock(engine.secondsUntilSkip ?? 0))", systemImage: "arrow.right.circle")
                    .monospacedDigit()
                Spacer(minLength: 8)
                Button("Cancel") { engine.cancelSetChange() }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private func scheduledRow(_ manifest: Manifest) -> some View {
        if let upcoming = engine.scheduledSetChange, let set = manifest.set(id: upcoming.setID) {
            banner {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, upcoming.fireDate.timeIntervalSince(context.date))
                    Label("\(set.name) starts in \(ManifestSummary.clock(remaining))", systemImage: "clock")
                        .monospacedDigit()
                }
                Spacer(minLength: 8)
                Button("Cancel") { engine.cancelScheduledSetChange() }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                Button("+5 min") { engine.postponeScheduledSetChange(by: 300) }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
    }

    private func banner<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 8) { content() }
            .font(.callout)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.encorePink.opacity(0.16)))
    }
}

// MARK: - Start button for a set-end hold

/// "Start <set>" while a set-end hold waits: same capsule and states as the Mic button's "Resume Music" capsule.
struct StartSetButton: View {
    let setName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "play.fill")
                Text("Start \(setName)")
                Text("M").font(.caption.weight(.semibold)).opacity(0.7)
            }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .tint(Color.encorePink)
        .accessibilityLabel("Start \(setName)")
        .help("Start \(setName) (M)")
        .transition(.scale.combined(with: .opacity))
    }
}
