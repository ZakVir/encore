import EncoreKit
import SwiftUI

/// The main window: one of three modes (B2), with the mode switcher centred in the toolbar.
struct MacRootView: View {
    @Environment(AppModel.self) private var model
    @State private var isDropTargeted = false

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.mode {
            case .tonight:
                TonightView()
            case .nowPlaying:
                StageView()
            case .studio:
                if let party = model.stageParty ?? model.library.parties.first {
                    StudioEditor(party: party)
                } else {
                    ContentUnavailableView("No Party", systemImage: "slider.horizontal.3",
                                           description: Text("When the AI DJ saves a .encore file to the Encore folder, it appears here."))
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                if model.documentEdited {
                    Button { model.saveDocument() } label: {
                        Label("Edited — Save", systemImage: "circle.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.caption.weight(.semibold))
                    }
                    .tint(.orange)
                    .help("This mix has unsaved changes. Save (⌘S) writes them into the file; File › Revert to Saved throws them away.")
                    .accessibilityLabel("Unsaved changes. Save")
                }
            }
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: $model.mode) {
                    ForEach(MacMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: model.windowWidth >= 860 ? 320 : 250)
                .accessibilityLabel("Mode")
            }
        }
        // Narrow: the party's name would push the buttons off the toolbar.
        .toolbar(removing: model.windowWidth < 860 ? .title : nil)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.windowWidth = $0 }
        .tint(.encorePink)
        // Drop a song on the window to add it to the party; a .encore or .encorez still imports.
        .dropDestination(for: URL.self) { urls, _ in
            MainActor.assumeIsolated { model.handleWindowDrop(urls) }
        } isTargeted: { isDropTargeted = $0 }
        .overlay { dropHighlight }
        .overlay(alignment: .top) { toastBanner }
        .overlay(alignment: .top) { ReviewSpeedBanner(engine: model.engine).padding(.top, 8) }
        .animation(.spring, value: model.engine.reviewSpeed)
        .animation(.spring, value: model.toast)
        .sheet(item: $model.addSongRequest) { request in
            AddSongSheet(request: request, engine: model.engine) { message in model.toast = message }
        }
        // A new or updated .encore arrived (auto-import): show what was checked and anything that needs an eye.
        .sheet(item: Binding(get: { model.library.arrived }, set: { model.library.arrived = $0 })) { party in
            ImportSheet(party: party, progress: .ready(trackCount: party.summary?.trackCount ?? 0)) {
                model.openStage(party)
                model.mode = .tonight
                model.library.arrived = nil
            }
        }
        .onChange(of: model.library.parties) { _, parties in
            // Load tonight's party into the engine as soon as the library knows about it.
            if model.stagePartyURL == nil, let first = parties.first { model.openStage(first) }
            // The open party was rewritten on disk by another tool (e.g. swapped into place after validation):
            // keep the song playing and its position, and take the new plan for everything after it.
            // Not while there are unsaved edits: they win until saved or reverted.
            if let url = model.stagePartyURL, !Drafts.shared.isEdited(url), let party = parties.first(where: { $0.url == url }),
               let manifest = party.manifest, party.loadError == nil, manifest != model.engine.manifest {
                model.engine.reloadFromDisk(manifest)
            }
        }
    }

    /// A soft pink frame and a hint while files are dragged over the window.
    @ViewBuilder private var dropHighlight: some View {
        if isDropTargeted {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.encorePink.opacity(0.85), lineWidth: 3)
                .padding(6)
                .overlay {
                    Label("Drop a song to add it to the party", systemImage: "plus.circle.fill")
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    @ViewBuilder private var toastBanner: some View {
        if let toast = model.toast {
            Label(toast, systemImage: "checkmark.circle.fill")
                .font(.callout.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: toast) {
                    try? await Task.sleep(for: .seconds(4))
                    if !Task.isCancelled { withAnimation { model.toast = nil } }
                }
        }
    }
}
