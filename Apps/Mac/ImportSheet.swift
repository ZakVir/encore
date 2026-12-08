import AppKit
import EncoreKit
import SwiftUI

struct ImportStepProgress: Identifiable, Hashable, Sendable {
    enum State: Hashable, Sendable {
        case waiting
        case active
        case done
    }

    let id: String
    let title: String
    let state: State
    let fraction: Double
    let detail: String

    init(id: String, title: String, state: State, fraction: Double, detail: String) {
        self.id = id
        self.title = title
        self.state = state
        self.fraction = min(max(fraction, 0), 1)
        self.detail = detail
    }
}

struct ImportProgress: Hashable, Sendable {
    let steps: [ImportStepProgress]
    let statusCaption: String

    init(steps: [ImportStepProgress], statusCaption: String = "") {
        self.steps = steps
        self.statusCaption = statusCaption
    }

    var overallFraction: Double {
        guard !steps.isEmpty else { return 0 }
        let total = steps.reduce(0.0) { $0 + $1.fraction }
        return min(max(total / Double(steps.count), 0), 1)
    }

    var isFinished: Bool {
        !steps.isEmpty && steps.allSatisfy { $0.state == .done }
    }

    static func ready(trackCount: Int) -> ImportProgress {
        let countText = "\(trackCount) of \(trackCount)"
        return ImportProgress(
            steps: [
                ImportStepProgress(id: "validating", title: "Validating", state: .done, fraction: 1, detail: countText),
                ImportStepProgress(id: "indexing", title: "Indexing", state: .done, fraction: 1, detail: countText),
                ImportStepProgress(id: "waveforms", title: "Caching Waveforms", state: .done, fraction: 1, detail: countText),
            ],
            statusCaption: "Ready to open"
        )
    }
}

struct ImportSheet: View {
    let party: PartyItem
    let progress: ImportProgress
    let onOpen: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var copiedErrors = false

    private struct AttentionItem: Identifiable {
        let id: String
        let icon: String
        let iconColor: Color
        let accessibilityLabel: String
        let message: String
    }

    private var attentionItems: [AttentionItem] {
        var items: [AttentionItem] = []

        if let loadError = party.loadError {
            items.append(
                AttentionItem(
                    id: "load-error",
                    icon: "exclamationmark.triangle.fill",
                    iconColor: .red,
                    accessibilityLabel: "Load error",
                    message: loadError
                )
            )
        }

        for (index, issue) in party.report.issues.enumerated() {
            items.append(
                AttentionItem(
                    id: "issue-\(index)-\(issue.code)",
                    icon: issue.severity == .error ? "xmark.circle.fill" : "exclamationmark.triangle.fill",
                    iconColor: issue.severity == .error ? .red : .orange,
                    accessibilityLabel: issue.severity == .error ? "Validation error" : "Validation warning",
                    message: issue.message
                )
            )
        }

        if let tracks = party.manifest?.tracks.values.sorted(by: { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) {
            for track in tracks where track.cleanStatus == .explicit && track.userAdded {
                items.append(
                    AttentionItem(
                        id: "explicit-\(track.id)",
                        icon: "e.square.fill",
                        iconColor: .secondary,
                        accessibilityLabel: "Explicit user pick",
                        message: "\"\(track.title)\" has explicit lyrics. It's on your list, so it stays in."
                    )
                )
            }

            for track in tracks where track.cleanStatus == .suspect {
                items.append(
                    AttentionItem(
                        id: "suspect-\(track.id)",
                        icon: "questionmark.circle.fill",
                        iconColor: .orange,
                        accessibilityLabel: "Suspect lyrics",
                        message: "\"\(track.title)\" might have suspect lyrics. Review before party night."
                    )
                )
            }
        }

        return items
    }

    private var subtitleText: String {
        if let count = party.manifest?.tracks.count {
            return "\(count) songs from \(party.url.lastPathComponent)"
        }
        return party.url.lastPathComponent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(party.name)
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                    Text(subtitleText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int((progress.overallFraction * 100).rounded()))%")
                        .font(.title2.bold())
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    if !progress.statusCaption.isEmpty {
                        Text(progress.statusCaption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            ProgressView(value: progress.overallFraction)
                .progressViewStyle(.linear)
                .accessibilityLabel("Import progress")

            VStack(spacing: 4) {
                ForEach(progress.steps) { step in
                    HStack(spacing: 12) {
                        stepIcon(for: step.state)
                            .frame(width: 22, height: 22)

                        Text(step.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(step.state == .waiting ? .secondary : .primary)

                        Spacer()

                        Text(step.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(step.state == .active ? Color.primary.opacity(0.08) : .clear)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Needs Your Eye")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                if attentionItems.isEmpty {
                    Text("No validation issues or lyric flags found.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(attentionItems) { item in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Image(systemName: item.icon)
                                        .font(.caption)
                                        .foregroundStyle(item.iconColor)
                                        .accessibilityLabel(item.accessibilityLabel)
                                    Text(item.message)
                                        .font(.footnote)
                                        .foregroundStyle(.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 130)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.quaternary.opacity(0.6))
            )

            HStack(spacing: 10) {
                Button {
                    copyErrors()
                } label: {
                    Label(copiedErrors ? "Copied" : "Copy Errors", systemImage: copiedErrors ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.glass)
                .disabled(party.report.issues.isEmpty && party.loadError == nil)
                .accessibilityLabel("Copy Errors")
                .help("Copy validation errors to paste back to the AI DJ")

                Spacer()

                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Button("Close") {
                            dismiss()
                        }
                        .buttonStyle(.glass)

                        Button("Open") {
                            onOpen()
                            dismiss()
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(party.manifest == nil)
                    }
                }
            }
        }
        .padding(24)
        .frame(width: 600)
    }

    @ViewBuilder
    private func stepIcon(for state: ImportStepProgress.State) -> some View {
        switch state {
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.primary)
                .accessibilityLabel("Completed")
        case .active:
            Image(systemName: "circle.inset.filled")
                .foregroundStyle(.orange)
                .accessibilityLabel("In progress")
        case .waiting:
            Image(systemName: "circle")
                .foregroundStyle(.tertiary)
                .accessibilityLabel("Waiting")
        }
    }

    private func copyErrors() {
        let text: String
        if let loadError = party.loadError, party.report.issues.isEmpty {
            text = loadError
        } else {
            text = party.report.readableText
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedErrors = true
    }
}

#Preview {
    let grid = Beatgrid(beats: [0, 0.5, 1.0, 1.5], downbeats: [0])
    let dilNachda = Track(
        id: "t3",
        title: "Dil Nachda",
        artist: "Your pick",
        duration: 258,
        bpm: 126,
        key: "G minor",
        camelot: "9B",
        energy: 8,
        genre: "Bhangra",
        cleanStatus: .explicit,
        userAdded: true,
        file: "tracks/t3.flac",
        beatgrid: grid
    )
    let rooftopGiddha = Track(
        id: "t6",
        title: "Rooftop Giddha",
        artist: "Mehak & Co.",
        duration: 267,
        bpm: 128,
        key: "F# minor",
        camelot: "11A",
        energy: 8,
        genre: "Bhangra",
        cleanStatus: .suspect,
        userAdded: false,
        file: "tracks/t6.flac",
        beatgrid: grid
    )
    let manifest = Manifest(
        createdBy: CreatedBy(tool: "Claude Code", model: "Opus"),
        createdAt: Date(),
        event: Event(name: "Cousin's Party", date: "2026-12-20", timezone: "America/Chicago"),
        tracks: ["t3": dilNachda, "t6": rooftopGiddha],
        timeline: [],
        transitions: []
    )
    let reportJSON = Data(
        """
        {
          "issues": [
            {
              "severity": "warning",
              "code": "W204_UNTITLED_TRACK",
              "path": "tracks.t16",
              "message": "\\"Track 07.mp3\\" has no title. Rename it so we can match it to your list."
            }
          ]
        }
        """.utf8
    )
    let report = (try? JSONDecoder().decode(ValidationReport.self, from: reportJSON)) ?? ValidationReport(issues: [])
    let party = PartyItem(
        url: URL(fileURLWithPath: "/Users/demo/Music/Encore/Mixes/Cousin's Party.encore"),
        manifest: manifest,
        report: report,
        loadError: nil
    )
    let progress = ImportProgress(
        steps: [
            ImportStepProgress(id: "validating", title: "Validating", state: .done, fraction: 1.0, detail: "186 of 186"),
            ImportStepProgress(id: "indexing", title: "Indexing", state: .active, fraction: 0.62, detail: "115 of 186"),
            ImportStepProgress(id: "waveforms", title: "Caching Waveforms", state: .waiting, fraction: 0.0, detail: "waiting"),
        ],
        statusCaption: "about 18 sec left"
    )

    ImportSheet(party: party, progress: progress, onOpen: {})
}
