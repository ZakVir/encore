import AVFoundation
import EncoreKit
import SwiftUI

/// Studio (B2.6): the timeline and waveforms, plus an inspector that edits the selected transition.
/// Every edit is written back into the `.encore` (rolling backups), with undo/redo and Re-render.
struct StudioEditor: View {
    /// One alert for everything Studio has to say (so two alerts never fight over the same view).
    private struct StudioNotice: Identifiable {
        let id = UUID()
        var title: String
        var message: String
    }

    let party: PartyItem
    @Environment(AppModel.self) private var model
    @State private var manifest: Manifest?
    @State private var original: Manifest?
    @State private var selectedTransitionID: String?
    @State private var undoStack: [Manifest] = []
    @State private var redoStack: [Manifest] = []
    @State private var showCurveEditor = false
    @State private var isRendering = false
    @State private var notice: StudioNotice?
    @State private var loadedURL: URL?
    @State private var previewPlayer: AVAudioPlayer?
    @State private var isPreviewing = false
    /// The set whose songs and transitions Studio shows (a one-set file has just its one).
    @State private var selectedSetID: String?
    @State private var showSetInspector = false
    /// In a short window the transition card waits behind a small button, so it doesn't cover the waveform.
    @State private var cardOpen = false
    /// The playlist song open in the song editor.
    @State private var editingTrackID: String?
    @State private var pendingMove: PendingMove?
    private struct PendingMove: Identifiable { let id = UUID(); let transitionID: String; let edge: TransitionMove.Edge; let time: Double; let warning: String }

    @State private var droppedFiles: [URL]?
    private struct FileDrop: Identifiable { let id = UUID(); let urls: [URL] }
    private var droppedBinding: Binding<FileDrop?> {
        Binding(get: { droppedFiles.map { FileDrop(urls: $0) } }, set: { if $0 == nil { droppedFiles = nil } })
    }

    private struct EditTarget: Identifiable { let id: String }
    private var editingBinding: Binding<EditTarget?> {
        Binding(get: { editingTrackID.map(EditTarget.init) }, set: { editingTrackID = $0?.id })
    }

    var body: some View {
        StudioView(party: currentParty, onSelectTransition: { selectedTransitionID = $0 },
                   selectedSetID: $selectedSetID, onMoveSong: { moveSong($0, to: $1) },
                   onEditSong: { editingTrackID = $0 }, onReorderSong: { reorderSong($0, by: $1) },
                   onPlaceSong: { placeSong($0, before: $1) }, onDropFiles: { droppedFiles = $0 },
                   onMoveTransition: { requestTransitionMove($0, $1, $2) })
            .sheet(item: droppedBinding) { drop in
                if let manifest {
                    AddFilesToSetSheet(files: drop.urls, manifest: manifest, preferredSetID: selectedSetIndex.map { manifest.sets[$0].id },
                                       onAdd: { addFiles($0); droppedFiles = nil }, onCancel: { droppedFiles = nil })
                }
            }
            .sheet(item: editingBinding) { target in
                if let manifest, let track = manifest.tracks[target.id], let entry = playlistEntry(target.id) {
                    SongEditSheet(track: track, entry: entry, packageURL: party.url,
                                  onSave: { saveSongEdit($0); editingTrackID = nil },
                                  onCancel: { editingTrackID = nil })
                }
            }
            // The transition inspector floats over the timeline as a glass card, like the reference.
            .overlay {
                GeometryReader { geo in
                    floatingTransitionCard(in: geo.size)
                        .padding(.bottom, geo.size.height < 620 ? 10 : 16)
                        .padding(.trailing, StudioLayout.cardTrailing(for: geo.size.width))
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                }
            }
            // The set inspector floats below the waveforms, beside the transition card and the song list.
            .overlay {
                GeometryReader { geo in
                    ViewThatFits(in: .vertical) {
                        setCard
                        ScrollView(.vertical) { setCard }.scrollIndicators(.automatic).fixedSize(horizontal: true, vertical: false)
                    }
                        .padding(.top, min(300, max(16, geo.size.height - 480)))
                        .padding(.trailing, StudioLayout.cardTrailing(for: geo.size.width))
                        .padding(.bottom, 16)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topTrailing)
                }
            }
            .sheet(isPresented: $showCurveEditor) {
                curveEditor
                    .frame(minWidth: 520, minHeight: 520)
            }
            // The only Studio toolbar: StudioView adds none.
            .toolbar {
                ToolbarItemGroup {
                    Button(action: undo) {
                        Label("Undo", systemImage: "arrow.uturn.backward").labelStyle(.iconOnly)
                    }
                    .help("Undo")
                    .disabled(undoStack.isEmpty)
                    .keyboardShortcut("z")
                    Button(action: redo) {
                        Label("Redo", systemImage: "arrow.uturn.forward").labelStyle(.iconOnly)
                    }
                    .help("Redo")
                    .disabled(redoStack.isEmpty)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                }
                if manifest?.hasSets == true {
                    ToolbarSpacer(.fixed)
                    ToolbarItem {
                        Toggle(isOn: $showSetInspector) {
                            Label("Set Settings", systemImage: "slider.horizontal.below.rectangle")
                        }
                        .toggleStyle(.button)
                        .help(showSetInspector ? "Hide the set settings" : "Show the set settings")
                    }
                }
                ToolbarSpacer(.fixed)
                ToolbarItem {
                    Button(action: rerender) {
                        if isRendering {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Rendering…")
                            }
                        } else {
                            HStack(spacing: 6) {
                                if dirtyCount > 0 {
                                    Circle().fill(.orange).frame(width: 7, height: 7).accessibilityHidden(true)
                                }
                                if model.windowWidth >= 1000 {
                                    Text(rerenderTitle)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                    if dirtyCount > 0 { Text("\(dirtyCount)").monospacedDigit() }
                                }
                            }
                        }
                    }
                    .buttonStyle(.glassProminent)
                    .help("Re-render the changed transitions into the backup mix")
                    .accessibilityLabel(rerenderTitle)
                    .disabled(dirtyCount == 0 || isRendering)
                }
            }
            .task(id: party.url) { load() }
            .onChange(of: model.documentRevision) { _, _ in
                loadedURL = nil
                undoStack = []
                redoStack = []
                load()
            }
            .onChange(of: selectedSetID) { _, _ in keepTransitionSelectionInSet() }
            .onChange(of: model.studioRequest) { _, request in
                guard let request else { return }
                handle(request)
                model.studioRequest = nil
            }
            .alert("Move this transition?", isPresented: Binding(get: { pendingMove != nil }, set: { if !$0 { pendingMove = nil } }),
                   presenting: pendingMove) { move in
                Button("Move Anyway") { moveTransition(move.transitionID, move.edge, move.time) }
                Button("Cancel", role: .cancel) {}
            } message: { move in
                Text(move.warning)
            }
            .alert(notice?.title ?? "Studio", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("OK") { notice = nil }
            } message: { Text(notice?.message ?? "") }
    }

    private var currentParty: PartyItem {
        guard let manifest else { return party }
        return PartyItem(url: party.url, manifest: manifest, report: party.report, loadError: nil)
    }

    private var dirtyCount: Int { manifest?.transitions.filter(\.dirty).count ?? 0 }
    private var rerenderTitle: String {
        if isRendering { return "Rendering…" }
        return dirtyCount == 0 ? "Re-render" : "Re-render \(dirtyCount) \(dirtyCount == 1 ? "Change" : "Changes")"
    }
    private var originalURL: URL { party.url.appending(path: ".original-manifest.json") }

    /// Style, length, tempo and vocals for the selected transition, with Preview and Edit Curves.
    @ViewBuilder private var transitionCard: some View {
        if let manifest, let index = manifest.transitions.firstIndex(where: { $0.id == selectedTransitionID }) {
            TransitionPopover(transition: binding(for: index), onPreview: { preview(manifest.transitions[index].id) },
                              onEditCurves: { showCurveEditor = true })
                .frame(width: 300)
        }
    }

    @ViewBuilder private func floatingTransitionCard(in size: CGSize) -> some View {
        let short = size.height < 620
        // Narrow: the set settings and this card would lie on top of each other.
        if showSetInspector, size.width < 900 {
            EmptyView()
        } else if !short {
            transitionCard
        } else if let transition = manifest?.transitions.first(where: { $0.id == selectedTransitionID }) {
            VStack(spacing: 8) {
                if cardOpen { transitionCard }
                Button {
                    withAnimation(.snappy) { cardOpen.toggle() }
                } label: {
                    Label(cardOpen ? "Hide Transition" : "Transition · \(transition.technique.displayName)",
                          systemImage: cardOpen ? "chevron.down" : "chevron.up")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .help(cardOpen ? "Hide the transition settings" : "Change the style, length, tempo and vocals of this transition")
            }
        }
    }

    private var selectedSetIndex: Int? {
        guard let manifest else { return nil }
        return manifest.sets.firstIndex { $0.id == selectedSetID } ?? manifest.sets.firstIndex { $0.id == manifest.orderedSets.first?.id }
    }

    /// Name, kind, start, end, level and entry for the selected set (only when the event has several sets).
    @ViewBuilder private var setCard: some View {
        if showSetInspector, let manifest, manifest.hasSets, let index = selectedSetIndex {
            SetInspector(set: manifest.sets[index], manifest: manifest, onChange: updateSet,
                         onMakeLoop: makeLoopTransition, onMakeExit: makeExitTransition,
                         onSelectTransition: { selectedTransitionID = $0 }, onPreview: { preview($0) })
        }
    }

    /// The transitions the picker lists: with several sets, the selected set's own (between its songs, plus its
    /// loop and its way into the next set); otherwise all of them.
    private func transitionChoices(in manifest: Manifest) -> [(transition: EncoreKit.Transition, tag: String?)] {
        guard manifest.hasSets, let index = selectedSetIndex else { return manifest.transitions.map { ($0, nil) } }
        return SetLinks.visibleTransitions(in: manifest, set: manifest.sets[index])
    }

    /// After switching sets, the transition card follows to a transition of the new set.
    private func keepTransitionSelectionInSet() {
        guard let manifest, manifest.hasSets else { return }
        let choices = transitionChoices(in: manifest)
        if !choices.contains(where: { $0.transition.id == selectedTransitionID }) {
            selectedTransitionID = choices.first?.transition.id
        }
    }

    @ViewBuilder private var curveEditor: some View {
        if let manifest {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Transition", selection: $selectedTransitionID) {
                    ForEach(Array(transitionChoices(in: manifest).enumerated()), id: \.offset) { _, choice in
                        let transition = choice.transition
                        let title = "\(manifest.tracks[transition.from]?.title ?? transition.from) → \(manifest.tracks[transition.to]?.title ?? transition.to)"
                        Text(choice.tag.map { "\(title) · \($0)" } ?? title)
                            .tag(Optional(transition.id))
                    }
                }
                .padding(.horizontal)
                if let index = manifest.transitions.firstIndex(where: { $0.id == selectedTransitionID }) {
                    TransitionInspector(transition: binding(for: index), onReset: { reset(index) },
                                        onPreview: { preview(manifest.transitions[index].id) })
                    Button("Done") { showCurveEditor = false }
                        .keyboardShortcut(.defaultAction)
                        .padding()
                } else {
                    ContentUnavailableView("No Transition Selected", systemImage: "slider.horizontal.3")
                }
            }
            .padding(.top)
        }
    }


    // MARK: Editing

    /// Loads the package once per party. The original plan is written next to the manifest the first time, so
    /// "Reset to Original Plan" still works after this view is recreated or the app restarts.
    private func load() {
        guard loadedURL != party.url else { return }
        guard let package = try? EncorePackage.loadWorking(from: party.url) else { return }
        loadedURL = party.url
        // The saved original is only valid for the same set of songs in the same order; otherwise rewrite it.
        var saved = (try? Data(contentsOf: originalURL)).flatMap { try? EncorePackage.decodeManifest($0) }
        if let candidate = saved,
           Set(candidate.tracks.keys) != Set(package.manifest.tracks.keys) {
            saved = nil
        }
        if saved == nil, let data = try? EncoreCoding.encoder().encode(package.manifest) {
            try? data.write(to: originalURL, options: .atomic)
        }
        original = saved ?? package.manifest
        manifest = package.manifest
        // Debug hooks for screenshots: ENCORE_STUDIO_SET=<set id> picks the set, ENCORE_STUDIO_SET_INSPECTOR=1 opens its card.
        let environment = ProcessInfo.processInfo.environment
        selectedSetID = environment["ENCORE_STUDIO_SET"].flatMap { package.manifest.set(id: $0)?.id } ?? package.manifest.orderedSets.first?.id
        showSetInspector = environment["ENCORE_STUDIO_SET_INSPECTOR"] == "1"
        selectedTransitionID = package.manifest.transitions.first?.id
        keepTransitionSelectionInSet()
        undoStack = []
        redoStack = []
    }

    private func binding(for index: Int) -> Binding<EncoreKit.Transition> {
        Binding {
            if let transition = manifest?.transitions[safe: index] ?? original?.transitions[safe: index] { return transition }
            // Stale index (e.g. right after a swap or undo): an inert placeholder that setters ignore.
            return EncoreKit.Transition(id: "", from: "", to: "", technique: .blend, outBar: 1, inBar: 1, lengthBars: 1, reason: "")
        } set: { newValue in
            guard var updated = manifest, updated.transitions.indices.contains(index) else { return }
            let old = updated.transitions[index]
            guard old != newValue, !old.locked || !newValue.locked else { return }
            var value = newValue
            // Locking or unlocking changes nothing that needs a re-render.
            var lockOnly = old
            lockOnly.locked = newValue.locked
            if lockOnly != newValue {
                value.dirty = true
                value.qc = QCResult(status: .unchecked, notes: ["Edited in Studio"])
            }
            updated.transitions[index] = value
            commit(updated)
        }
    }

    private func handle(_ request: StudioRequest) {
        guard var updated = manifest, let index = updated.transitions.firstIndex(where: { $0.id == selectedTransitionID }) else {
            if case .checkEveryTransition = request { runCheck() } else {
                notice = StudioNotice(title: "Studio", message: "Select a transition first.")
            }
            return
        }
        switch request {
        case .checkEveryTransition:
            runCheck()
        case .changeStyle(let technique):
            guard !updated.transitions[index].locked else { notice = lockedNotice; return }
            updated.transitions[index].technique = technique
            updated.transitions[index].dirty = true
            commit(updated)
        case .toggleLock:
            updated.transitions[index].locked.toggle()
            commit(updated)
        case .resetToOriginalPlan:
            guard !updated.transitions[index].locked else { notice = lockedNotice; return }
            reset(index)
        case .swapWithNext:
            guard !updated.transitions[index].locked else { notice = lockedNotice; return }
            let reference = manifest
            switch swapOutgoingTrackWithNext(updated.transitions[index].from, setID: selectedSetID, in: &updated) {
            case .swapped:
                commit(updated)
                if let reference { announceClearedLinks(from: reference, to: updated) }
            case .lockedTransition:
                notice = lockedNotice
            case .noNeighbour:
                notice = StudioNotice(title: "Studio", message: "There is no song after this one to swap with.")
            }
        }
    }

    private var lockedNotice: StudioNotice {
        StudioNotice(title: "Transition Locked", message: "Unlock this transition to change it.")
    }

    /// Swaps `outgoing` with the song after it in its block (or, as the last song of a block, with the first song
    /// of the next main block of the same set), then rebuilds the transitions so each consecutive pair has exactly one.
    private enum SwapResult { case swapped, noNeighbour, lockedTransition }

    /// Only transitions whose song pair actually changes are touched; the rest keep every field. If a locked
    /// transition's pair would change, nothing is modified and `.lockedTransition` is returned.
    /// Works inside one set (`setID`, else the set that plays the song); a swap never crosses into another set.
    private func swapOutgoingTrackWithNext(_ outgoing: String, setID: String?, in m: inout Manifest) -> SwapResult {
        let owner = setID.flatMap { id in m.set(id: id)?.playOrder.contains(outgoing) == true ? id : nil } ?? m.setID(forTrack: outgoing)
        guard let si = m.sets.firstIndex(where: { $0.id == owner }) else { return .noNeighbour }
        var tl = m.sets[si].timeline
        guard let b = tl.firstIndex(where: { $0.kind == .main && $0.entries.contains { $0.trackID == outgoing } }),
              let e = tl[b].entries.firstIndex(where: { $0.trackID == outgoing }) else { return .noNeighbour }
        let before = m
        let linked = SetEditing.linkedTransitionIDs(m)
        let oldIDs = tl.map(\.transitionIDs)
        let oldLast = tl.map { $0.entries.last?.trackID }
        let oldFirst = tl.map { $0.entries.first?.trackID }

        if e + 1 < tl[b].entries.count {
            tl[b].entries.swapAt(e, e + 1)
        } else if let nb = tl.indices.first(where: { $0 > b && tl[$0].kind == .main && !tl[$0].entries.isEmpty }) {
            let moved = tl[b].entries[e]
            tl[b].entries[e] = tl[nb].entries[0]
            tl[nb].entries[0] = moved
        } else {
            return .noNeighbour
        }

        // A hold point sits after the last song of a block; keep it after whichever song now ends that block.
        // The old bar belonged to the previous song, so it falls back to "at its end".
        for h in m.holdPoints.indices {
            guard let bi = tl.indices.first(where: { oldLast[$0] == m.holdPoints[h].afterTrackID }),
                  let newLast = tl[bi].entries.last?.trackID, newLast != m.holdPoints[h].afterTrackID else { continue }
            m.holdPoints[h].afterTrackID = newLast
            m.holdPoints[h].atBar = nil
        }
        // A moment that names the song that plays after it follows whichever song now opens that block.
        for mi in m.moments.indices {
            guard let after = m.moments[mi].rules.after,
                  let bi = tl.indices.first(where: { tl[$0].kind == .main && oldFirst[$0] == after }),
                  let newFirst = tl[bi].entries.first?.trackID, newFirst != after else { continue }
            m.moments[mi].rules.after = newFirst
        }

        // Reuse the existing transitions in order, retargeted to the new neighbours.
        var pool: [String: EncoreKit.Transition] = [:]
        for t in m.transitions { pool[t.id] = t }
        var referenced = Set<String>()
        var rebuilt: [EncoreKit.Transition] = []
        var nextNumber = 1
        var lockedConflict = false
        func freshID() -> String {
            while pool["tr-swap-\(nextNumber)"] != nil { nextNumber += 1 }
            defer { nextNumber += 1 }
            return "tr-swap-\(nextNumber)"
        }

        for bi in tl.indices where tl[bi].kind == .main {
            let ids = tl[bi].entries.map(\.trackID)
            var pairs = Array(zip(ids, ids.dropFirst())).map { ($0.0, $0.1) }
            // A trailing id is the transition out of this block into the next one.
            let hasTrailing = oldIDs[bi].count > max(ids.count - 1, 0)
            var crossPair = false
            if hasTrailing, let last = ids.last, bi + 1 < tl.count,
               tl[bi + 1].kind == .main, let first = tl[bi + 1].entries.first {
                pairs.append((last, first.trackID))
                crossPair = true
            }
            var newIDs: [String] = []
            for (k, pair) in pairs.enumerated() {
                var t: EncoreKit.Transition
                var isNew = false
                if k < oldIDs[bi].count, let existing = pool[oldIDs[bi][k]] {
                    t = existing
                } else {
                    isNew = true
                    t = EncoreKit.Transition(id: freshID(), from: pair.0, to: pair.1, technique: .blend, outBar: 25, inBar: 1,
                                             lengthBars: 8, reason: "Added when songs were swapped")
                    pool[t.id] = t
                }
                // Same pair as before: leave the transition completely untouched.
                if !isNew, t.from == pair.0, t.to == pair.1 {
                    newIDs.append(t.id)
                    referenced.insert(t.id)
                    rebuilt.append(t)
                    continue
                }
                if t.locked { lockedConflict = true }
                let previousOutBar = t.outBar
                t.from = pair.0
                t.to = pair.1
                if let from = m.tracks[pair.0] {
                    t.outBar = Self.phraseStart(in: from, nearBar: previousOutBar, length: t.lengthBars) ?? t.outBar
                }
                if let to = m.tracks[pair.1] {
                    t.inBar = to.phrases.isEmpty || to.phrases.contains(where: { $0.startBar == 1 })
                        ? 1 : (to.phrases.map(\.startBar).min() ?? 1)
                }
                if var plan = t.tempoPlan, let from = m.tracks[pair.0], let to = m.tracks[pair.1] {
                    plan.fromBPM = from.bpm
                    // The incoming track plays at toBPM / its own BPM: stay at the outgoing tempo when that is a small
                    // enough stretch, else leave the incoming track at its own tempo.
                    let stretch = to.bpm > 0 ? abs(from.bpm / to.bpm - 1) * 100 : .infinity
                    plan.toBPM = stretch <= m.rules.maxStretchPercent ? from.bpm : to.bpm
                    t.tempoPlan = plan
                }
                t.dirty = true
                t.qc = QCResult(status: .unchecked, notes: ["Songs swapped in Studio"])
                newIDs.append(t.id)
                referenced.insert(t.id)
                rebuilt.append(t)
            }
            // The set's own way out (its exit transition) stays listed on its last block while it still leaves from the last song.
            if hasTrailing, !crossPair, let last = ids.last, let tail = oldIDs[bi].last, linked.contains(tail),
               pool[tail]?.from == last {
                newIDs.append(tail)
            }
            tl[bi].transitionIDs = newIDs
        }

        // Write the rebuilt transitions back in place; drop only ones a main block used to own and no longer does
        // (a set's loop and exit transitions belong to the set and always stay).
        let owned = Set(oldIDs.enumerated().filter { tl[$0.offset].kind == .main }.flatMap { $0.element }).subtracting(linked)
        var result: [EncoreKit.Transition] = []
        for t in m.transitions where !owned.contains(t.id) || referenced.contains(t.id) {
            result.append(rebuilt.first(where: { $0.id == t.id }) ?? t)
        }
        for t in rebuilt where !result.contains(where: { $0.id == t.id }) { result.append(t) }
        if lockedConflict {
            m = before
            return .lockedTransition
        }
        m.transitions = result
        m.sets[si].timeline = tl
        // A swap can change the set's first or last song: forget a loop or exit link that no longer fits.
        SetEditing.repairLinks(&m, comparedTo: before)
        return .swapped
    }

    /// The phrase start nearest `bar` where a transition of `length` bars still fits, else the last phrase start.
    private static func phraseStart(in track: Track, nearBar bar: Int, length: Int) -> Int? {
        let starts = track.phrases.map(\.startBar).sorted()
        guard let last = starts.last else { return nil }
        let fitting = starts.filter { $0 + length <= track.barCount + 1 }
        return fitting.min { abs($0 - bar) < abs($1 - bar) } ?? last
    }

    /// Renders a 40 s preview of the edited transition (from the unsaved-or-saved manifest) and plays it.
    private func preview(_ transitionID: String) {
        if let player = previewPlayer, player.isPlaying { player.stop(); previewPlayer = nil; return }
        guard !model.engine.isPlaying else {
            notice = StudioNotice(title: "Studio", message: "Pause the party to preview a transition. Previews play through the same speakers.")
            return
        }
        guard let manifest else { return }
        isPreviewing = true
        let package = EncorePackage(url: party.url, manifest: previewManifest(for: transitionID, in: manifest))
        Task {
            let url = await Task.detached(priority: .userInitiated) { () -> URL? in
                guard let output = try? MixRenderer().renderTransitionPreview(transitionID: transitionID, package: package) else { return nil }
                let file = FileManager.default.temporaryDirectory.appending(path: "encore-preview-\(transitionID).m4a")
                try? AudioIO.writeAAC(output.channels, sampleRate: output.sampleRate, to: file)
                return file
            }.value
            isPreviewing = false
            guard let url, let player = try? AVAudioPlayer(contentsOf: url) else {
                notice = StudioNotice(title: "Studio", message: "Couldn’t render a preview of this transition.")
                return
            }
            previewPlayer = player
            player.play()
        }
    }

    /// The renderer finds a transition's two songs side by side in the night's schedule. A set's loop (last song back to its
    /// first) and exit never sit side by side there, and a set the night doesn't reach on its own isn't in the schedule at
    /// all, so with several sets the preview is rendered from a stand-in one-set manifest holding just what it needs.
    private func previewManifest(for transitionID: String, in manifest: Manifest) -> Manifest {
        guard manifest.hasSets, let transition = manifest.transition(id: transitionID) else { return manifest }
        let linked = SetEditing.linkedTransitionIDs(manifest).contains(transitionID)
        var owner: MixSet?
        if linked {
            owner = manifest.sets.first { $0.end.loopTransitionID == transitionID || $0.end.exitTransitionID == transitionID }
        } else if let index = selectedSetIndex, manifest.sets[index].playOrder.contains(transition.from) {
            owner = manifest.sets[index]
        } else if let id = manifest.setID(forTrack: transition.from) {
            owner = manifest.set(id: id)
        }
        guard var set = owner else { return manifest }
        var stand = manifest
        if linked {
            set.timeline = [Block(id: "b-preview", name: "Preview", plannedStart: 0,
                                  entries: [BlockEntry(trackID: transition.from), BlockEntry(trackID: transition.to)],
                                  transitionIDs: [transitionID])]
            set.holdPoints = nil
            set.moments = nil
            stand.holdPoints = []
            stand.moments = []
        }
        set.start = MixSet.Start()
        set.end = MixSet.End(mode: .stop)
        set.levelDB = 0
        stand.sets = [set]
        stand.defaultSetOrder = nil
        stand.startSetID = nil
        return stand
    }

    private func runCheck() {
        guard let manifest else { return }
        let report = Validator(packageURL: party.url).validate(manifest)
        let transitionIssues = report.issues.filter { $0.path.hasPrefix("transitions") || $0.code == "E309_MISSING_TRANSITION" }
        let message = transitionIssues.isEmpty ? "All \(manifest.transitions.count) transitions are on phrase boundaries and valid."
            : transitionIssues.enumerated().map { "\($0.offset + 1). \($0.element.message)" }.joined(separator: "\n")
        notice = StudioNotice(title: "Studio", message: message)
    }

    /// Puts the transition back to its original plan (matched by id, so reordering doesn't matter). If the songs
    /// around it changed since, it keeps its current songs and bars and takes back the style, length, curves and stems.
    private func reset(_ index: Int) {
        guard var updated = manifest, updated.transitions.indices.contains(index) else { return }
        let current = updated.transitions[index]
        guard let source = original?.transitions.first(where: { $0.id == current.id }) else {
            notice = StudioNotice(title: "Studio", message: "This transition isn’t part of the original plan.")
            return
        }
        var restored = source
        if source.from != current.from || source.to != current.to {
            // Different songs now: the original bars, length and tempo plan no longer apply, so keep the current ones.
            restored.from = current.from
            restored.to = current.to
            restored.outBar = current.outBar
            restored.inBar = current.inBar
            restored.lengthBars = current.lengthBars
            restored.tempoPlan = current.tempoPlan
        }
        restored.locked = current.locked
        var comparable = restored
        comparable.dirty = current.dirty
        comparable.qc = current.qc
        guard comparable != current else { return }
        restored.dirty = true
        updated.transitions[index] = restored
        commit(updated)
    }

    // MARK: Sets

    /// Writes the inspector's change into the selected set (its songs are never touched from here).
    private func updateSet(_ edited: MixSet) {
        guard var updated = manifest, let index = selectedSetIndex else { return }
        var value = edited
        value.id = updated.sets[index].id
        value.timeline = updated.sets[index].timeline
        guard updated.sets[index] != value else { return }
        updated.sets[index] = value
        commit(updated)
    }

    private func makeLoopTransition() {
        guard var updated = manifest, let index = selectedSetIndex else { return }
        guard let transition = SetLinks.makeLoopTransition(for: updated.sets[index], in: updated) else {
            notice = StudioNotice(title: "Studio", message: "This set needs songs before it can loop.")
            return
        }
        if updated.transition(id: transition.id)?.locked == true { notice = lockedNotice; return }
        SetLinks.upsert(transition, into: &updated)
        updated.sets[index].end.loopTransitionID = transition.id
        commit(updated)
        selectedTransitionID = transition.id
    }

    private func makeExitTransition() {
        guard var updated = manifest, let index = selectedSetIndex else { return }
        guard let transition = SetLinks.makeExitTransition(for: updated.sets[index], in: updated) else {
            notice = StudioNotice(title: "Studio", message: "Pick a next set that has songs first.")
            return
        }
        if updated.transition(id: transition.id)?.locked == true { notice = lockedNotice; return }
        SetLinks.upsert(transition, into: &updated)
        updated.sets[index].end.exitTransitionID = transition.id
        commit(updated)
        selectedTransitionID = transition.id
    }

    // MARK: Playlist songs

    /// Where a song sits in the selected set's main blocks.
    private func entryPosition(_ trackID: String, in set: MixSet) -> (block: Int, entry: Int)? {
        for (b, block) in set.timeline.enumerated() where block.kind == .main {
            if let e = block.entries.firstIndex(where: { $0.trackID == trackID }) { return (b, e) }
        }
        return nil
    }

    private func playlistEntry(_ trackID: String) -> BlockEntry? {
        guard let manifest, let index = selectedSetIndex, let at = entryPosition(trackID, in: manifest.sets[index]) else { return nil }
        return manifest.sets[index].timeline[at.block].entries[at.entry]
    }

    private func saveSongEdit(_ edited: BlockEntry) {
        guard var updated = manifest, let index = selectedSetIndex, let at = entryPosition(edited.trackID, in: updated.sets[index]) else { return }
        guard updated.sets[index].timeline[at.block].entries[at.entry] != edited else { return }
        updated.sets[index].timeline[at.block].entries[at.entry] = edited
        commit(updated)
    }

    /// Swaps a playlist song with its neighbour (across blocks too). Playlist sets play no transitions, so the
    /// blocks' transition lists are cleared rather than left pointing at songs that are no longer side by side.
    private func reorderSong(_ trackID: String, by delta: Int) {
        guard var updated = manifest, let index = selectedSetIndex, updated.sets[index].isPlaylist else { return }
        var set = updated.sets[index]
        let slots = set.timeline.indices.filter { set.timeline[$0].kind == .main }
            .flatMap { b in set.timeline[b].entries.indices.map { (b, $0) } }
        guard let from = slots.firstIndex(where: { set.timeline[$0.0].entries[$0.1].trackID == trackID }) else { return }
        let to = from + delta
        guard slots.indices.contains(to) else { return }
        let a = slots[from], b = slots[to]
        let moving = set.timeline[a.0].entries[a.1]
        set.timeline[a.0].entries[a.1] = set.timeline[b.0].entries[b.1]
        set.timeline[b.0].entries[b.1] = moving
        for blockIndex in set.timeline.indices where set.timeline[blockIndex].kind == .main {
            set.timeline[blockIndex].transitionIDs = []
        }
        updated.sets[index] = set
        commit(updated)
    }

    /// Moves a playlist song to just before `target` (a drag in Up Next).
    private func placeSong(_ trackID: String, before target: String) {
        guard var updated = manifest, let index = selectedSetIndex, updated.sets[index].isPlaylist else { return }
        var set = updated.sets[index]
        guard let from = entryPosition(trackID, in: set) else { return }
        let moving = set.timeline[from.block].entries.remove(at: from.entry)
        guard let to = entryPosition(target, in: set) else { return }
        set.timeline[to.block].entries.insert(moving, at: to.entry)
        set.timeline.removeAll { $0.kind == .main && $0.entries.isEmpty }
        for blockIndex in set.timeline.indices where set.timeline[blockIndex].kind == .main {
            set.timeline[blockIndex].transitionIDs = []
        }
        updated.sets[index] = set
        commit(updated)
    }

    /// Copies dropped audio into the .encore and appends the songs to a set (or a new one), then saves.
    private func addFiles(_ choice: AddFilesToSetSheet.Choice) {
        guard var updated = manifest, !choice.analyzed.isEmpty else { return }
        let package = EncorePackage(url: party.url, manifest: updated)
        var entries: [BlockEntry] = []
        var failed: [String] = []
        for (url, analyzed) in choice.analyzed {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let track = try package.addAudio(from: url, analyzed: analyzed, id: analyzed.track.id)
                updated.tracks[track.id] = track
                entries.append(BlockEntry(trackID: track.id))
            } catch {
                failed.append(url.lastPathComponent)
            }
        }
        guard !entries.isEmpty else {
            notice = StudioNotice(title: "Couldn’t Add Songs", message: failed.joined(separator: "\n"))
            return
        }
        let targetID: String
        if let id = choice.setID, let index = updated.sets.firstIndex(where: { $0.id == id }) {
            var set = updated.sets[index]
            if let last = set.timeline.lastIndex(where: { $0.kind == .main }) {
                set.timeline[last].entries += entries
            } else {
                set.timeline.append(Block(id: "b-\(set.id)-\(UUID().uuidString.prefix(6))", name: set.name, plannedStart: 0, entries: entries))
            }
            updated.sets[index] = set
            targetID = id
        } else {
            var base = choice.newName.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " }
                .split(separator: " ").joined(separator: "-")
            if base.isEmpty { base = "set" }
            var id = base, n = 2
            while updated.sets.contains(where: { $0.id == id }) { id = "\(base)-\(n)"; n += 1 }
            let set = MixSet(id: id, name: choice.newName, kind: .custom,
                             timeline: [Block(id: "b-\(id)", name: choice.newName, plannedStart: 0, entries: entries)],
                             end: MixSet.End(mode: .stop), style: choice.newStyle)
            updated.sets.append(set)
            if var order = updated.defaultSetOrder, !order.isEmpty { order.append(id); updated.defaultSetOrder = order }
            if updated.version < 2 { updated.version = 2 }
            targetID = id
        }
        commit(updated)
        selectedSetID = targetID
        if !failed.isEmpty {
            notice = StudioNotice(title: "Some Songs Weren’t Added", message: failed.joined(separator: "\n"))
        }
    }

    /// Moves a song from the selected set to another one (drag onto the picker, or "Move to" on the song).
    private func moveSong(_ trackID: String, to targetSetID: String) {
        guard var updated = manifest, let index = selectedSetIndex else { return }
        let reference = updated
        switch SetEditing.moveSong(trackID, from: updated.sets[index].id, to: targetSetID, in: &updated) {
        case .moved:
            commit(updated)
            announceClearedLinks(from: reference, to: updated)
            keepTransitionSelectionInSet()
        case .onlySong:
            notice = StudioNotice(title: "Studio", message: "A set needs at least one song. Move another song in first, or leave this one here.")
        case .locked:
            notice = lockedNotice
        case .notFound:
            break
        }
    }

    /// Says so when an edit made a set's loop or exit transition stop fitting and it was cleared.
    private func announceClearedLinks(from before: Manifest, to after: Manifest) {
        var lines: [String] = []
        for set in after.sets {
            guard let old = before.set(id: set.id) else { continue }
            if old.end.loopTransitionID != nil, set.end.loopTransitionID == nil { lines.append("\(set.name): loop transition") }
            if old.end.exitTransitionID != nil, set.end.exitTransitionID == nil { lines.append("\(set.name): transition into the next set") }
        }
        guard !lines.isEmpty else { return }
        notice = StudioNotice(title: "Set Transition Cleared",
                              message: "These no longer connect the right songs, so they were cleared. Open Set Settings to make new ones.\n\n" + lines.joined(separator: "\n"))
    }

    /// A dragged mix start or entry: asks first if effects are baked into that song's audio, else moves it.
    private func requestTransitionMove(_ id: String, _ edge: TransitionMove.Edge, _ time: Double) {
        guard let manifest, let t = manifest.transition(id: id) else { return }
        if let warning = TransitionMove.warning(t, edge, outgoingTitle: manifest.tracks[t.from]?.title ?? "the first song",
                                                incomingTitle: manifest.tracks[t.to]?.title ?? "the next song") {
            pendingMove = PendingMove(transitionID: id, edge: edge, time: time, warning: warning)
        } else {
            moveTransition(id, edge, time)
        }
    }

    /// Snaps the edge to the nearest phrase (shortening the blend if needed) and commits it, so Undo puts it back.
    private func moveTransition(_ id: String, _ edge: TransitionMove.Edge, _ time: Double) {
        guard var updated = manifest, let index = updated.transitions.firstIndex(where: { $0.id == id }) else { return }
        let t = updated.transitions[index]
        guard !t.locked else { notice = lockedNotice; return }
        guard let out = updated.tracks[t.from], let inc = updated.tracks[t.to] else { return }
        // The song playing right now can't mix before the playhead.
        var notBefore: Double?
        if edge == .start, model.engine.package?.url == party.url, model.engine.currentItem?.trackID == t.from {
            if let status = model.engine.transitionStatus, status.transition.id == id, status.progress > 0 { return }
            notBefore = model.engine.trackPosition + 6
        }
        guard let result = TransitionMove.moved(t, edge, toTrackTime: time, outgoing: out, incoming: inc, notBefore: notBefore) else {
            notice = StudioNotice(title: "Studio", message: "There's no phrase there where this mix fits.")
            return
        }
        guard result.transition != t else { return }
        updated.transitions[index] = result.transition
        selectedTransitionID = id
        commit(updated)
    }

    private func commit(_ updated: Manifest) {
        if let manifest { undoStack.append(manifest) }
        redoStack = []
        manifest = updated
        save()
    }

    private func undo() {
        guard let previous = undoStack.popLast(), let manifest else { return }
        redoStack.append(manifest)
        self.manifest = previous
        save()
    }

    private func redo() {
        guard let next = redoStack.popLast(), let manifest else { return }
        undoStack.append(manifest)
        self.manifest = next
        save()
    }

    /// Keeps the edit as unsaved changes (File › Save writes them into the `.encore`) and hot-swaps it into the engine.
    private func save() {
        guard let manifest else { return }
        do {
            try EncorePackage(url: party.url, manifest: manifest).saveDraft()
            if model.engine.package?.url == party.url { model.engine.update(manifest: manifest) }
        } catch {
            notice = StudioNotice(title: "Couldn’t Save", message: error.localizedDescription)
        }
    }

    /// Renders the whole mix into `backup/full_mix.m4a` off the main thread, then clears the changed flags.
    private func rerender() {
        guard let snapshot = manifest, !isRendering, snapshot.transitions.contains(where: \.dirty) else { return }
        isRendering = true
        let url = party.url
        Task {
            let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                do {
                    let package = EncorePackage(url: url, manifest: snapshot)
                    let output = try MixRenderer().renderMix(package: package)
                    let folder = package.resolve("backup")
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try AudioIO.writeAAC(output.channels, sampleRate: output.sampleRate, to: folder.appending(path: "full_mix.m4a"))
                    return nil
                } catch {
                    return error.localizedDescription
                }
            }.value
            isRendering = false
            if let failure {
                notice = StudioNotice(title: "Couldn’t Re-render", message: failure)
                return
            }
            // Clear the flag only on transitions that haven't been edited since the render started.
            guard var current = manifest else { return }
            for index in current.transitions.indices {
                guard let rendered = snapshot.transitions.first(where: { $0.id == current.transitions[index].id }) else { continue }
                var comparable = current.transitions[index]
                comparable.dirty = rendered.dirty
                if comparable == rendered { current.transitions[index].dirty = false }
            }
            manifest = current
            save()
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
