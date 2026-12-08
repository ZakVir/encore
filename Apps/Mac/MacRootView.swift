import EncoreKit
import SwiftUI

/// The main window: one of three modes (B2), with the mode switcher centred in the toolbar.
struct MacRootView: View {
    @Environment(AppModel.self) private var model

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
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: $model.mode) {
                    ForEach(MacMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 320)
                .accessibilityLabel("Mode")
            }
        }
        .tint(.encorePink)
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
        }
    }
}
