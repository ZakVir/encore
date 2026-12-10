import EncoreKit
import SwiftUI

// MARK: - Set inspector card

/// Studio's floating glass card for the selected set: name, kind, how it starts and ends, its level and how the
/// night enters it. Every change goes through `onChange` (the editor writes it into the manifest with undo);
/// the text, time and level controls keep a draft and commit when editing finishes.
struct SetInspector: View {
    let set: MixSet
    let manifest: Manifest
    let onChange: (MixSet) -> Void
    let onMakeLoop: () -> Void
    let onMakeExit: () -> Void
    /// Shows a transition in the Transition card (so its style and length can be edited).
    let onSelectTransition: (String) -> Void
    let onPreview: (String) -> Void

    @State private var nameDraft = ""
    @State private var timeDraft = ""
    @State private var levelDraft = 0.0
    @FocusState private var nameFocused: Bool
    @FocusState private var timeFocused: Bool

    private let labelWidth: CGFloat = 62

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Set")
                    .font(.headline)
                Spacer()
                Text(set.kind.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    basicsSection
                    startSection
                    endSection
                    levelSection
                    entrySection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
        }
        .frame(width: 320)
        .frame(maxHeight: 660)
        .tint(.encorePink)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .onAppear(perform: syncDrafts)
        .onChange(of: set.id) { _, _ in syncDrafts() }
        .onChange(of: set.name) { _, name in if !nameFocused { nameDraft = name } }
        .onChange(of: set.start.time) { _, time in if !timeFocused { timeDraft = time ?? "" } }
        .onChange(of: set.levelDB) { _, level in levelDraft = level }
        .onChange(of: nameFocused) { _, focused in if !focused { commitName() } }
        .onChange(of: timeFocused) { _, focused in if !focused { commitTime() } }
    }

    // MARK: Sections

    private var basicsSection: some View {
        section("Basics") {
            row("Name") {
                TextField("Set name", text: $nameDraft)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .focused($nameFocused)
                    .onSubmit(commitName)
            }
            row("Kind") {
                Picker("Kind", selection: bind(\.kind)) {
                    ForEach(MixSet.Kind.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .labelsHidden()
            }
            row("Style") {
                Picker("Style", selection: bind(\.style)) {
                    ForEach(MixSet.Style.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Mix blends songs together. Playlist plays each song on its own, with your trims, cuts and fades.")
            }
            if set.isPlaylist {
                row("Gap") {
                    Stepper(value: gapBinding, in: 0...10, step: 0.5) {
                        Text(set.gapSeconds ?? 0 == 0 ? "None" : String(format: "%.1f s", set.gapSeconds ?? 0))
                            .font(.body.monospacedDigit())
                    }
                    .accessibilityLabel("Silence between songs")
                }
                Text("Edit a song's start, end, cuts and fade: double-click it in the set.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var startSection: some View {
        section("Start") {
            row("When") {
                Picker("Start", selection: startModeBinding) {
                    Text("When I Tap").tag(MixSet.Start.Mode.manual)
                    Text("At a Time").tag(MixSet.Start.Mode.atTime)
                    Text("After Previous Set").tag(MixSet.Start.Mode.afterPrevious)
                }
                .labelsHidden()
            }
            if set.start.mode == .atTime {
                row("Time") {
                    TextField("HH:mm", text: $timeDraft)
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .font(.body.monospacedDigit())
                        .frame(width: 80)
                        .focused($timeFocused)
                        .onSubmit(commitTime)
                        .accessibilityLabel("Start time, 24-hour HH:mm")
                    Text("24-hour")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var endSection: some View {
        section("End") {
            row("When") {
                Picker("End", selection: bind(\.end.mode)) {
                    Text("Loop").tag(MixSet.End.Mode.loop)
                    Text("Next Set").tag(MixSet.End.Mode.nextSet)
                    Text("Stop").tag(MixSet.End.Mode.stop)
                    Text("Hold").tag(MixSet.End.Mode.hold)
                }
                .labelsHidden()
            }

            switch set.end.mode {
            case .loop:
                loopControls
            case .nextSet:
                nextSetPicker
                exitControls
            case .hold, .stop:
                nextSetPicker
                fadeRow
            }
        }
    }

    @ViewBuilder private var loopControls: some View {
        let candidates = SetLinks.loopCandidates(in: manifest, set: set)
        let selected = set.end.loopTransitionID.flatMap { id in candidates.contains { $0.id == id } ? id : nil }
        row("Loop with") {
            Picker("Loop transition", selection: optionalBinding(selected) { id in
                var next = set
                next.end.loopTransitionID = id
                return next
            }) {
                Text("None").tag(String?.none)
                ForEach(candidates) { transition in
                    Text(transitionLabel(transition)).tag(Optional(transition.id))
                }
            }
            .labelsHidden()
        }
        if selected == nil {
            Text(candidates.isEmpty
                 ? "No transition goes from the last song back to the first block yet."
                 : "Pick a transition, or make a new one.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if !candidates.contains(where: { $0.id == SetLinks.loopID(set) }) {
            Button("Make Loop Transition", action: onMakeLoop)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(set.lastTrackID == nil)
        }
        HStack(spacing: 8) { transitionButtons(selected) }
    }

    @ViewBuilder private var exitControls: some View {
        let next = manifest.nextSet(after: set.id)
        let candidates = SetLinks.exitCandidates(in: manifest, set: set)
        let selected = set.end.exitTransitionID.flatMap { id in candidates.contains { $0.id == id } ? id : nil }
        if let next {
            row("Into \(next.name)") {
                Picker("Exit transition", selection: optionalBinding(selected) { id in
                    var updated = set
                    updated.end.exitTransitionID = id
                    return updated
                }) {
                    Text("None").tag(String?.none)
                    ForEach(candidates) { transition in
                        Text(transitionLabel(transition)).tag(Optional(transition.id))
                    }
                }
                .labelsHidden()
            }
            if !candidates.contains(where: { $0.id == SetLinks.exitID(set) }) {
                Button("Make Transition", action: onMakeExit)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(set.lastTrackID == nil || next.firstTrackID == nil)
            }
            HStack(spacing: 8) { transitionButtons(selected) }
        } else {
            Text("No set follows this one. Pick the next set above.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var nextSetPicker: some View {
        let others = manifest.orderedSets.filter { $0.id != set.id }
        row("Next set") {
            Picker("Next set", selection: bind(\.end.nextSetID)) {
                Text("Next in Order").tag(String?.none)
                ForEach(others) { Text($0.name).tag(Optional($0.id)) }
            }
            .labelsHidden()
        }
    }

    private var fadeRow: some View {
        row("Fade out") {
            Stepper(value: fadeBinding, in: 0...10, step: 0.5) {
                Text(Self.seconds(set.end.fadeSeconds))
                    .font(.body.monospacedDigit())
            }
        }
    }

    private var levelSection: some View {
        section("Level") {
            row("Volume") {
                Slider(value: $levelDraft, in: MixSet.levelRange, step: 1, onEditingChanged: { editing in
                    if !editing { commitLevel() }
                })
                .accessibilityLabel("Set level")
                .accessibilityValue(MixSet.dbLabel(levelDraft))
                Text(MixSet.dbLabel(levelDraft))
                    .font(.body.monospacedDigit())
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }

    private var entrySection: some View {
        section("Entry") {
            row("Style") {
                Picker("Entry style", selection: bind(\.entry.technique)) {
                    ForEach(entryTechniques, id: \.self) { Text($0.displayName).tag($0) }
                }
                .labelsHidden()
            }
            row("When") {
                Picker("Entry timing", selection: bind(\.entry.timing)) {
                    ForEach(MixSet.Entry.Timing.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .labelsHidden()
            }
            row("Length") {
                Stepper(value: bind(\.entry.lengthBars), in: 1...16) {
                    Text("\(set.entry.lengthBars) \(set.entry.lengthBars == 1 ? "bar" : "bars")")
                        .font(.body.monospacedDigit())
                }
            }
            row("Land on") {
                Stepper(value: bind(\.entry.entryCueRank), in: 1...5) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Cue \(set.entry.entryCueRank)")
                            .font(.body.monospacedDigit())
                        Text(cueLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    /// Transitions that start from the last song, with the style and length: "→ Saffron Skies · Blend 8 bars".
    private func transitionLabel(_ transition: EncoreKit.Transition) -> String {
        let to = manifest.tracks[transition.to]?.title ?? transition.to
        return "→ \(to) · \(transition.technique.displayName) \(transition.lengthBars) bars"
    }

    @ViewBuilder private func transitionButtons(_ id: String?) -> some View {
        Spacer(minLength: 0)
        Button {
            if let id { onSelectTransition(id) }
        } label: {
            Label("Edit", systemImage: "slider.horizontal.3")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(id == nil)
        .help("Show this transition in the Transition card")
        Button {
            if let id { onPreview(id) }
        } label: {
            Label("Preview", systemImage: "play.fill")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(id == nil)
        .help("Play this transition. Pause the party first.")
    }

    private var entryTechniques: [Technique] {
        let allowed = MixSet.Entry.allowedTechniques
        return allowed.contains(set.entry.technique) ? allowed : [set.entry.technique] + allowed
    }

    /// The label of the first song's entry cue the set lands on, e.g. "Chorus" or "No cue".
    private var cueLabel: String {
        guard let first = set.firstTrackID, let track = manifest.tracks[first] else { return "No first song" }
        guard let cue = track.entryCues.first(where: { $0.rank == set.entry.entryCueRank }) else { return "No cue with that rank" }
        return "\(cue.label) · bar \(cue.bar)"
    }

    // MARK: Layout helpers

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            content()
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: labelWidth, alignment: .leading)
            HStack(spacing: 8) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Bindings and drafts

    private var gapBinding: Binding<Double> {
        Binding(get: { set.gapSeconds ?? 0 }, set: { value in
            var updated = set
            updated.gapSeconds = value > 0 ? value : nil
            onChange(updated)
        })
    }

    private func bind<Value>(_ keyPath: WritableKeyPath<MixSet, Value>) -> Binding<Value> {
        Binding(
            get: { set[keyPath: keyPath] },
            set: { value in
                var next = set
                next[keyPath: keyPath] = value
                onChange(next)
            }
        )
    }

    private func optionalBinding(_ current: String?, make: @escaping (String?) -> MixSet) -> Binding<String?> {
        Binding(get: { current }, set: { onChange(make($0)) })
    }

    private var startModeBinding: Binding<MixSet.Start.Mode> {
        Binding(
            get: { set.start.mode },
            set: { mode in
                var next = set
                next.start.mode = mode
                if mode == .atTime {
                    next.start.time = next.start.time ?? manifest.event.startTime.flatMap(Self.normalizedTime) ?? "19:00"
                } else {
                    next.start.time = nil
                }
                onChange(next)
            }
        )
    }

    private var fadeBinding: Binding<Double> {
        Binding(
            get: { set.end.fadeSeconds },
            set: { seconds in
                var next = set
                next.end.fadeOutSeconds = seconds
                onChange(next)
            }
        )
    }

    private func syncDrafts() {
        nameDraft = set.name
        timeDraft = set.start.time ?? ""
        levelDraft = set.levelDB
    }

    private func commitName() {
        let trimmed = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { nameDraft = set.name; return }
        guard trimmed != set.name else { return }
        var next = set
        next.name = trimmed
        onChange(next)
    }

    private func commitTime() {
        guard set.start.mode == .atTime else { return }
        guard let normalized = Self.normalizedTime(timeDraft) else { timeDraft = set.start.time ?? ""; return }
        timeDraft = normalized
        guard normalized != set.start.time else { return }
        var next = set
        next.start.time = normalized
        onChange(next)
    }

    private func commitLevel() {
        let level = min(max(levelDraft.rounded(), MixSet.levelRange.lowerBound), MixSet.levelRange.upperBound)
        guard level != set.levelDB else { return }
        var next = set
        next.levelDB = level
        onChange(next)
    }

    /// "8:15", "20:15" → "08:15", "20:15"; nil if it isn't a 24-hour time.
    static func normalizedTime(_ text: String) -> String? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute), parts[1].count == 2 else { return nil }
        return String(format: "%02d:%02d", hour, minute)
    }

    private static func seconds(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value)) s" : String(format: "%.1f s", value)
    }
}

extension MixSet {
    /// "−8 dB" (a real minus sign), "0 dB".
    static func dbLabel(_ level: Double) -> String {
        let rounded = Int(level.rounded())
        return rounded == 0 ? "0 dB" : "\(rounded < 0 ? "−" : "+")\(abs(rounded)) dB"
    }

    var levelLabel: String { Self.dbLabel(levelDB) }
}

// MARK: - Loop / exit transitions

/// Finding and making the transitions a set uses to loop or to hand over to the next set.
enum SetLinks {
    static func loopID(_ set: MixSet) -> String { "tr-loop-\(set.id)" }
    static func exitID(_ set: MixSet) -> String { "tr-exit-\(set.id)" }

    /// Songs of the set's first block (the first one that has songs).
    static func firstBlockTrackIDs(_ set: MixSet) -> [String] {
        set.timeline.first { !$0.entries.isEmpty }?.entries.map(\.trackID) ?? []
    }

    /// Transitions from the set's last song to a song in its first block.
    static func loopCandidates(in manifest: Manifest, set: MixSet) -> [EncoreKit.Transition] {
        guard let last = set.lastTrackID else { return [] }
        let firsts = Set(firstBlockTrackIDs(set))
        return manifest.transitions.filter { $0.from == last && firsts.contains($0.to) }
    }

    /// Transitions from the set's last song to the next set's first song.
    static func exitCandidates(in manifest: Manifest, set: MixSet) -> [EncoreKit.Transition] {
        guard let last = set.lastTrackID, let first = manifest.nextSet(after: set.id)?.firstTrackID else { return [] }
        return manifest.transitions.filter { $0.from == last && $0.to == first }
    }

    /// The transitions Studio lists for a set: between consecutive songs, plus its loop and exit transitions.
    static func visibleTransitions(in manifest: Manifest, set: MixSet) -> [(transition: EncoreKit.Transition, tag: String?)] {
        var result: [(transition: EncoreKit.Transition, tag: String?)] = []
        var seen = Set<String>()
        let order = set.playOrder
        for pair in zip(order, order.dropFirst()) {
            if let t = manifest.transitions.first(where: { $0.from == pair.0 && $0.to == pair.1 }), seen.insert(t.id).inserted {
                result.append((t, nil))
            }
        }
        if set.end.mode == .loop, let id = set.end.loopTransitionID, let t = manifest.transition(id: id), seen.insert(id).inserted {
            result.append((t, "Loop"))
        }
        if set.end.mode == .nextSet, let id = set.end.exitTransitionID, let t = manifest.transition(id: id), seen.insert(id).inserted {
            result.append((t, "Into \(manifest.nextSet(after: set.id)?.name ?? "next set")"))
        }
        return result
    }

    /// Where an 8-bar transition out of `track` should start: the last phrase start at or after bar count − 8 that
    /// still fits, else the last phrase start that fits, else the last phrase start, else bar count − 8.
    static func lastPhraseStart(in track: Track, length: Int = 8) -> Int {
        let bars = track.barCount
        let starts = track.phrases.map(\.startBar).sorted()
        let fitting = starts.filter { $0 + length <= bars + 1 }
        if let start = fitting.last(where: { $0 >= bars - length }) { return start }
        if let start = fitting.last { return start }
        if let start = starts.last { return start }
        return max(1, bars - length)
    }

    static func blend(id: String, from: String, to: String, reason: String, in manifest: Manifest) -> EncoreKit.Transition? {
        guard let outgoing = manifest.tracks[from], manifest.tracks[to] != nil else { return nil }
        return EncoreKit.Transition(id: id, from: from, to: to, technique: .blend, outBar: lastPhraseStart(in: outgoing),
                                    inBar: 1, lengthBars: 8, reason: reason,
                                    qc: QCResult(status: .unchecked, notes: ["Added in Studio"]), dirty: true)
    }

    /// A new `tr-loop-<set id>` from the last song back to the first one.
    static func makeLoopTransition(for set: MixSet, in manifest: Manifest) -> EncoreKit.Transition? {
        guard let last = set.lastTrackID, let first = firstBlockTrackIDs(set).first else { return nil }
        return blend(id: loopID(set), from: last, to: first, reason: "Loop back to the start of \(set.name)", in: manifest)
    }

    /// A new `tr-exit-<set id>` from the last song into the next set's first song.
    static func makeExitTransition(for set: MixSet, in manifest: Manifest) -> EncoreKit.Transition? {
        guard let last = set.lastTrackID, let next = manifest.nextSet(after: set.id), let first = next.firstTrackID else { return nil }
        return blend(id: exitID(set), from: last, to: first, reason: "Into \(next.name)", in: manifest)
    }

    /// Adds the transition, or replaces the one with the same id.
    static func upsert(_ transition: EncoreKit.Transition, into manifest: inout Manifest) {
        if let index = manifest.transitions.firstIndex(where: { $0.id == transition.id }) {
            manifest.transitions[index] = transition
        } else {
            manifest.transitions.append(transition)
        }
    }
}

// MARK: - Moving songs between sets

enum SetEditing {
    enum MoveResult: Equatable {
        /// `cleared` names the sets whose loop or exit transition no longer fits and was cleared.
        case moved(cleared: [String])
        case onlySong
        case locked
        case notFound
    }

    /// Every loop or exit transition id any set points at. These belong to the set, not to a block.
    static func linkedTransitionIDs(_ manifest: Manifest) -> Set<String> {
        Set(manifest.sets.flatMap { [$0.end.loopTransitionID, $0.end.exitTransitionID].compactMap { $0 } })
    }

    private static func loopFits(_ id: String, set: MixSet, in manifest: Manifest) -> Bool {
        guard let t = manifest.transition(id: id), let last = set.lastTrackID else { return false }
        return t.from == last && SetLinks.firstBlockTrackIDs(set).contains(t.to)
    }

    private static func exitFits(_ id: String, set: MixSet, in manifest: Manifest) -> Bool {
        guard let t = manifest.transition(id: id), let last = set.lastTrackID,
              let first = manifest.nextSet(after: set.id)?.firstTrackID else { return false }
        return t.from == last && t.to == first
    }

    /// Clears a loop or exit link that connected the right songs in `before` and doesn't any more.
    /// Returns the names of the sets that lost a link.
    @discardableResult
    static func repairLinks(_ manifest: inout Manifest, comparedTo before: Manifest) -> [String] {
        var cleared: [String] = []
        for index in manifest.sets.indices {
            let set = manifest.sets[index]
            guard let old = before.set(id: set.id) else { continue }
            var lost = false
            if let id = set.end.loopTransitionID, loopFits(id, set: old, in: before), !loopFits(id, set: set, in: manifest) {
                manifest.sets[index].end.loopTransitionID = nil
                lost = true
            }
            if let id = set.end.exitTransitionID, exitFits(id, set: old, in: before), !exitFits(id, set: set, in: manifest) {
                manifest.sets[index].end.exitTransitionID = nil
                lost = true
            }
            if lost { cleared.append(set.name) }
        }
        return cleared
    }

    /// Moves a song out of `sourceID` into the end of the last block of `targetID`.
    /// The source block's transitions are rebuilt so each consecutive pair has one (a missing one is a new 8-bar blend,
    /// marked changed), and the target gets a transition from its previous last song if it has none.
    static func moveSong(_ trackID: String, from sourceID: String, to targetID: String, in manifest: inout Manifest) -> MoveResult {
        guard sourceID != targetID,
              let si = manifest.sets.firstIndex(where: { $0.id == sourceID }),
              let ti = manifest.sets.firstIndex(where: { $0.id == targetID }),
              let bi = manifest.sets[si].timeline.firstIndex(where: { $0.kind == .main && $0.entries.contains { $0.trackID == trackID } }),
              let ei = manifest.sets[si].timeline[bi].entries.firstIndex(where: { $0.trackID == trackID })
        else { return .notFound }
        // A set with no songs would not validate.
        guard manifest.sets[si].playOrder.count > 1 else { return .onlySong }

        // A locked transition around the song would have to change.
        let order = manifest.sets[si].playOrder
        let position = manifest.sets[si].timeline[..<bi].reduce(0) { $0 + $1.entries.count } + ei
        let previous = position > 0 ? order[position - 1] : nil
        let next = position + 1 < order.count ? order[position + 1] : nil
        let touchesLocked = manifest.transitions.contains { t in
            t.locked && ((previous != nil && t.from == previous && t.to == trackID) || (next != nil && t.from == trackID && t.to == next))
        }
        if touchesLocked { return .locked }

        let before = manifest
        let sourceName = manifest.sets[si].name
        let targetName = manifest.sets[ti].name
        let linked = linkedTransitionIDs(manifest)
        var source = manifest.sets[si].timeline
        var target = manifest.sets[ti].timeline
        var oldIDs = Set(source.flatMap(\.transitionIDs))
        oldIDs.formUnion(target.flatMap(\.transitionIDs))

        // Which blocks end with a transition into the next block (and which one), before anything moves.
        func trailingIDs(_ blocks: [Block]) -> [String: String] {
            var result: [String: String] = [:]
            for block in blocks where block.kind == .main && block.transitionIDs.count > max(block.entries.count - 1, 0) {
                result[block.id] = block.transitionIDs.last
            }
            return result
        }
        var sourceTrailing = trailingIDs(source)
        var targetTrailing = trailingIDs(target)

        // Source: take the song out; an emptied block goes with it.
        var sourceAffected = Set([source[bi].id])
        if bi > 0 { sourceAffected.insert(source[bi - 1].id) }
        let entry = source[bi].entries.remove(at: ei)
        if source[bi].entries.isEmpty { source.remove(at: bi) }
        sourceTrailing = sourceTrailing.filter { sourceAffected.contains($0.key) }
        rebuildTransitionIDs(&source, only: sourceAffected, trailing: sourceTrailing, linked: linked, in: &manifest,
                             reason: "Added when a song moved out of \(sourceName)")

        // Target: the song joins the last block with songs (a new block if the set has none).
        var targetAffected: Set<String> = []
        if let last = target.lastIndex(where: { $0.kind == .main }) {
            target[last].entries.append(entry)
            targetAffected.insert(target[last].id)
            if target[last].entries.count == 1, let earlier = target[..<last].last(where: { $0.kind == .main && !$0.entries.isEmpty }) {
                // The song opens an empty block: the transition comes from the last song of the block before.
                targetTrailing[earlier.id] = targetTrailing[earlier.id] ?? ""
                targetAffected.insert(earlier.id)
            }
        } else {
            var blockID = "b-\(targetID)-songs"
            while manifest.sets.contains(where: { $0.timeline.contains { $0.id == blockID } }) { blockID += "-2" }
            target.append(Block(id: blockID, name: targetName, kind: .main, plannedStart: 0, entries: [entry]))
            targetAffected.insert(blockID)
        }
        rebuildTransitionIDs(&target, only: targetAffected, trailing: targetTrailing, linked: linked, in: &manifest,
                             reason: "Added when a song moved into \(targetName)")

        manifest.sets[si].timeline = source
        manifest.sets[ti].timeline = target

        // A hold point after the song goes with it (when a set lists its hold points).
        if !source.contains(where: { $0.entries.contains { $0.trackID == trackID } }) {
            for hold in manifest.holdPoints where hold.afterTrackID == trackID {
                if manifest.sets[si].holdPoints?.contains(hold.id) == true {
                    manifest.sets[si].holdPoints?.removeAll { $0 == hold.id }
                    if manifest.sets[ti].holdPoints != nil { manifest.sets[ti].holdPoints?.append(hold.id) }
                }
            }
        }

        // Drop the transitions the moved song used to own and nothing references any more.
        let referenced = Set(manifest.sets.flatMap { $0.timeline.flatMap(\.transitionIDs) })
        manifest.transitions.removeAll { oldIDs.contains($0.id) && !referenced.contains($0.id) && !linked.contains($0.id) && !$0.locked }

        return .moved(cleared: repairLinks(&manifest, comparedTo: before))
    }

    /// Gives each affected block one transition per consecutive pair of songs, reusing the pair's existing transition.
    /// `trailing` lists blocks that also had a transition into the next block ("" = wants one but had none).
    private static func rebuildTransitionIDs(_ blocks: inout [Block], only affected: Set<String>, trailing: [String: String],
                                              linked: Set<String>, in manifest: inout Manifest, reason: String) {
        for bi in blocks.indices where blocks[bi].kind == .main && affected.contains(blocks[bi].id) {
            let ids = blocks[bi].entries.map(\.trackID)
            var pairs = Array(zip(ids, ids.dropFirst())).map { ($0.0, $0.1) }
            var tail: String?
            if let marker = trailing[blocks[bi].id], let last = ids.last {
                if bi + 1 < blocks.count, blocks[bi + 1].kind == .main, let first = blocks[bi + 1].entries.first {
                    pairs.append((last, first.trackID))
                } else if !marker.isEmpty, linked.contains(marker), manifest.transition(id: marker)?.from == last {
                    tail = marker
                }
            }
            var newIDs = pairs.map { findOrCreateTransition(from: $0.0, to: $0.1, in: &manifest, reason: reason) }
            if let tail { newIDs.append(tail) }
            blocks[bi].transitionIDs = newIDs
        }
    }

    private static func findOrCreateTransition(from: String, to: String, in manifest: inout Manifest, reason: String) -> String {
        if let existing = manifest.transitions.first(where: { $0.from == from && $0.to == to }) { return existing.id }
        var number = 1
        while manifest.transitions.contains(where: { $0.id == "tr-move-\(number)" }) { number += 1 }
        let id = "tr-move-\(number)"
        let outBar = manifest.tracks[from].map { SetLinks.lastPhraseStart(in: $0) } ?? 25
        manifest.transitions.append(
            EncoreKit.Transition(id: id, from: from, to: to, technique: .blend, outBar: outBar, inBar: 1, lengthBars: 8, reason: reason,
                                 qc: QCResult(status: .unchecked, notes: ["Songs moved between sets in Studio"]), dirty: true)
        )
        return id
    }
}

#Preview {
    let downbeats: [Double] = (0..<120).map { Double($0) * 1.935 }
    let grid = Beatgrid(beats: downbeats, downbeats: downbeats)
    let a = Track(id: "a", title: "Saffron Skies", artist: "Arjun Mehra", duration: 223, bpm: 124, key: "A minor", camelot: "8A", energy: 5,
                  genre: "Desi House", file: "tracks/a.flac", beatgrid: grid)
    let b = Track(id: "b", title: "Golden Hour Bhangra", artist: "Kiran Dhillon", duration: 229, bpm: 126, key: "E minor", camelot: "9A", energy: 8,
                  genre: "Bhangra", file: "tracks/b.flac", beatgrid: grid)
    let t1 = EncoreKit.Transition(id: "t1", from: "a", to: "b", technique: .blend, outBar: 100, inBar: 1, lengthBars: 8, reason: "")
    let t2 = EncoreKit.Transition(id: "tr-loop-dinner", from: "b", to: "a", technique: .blend, outBar: 100, inBar: 1, lengthBars: 8, reason: "")
    let dinner = MixSet(id: "dinner", name: "Dinner", kind: .background,
                        timeline: [Block(id: "b1", name: "Dinner", plannedStart: 0, entries: [BlockEntry(trackID: "a"), BlockEntry(trackID: "b")], transitionIDs: ["t1"])],
                        end: MixSet.End(mode: .loop, loopTransitionID: "tr-loop-dinner"), levelDB: -8,
                        entry: MixSet.Entry(technique: .fade, timing: .phraseEnd, lengthBars: 4))
    let dance = MixSet(id: "dance", name: "Dance Party", timeline: [])
    let manifest = Manifest(createdBy: CreatedBy(tool: "Preview"), event: Event(name: "Party", date: "2026-12-20", timezone: "America/Chicago"),
                            tracks: ["a": a, "b": b], sets: [dinner, dance], transitions: [t1, t2])
    return SetInspector(set: dinner, manifest: manifest, onChange: { _ in }, onMakeLoop: {}, onMakeExit: {},
                        onSelectTransition: { _ in }, onPreview: { _ in })
        .padding(40)
}
