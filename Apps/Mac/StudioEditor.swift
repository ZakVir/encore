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

    var body: some View {
        StudioView(party: currentParty, onSelectTransition: { selectedTransitionID = $0 })
            // The transition inspector floats over the timeline as a glass card, like the reference.
            .overlay(alignment: .top) {
                transitionCard
                    .padding(.top, 540)
                    .padding(.trailing, 380)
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
                                Text(rerenderTitle)
                            }
                        }
                    }
                    .buttonStyle(.glassProminent)
                    .help("Re-render the changed transitions into the backup mix")
                    .disabled(dirtyCount == 0 || isRendering)
                }
            }
            .task(id: party.url) { load() }
            .onChange(of: model.studioRequest) { _, request in
                guard let request else { return }
                handle(request)
                model.studioRequest = nil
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

    @ViewBuilder private var curveEditor: some View {
        if let manifest {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Transition", selection: $selectedTransitionID) {
                    ForEach(manifest.transitions) { transition in
                        Text("\(manifest.tracks[transition.from]?.title ?? transition.from) → \(manifest.tracks[transition.to]?.title ?? transition.to)")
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
        guard let package = try? EncorePackage.load(from: party.url) else { return }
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
        selectedTransitionID = package.manifest.transitions.first?.id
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
            switch swapOutgoingTrackWithNext(updated.transitions[index].from, in: &updated) {
            case .swapped:
                commit(updated)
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
    /// of the next main block), then rebuilds the transitions so each consecutive pair has exactly one.
    private enum SwapResult { case swapped, noNeighbour, lockedTransition }

    /// Only transitions whose song pair actually changes are touched; the rest keep every field. If a locked
    /// transition's pair would change, nothing is modified and `.lockedTransition` is returned.
    private func swapOutgoingTrackWithNext(_ outgoing: String, in m: inout Manifest) -> SwapResult {
        guard let b = m.timeline.firstIndex(where: { $0.kind == .main && $0.entries.contains { $0.trackID == outgoing } }),
              let e = m.timeline[b].entries.firstIndex(where: { $0.trackID == outgoing }) else { return .noNeighbour }
        let before = m
        let oldIDs = m.timeline.map(\.transitionIDs)
        let oldLast = m.timeline.map { $0.entries.last?.trackID }
        let oldFirst = m.timeline.map { $0.entries.first?.trackID }

        if e + 1 < m.timeline[b].entries.count {
            m.timeline[b].entries.swapAt(e, e + 1)
        } else if let nb = m.timeline.indices.first(where: { $0 > b && m.timeline[$0].kind == .main && !m.timeline[$0].entries.isEmpty }) {
            let moved = m.timeline[b].entries[e]
            m.timeline[b].entries[e] = m.timeline[nb].entries[0]
            m.timeline[nb].entries[0] = moved
        } else {
            return .noNeighbour
        }

        // A hold point sits after the last song of a block; keep it after whichever song now ends that block.
        // The old bar belonged to the previous song, so it falls back to "at its end".
        for h in m.holdPoints.indices {
            guard let bi = m.timeline.indices.first(where: { oldLast[$0] == m.holdPoints[h].afterTrackID }),
                  let newLast = m.timeline[bi].entries.last?.trackID, newLast != m.holdPoints[h].afterTrackID else { continue }
            m.holdPoints[h].afterTrackID = newLast
            m.holdPoints[h].atBar = nil
        }
        // A moment that names the song that plays after it follows whichever song now opens that block.
        for mi in m.moments.indices {
            guard let after = m.moments[mi].rules.after,
                  let bi = m.timeline.indices.first(where: { m.timeline[$0].kind == .main && oldFirst[$0] == after }),
                  let newFirst = m.timeline[bi].entries.first?.trackID, newFirst != after else { continue }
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

        for bi in m.timeline.indices where m.timeline[bi].kind == .main {
            let ids = m.timeline[bi].entries.map(\.trackID)
            var pairs = Array(zip(ids, ids.dropFirst())).map { ($0.0, $0.1) }
            // A trailing id is the transition out of this block into the next one.
            if oldIDs[bi].count > max(ids.count - 1, 0), let last = ids.last, bi + 1 < m.timeline.count,
               m.timeline[bi + 1].kind == .main, let first = m.timeline[bi + 1].entries.first {
                pairs.append((last, first.trackID))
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
            m.timeline[bi].transitionIDs = newIDs
        }

        // Write the rebuilt transitions back in place; drop only ones a main block used to own and no longer does.
        let owned = Set(oldIDs.enumerated().filter { m.timeline[$0.offset].kind == .main }.flatMap { $0.element })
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
        let package = EncorePackage(url: party.url, manifest: manifest)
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

    /// Writes the edit into the `.encore` (atomic, with a rolling backup) and hot-swaps it into the engine.
    private func save() {
        guard let manifest else { return }
        do {
            try EncorePackage(url: party.url, manifest: manifest).save()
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
