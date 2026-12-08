import AVFoundation
import EncoreKit
import SwiftUI

/// Studio (B2.6): the timeline and waveforms, plus an inspector that edits the selected transition.
/// Every edit is written back into the `.encore` (rolling backups), with undo/redo and Re-render.
struct StudioEditor: View {
    let party: PartyItem
    @Environment(AppModel.self) private var model
    @State private var manifest: Manifest?
    @State private var original: Manifest?
    @State private var selectedTransitionID: String?
    @State private var undoStack: [Manifest] = []
    @State private var redoStack: [Manifest] = []
    @State private var showCurveEditor = false
    @State private var isRendering = false
    @State private var saveError: String?
    @State private var checkReport: String?
    @State private var previewPlayer: AVAudioPlayer?
    @State private var isPreviewing = false

    var body: some View {
        StudioView(party: currentParty, onUndo: undo, onRedo: redo, onRerender: rerender)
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
            .toolbar {
                ToolbarItemGroup {
                    Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
                        .disabled(undoStack.isEmpty)
                        .keyboardShortcut("z")
                    Button("Redo", systemImage: "arrow.uturn.forward", action: redo)
                        .disabled(redoStack.isEmpty)
                        .keyboardShortcut("z", modifiers: [.command, .shift])
                }
                ToolbarSpacer(.fixed)
                ToolbarItem {
                    Button(rerenderTitle, systemImage: "waveform.badge.plus", action: rerender)
                        .buttonStyle(.glassProminent)
                        .disabled(dirtyCount == 0 || isRendering)
                }

            }
            .task(id: party.url) { load() }
            .onChange(of: model.studioRequest) { _, request in
                guard let request else { return }
                handle(request)
                model.studioRequest = nil
            }
            .alert("Studio", isPresented: .constant(checkReport != nil)) {
                Button("OK") { checkReport = nil }
            } message: { Text(checkReport ?? "") }
            .alert("Couldn’t Save", isPresented: .constant(saveError != nil)) {
                Button("OK") { saveError = nil }
            } message: { Text(saveError ?? "") }
    }

    private var currentParty: PartyItem {
        guard let manifest else { return party }
        return PartyItem(url: party.url, manifest: manifest, report: party.report, loadError: nil)
    }

    private var dirtyCount: Int { manifest?.transitions.filter(\.dirty).count ?? 0 }
    private var rerenderTitle: String { isRendering ? "Rendering…" : "Re-render \(dirtyCount) Changes" }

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

    private func load() {
        guard let package = try? EncorePackage.load(from: party.url) else { return }
        manifest = package.manifest
        original = package.manifest
        selectedTransitionID = package.manifest.transitions.first?.id
        undoStack = []
        redoStack = []
    }

    private func binding(for index: Int) -> Binding<EncoreKit.Transition> {
        Binding {
            manifest?.transitions[index] ?? original!.transitions[index]
        } set: { newValue in
            guard var updated = manifest, updated.transitions[index] != newValue, !updated.transitions[index].locked || !newValue.locked else { return }
            var value = newValue
            value.dirty = true
            value.qc = QCResult(status: .unchecked, notes: ["Edited in Studio"])
            updated.transitions[index] = value
            commit(updated)
        }
    }

    private func handle(_ request: StudioRequest) {
        guard var updated = manifest, let index = updated.transitions.firstIndex(where: { $0.id == selectedTransitionID }) else {
            if case .checkEveryTransition = request { runCheck() }
            return
        }
        switch request {
        case .checkEveryTransition:
            runCheck()
        case .changeStyle(let technique):
            guard !updated.transitions[index].locked else { return }
            updated.transitions[index].technique = technique
            updated.transitions[index].dirty = true
            commit(updated)
        case .toggleLock:
            updated.transitions[index].locked.toggle()
            commit(updated)
        case .resetToOriginalPlan:
            reset(index)
        case .swapWithNext:
            // Swap the transition's incoming song with the song after it, inside its block.
            let incoming = updated.transitions[index].to
            guard let b = updated.timeline.firstIndex(where: { $0.entries.contains { $0.trackID == incoming } }),
                  let e = updated.timeline[b].entries.firstIndex(where: { $0.trackID == incoming }),
                  e + 1 < updated.timeline[b].entries.count else { return }
            updated.timeline[b].entries.swapAt(e, e + 1)
            for t in updated.transitions.indices { updated.transitions[t].dirty = true }
            commit(updated)
        }
    }

    /// Renders a 40 s preview of the edited transition (from the unsaved-or-saved manifest) and plays it.
    private func preview(_ transitionID: String) {
        if let player = previewPlayer, player.isPlaying { player.stop(); previewPlayer = nil; return }
        guard !model.engine.isPlaying else {
            checkReport = "Pause the party to preview a transition. Previews play through the same speakers."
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
                checkReport = "Couldn’t render a preview of this transition."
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
        checkReport = transitionIssues.isEmpty ? "All \(manifest.transitions.count) transitions are on phrase boundaries and valid."
            : transitionIssues.enumerated().map { "\($0.offset + 1). \($0.element.message)" }.joined(separator: "\n")
    }

    private func reset(_ index: Int) {
        guard var updated = manifest, let original, index < original.transitions.count else { return }
        updated.transitions[index] = original.transitions[index]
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
            saveError = error.localizedDescription
        }
    }

    /// Re-renders changed transitions (the backup mix) without stopping playback.
    private func rerender() {
        guard var updated = manifest else { return }
        isRendering = true
        let url = party.url
        let snapshot = updated
        Task {
            let ok = await Task.detached(priority: .userInitiated) { () -> Bool in
                let package = EncorePackage(url: url, manifest: snapshot)
                guard let output = try? MixRenderer().renderMix(package: package) else { return false }
                return (try? AudioIO.writeAAC(output.channels, sampleRate: output.sampleRate, to: package.resolve("backup/full_mix.m4a"))) != nil
            }.value
            isRendering = false
            guard ok else { saveError = "Rendering failed."; return }
            for index in updated.transitions.indices { updated.transitions[index].dirty = false }
            commit(updated)
        }
    }
}
