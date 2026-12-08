import SwiftUI

public struct PartyChecklistItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String

    public init(id: String, title: String, detail: String) {
        self.id = id
        self.title = title
        self.detail = detail
    }
}

struct PartyChecklistSheet: View {
    static let items: [PartyChecklistItem] = [
        PartyChecklistItem(
            id: "power",
            title: "Plug Mac into power",
            detail: "Connect the Mac to wall power for the full night. Encore keeps the Mac awake while Stage is open."
        ),
        PartyChecklistItem(
            id: "wifi",
            title: "Connect only to the travel router",
            detail: "Disconnect from venue Wi-Fi on the Mac and join your travel router's main Wi-Fi network (never a Guest network) on both Mac and iPhone."
        ),
        PartyChecklistItem(
            id: "focus",
            title: "Turn on Focus",
            detail: "Enable Focus (Do Not Disturb) on the Mac so system alerts and notifications do not interrupt playback or the screen."
        ),
        PartyChecklistItem(
            id: "backup-mix",
            title: "Verify backup mix is exported",
            detail: "Confirm backup/full_mix.m4a is present and up to date so Encore can fall back seamlessly or play it with Option-Command-B."
        ),
        PartyChecklistItem(
            id: "sound-check",
            title: "Run a quick sound check",
            detail: "Select the venue speakers in Settings > Audio, play a few seconds of audio, and test the Mic button fade."
        ),
        PartyChecklistItem(
            id: "volume",
            title: "Set starting volume",
            detail: "Balance the Mac output and venue mixer at a comfortable starting level with headroom for peak dance-floor energy."
        ),
    ]

    @Environment(\.dismiss) private var dismiss
    @State private var completedIDs: Set<String>

    init(completedIDs: Set<String> = []) {
        _completedIDs = State(initialValue: completedIDs)
    }

    private var completedCount: Int {
        completedIDs.count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Self.items) { item in
                        Toggle(isOn: binding(for: item.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(item.detail)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                        .toggleStyle(.checkbox)
                    }
                } header: {
                    Text("\(completedCount) of \(Self.items.count) done")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Party Checklist")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .buttonStyle(.glassProminent)
                }
            }
        }
        .frame(minWidth: 460, minHeight: 460)
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { completedIDs.contains(id) },
            set: { isDone in
                if isDone {
                    completedIDs.insert(id)
                } else {
                    completedIDs.remove(id)
                }
            }
        )
    }
}

#Preview {
    PartyChecklistSheet(completedIDs: ["power", "wifi", "focus", "backup-mix"])
}
