import AppKit
import EncoreKit
import SwiftUI

/// Shopping List screen matching `design-src/screens/mac/Shopping.png` and `Shopping.html`.
struct ShoppingListScreen: View {
    enum Filter: String, CaseIterable, Identifiable {
        case missing = "Missing"
        case inFolder = "In Folder"
        case all = "All"

        var id: String { rawValue }
    }

    struct GroupSection: Identifiable {
        let id: String
        let title: String
        let items: [Recommendation]
    }

    let parties: [PartyItem]

    @State private var filter: Filter = .all
    @State private var copied = false

    private var allEntries: [(recommendation: Recommendation, blockName: String, blockOrder: Int)] {
        var result: [(Recommendation, String, Int)] = []
        for party in parties {
            guard let manifest = party.manifest else { continue }
            var blockOrderByID: [String: (name: String, order: Int)] = [:]
            for (idx, block) in manifest.timeline.enumerated() {
                blockOrderByID[block.id] = (block.name, idx)
            }
            for rec in manifest.recommendations {
                if let bid = rec.blockID, let info = blockOrderByID[bid] {
                    result.append((rec, info.name, info.order))
                } else {
                    result.append((rec, "Other", Int.max))
                }
            }
        }
        return result
    }

    private var missingCount: Int {
        allEntries.filter { $0.recommendation.status == .missing }.count
    }

    private var filteredEntries: [(recommendation: Recommendation, blockName: String, blockOrder: Int)] {
        allEntries.filter { entry in
            switch filter {
            case .missing: entry.recommendation.status == .missing
            case .inFolder: entry.recommendation.status == .inFolder
            case .all: true
            }
        }
    }

    private var sections: [GroupSection] {
        var grouped: [String: (order: Int, items: [Recommendation])] = [:]
        for entry in filteredEntries {
            var bucket = grouped[entry.blockName] ?? (entry.blockOrder, [])
            bucket.order = min(bucket.order, entry.blockOrder)
            bucket.items.append(entry.recommendation)
            grouped[entry.blockName] = bucket
        }
        return grouped
            .map { key, value in (key, value.order, value.items) }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
                return lhs.0.localizedStandardCompare(rhs.0) == .orderedAscending
            }
            .map { GroupSection(id: $0.0, title: $0.0, items: $0.2) }
    }

    var body: some View {
        content
            .background { PastelBackground() }
            .environment(\.colorScheme, .dark)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Shopping List")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.primary)

                    Text("Your AI DJ picked these to round out the night. All are clean versions. \(missingCount) still missing from your folder.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if sections.isEmpty {
                    ContentUnavailableView(
                        "No Recommendations",
                        systemImage: "cart",
                        description: Text("No songs match the current filter.")
                    )
                    .frame(maxWidth: .infinity, minHeight: 280)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    tableCard
                }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 28)
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Picker("Filter", selection: $filter) {
                    ForEach(Filter.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Filter recommendations")
            }

            ToolbarSpacer(.fixed)

            ToolbarItem(placement: .primaryAction) {
                Button {
                    copyList()
                } label: {
                    Label(copied ? "Copied" : "Copy List", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.glassProminent)
                .tint(.encorePink)
                .disabled(filteredEntries.isEmpty)
                .accessibilityLabel("Copy Shopping List")
                .help("Copy visible recommendations to the clipboard")
            }
        }
    }

    // MARK: - Glass Table Card

    private var tableCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Column headers
            HStack(spacing: 12) {
                Color.clear
                    .frame(width: 24, height: 1)

                Text("Song")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(2)

                Text("Version to Get")
                    .frame(width: 120, alignment: .leading)

                Text("BPM")
                    .frame(width: 84, alignment: .leading)

                Text("Why It Fits")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(2)

                Text("Status")
                    .frame(width: 96, alignment: .trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.vertical, 12)

            Divider()

            // Block sections and rows
            ForEach(sections) { section in
                Text(section.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.top, 14)
                    .padding(.bottom, 6)

                ForEach(section.items) { rec in
                    recommendationRow(rec)
                    Divider()
                        .opacity(0.45)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func recommendationRow(_ rec: Recommendation) -> some View {
        HStack(spacing: 12) {
            Group {
                if rec.star {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityLabel("Must-have")
                } else {
                    Color.clear
                        .frame(width: 14, height: 14)
                }
            }
            .frame(width: 24, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(rec.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(rec.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(2)

            Text(rec.version)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(width: 120, alignment: .leading)

            Text(bpmText(for: rec))
                .font(.subheadline)
                .foregroundStyle(.primary)
                .monospacedDigit()
                .frame(width: 84, alignment: .leading)

            Text(rec.why)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(2)

            statusCapsule(for: rec.status)
                .frame(width: 96, alignment: .trailing)
        }
        .padding(.vertical, 10)
    }

    private func statusCapsule(for status: Recommendation.Status) -> some View {
        let isMissing = status == .missing
        return Text(isMissing ? "Missing" : "In Folder")
            .font(.caption.weight(.semibold))
            .foregroundStyle(isMissing ? Color.orange : Color.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(isMissing ? Color.orange.opacity(0.22) : Color.secondary.opacity(0.2))
            )
            .accessibilityLabel("Status: \(isMissing ? "Missing" : "In Folder")")
    }

    // MARK: - Helpers

    private func bpmText(for rec: Recommendation) -> String {
        switch (rec.bpmLow, rec.bpmHigh) {
        case let (low?, high?):
            let lo = Int(low.rounded())
            let hi = Int(high.rounded())
            return lo == hi ? "\(lo)" : "\(lo)–\(hi)"
        case let (low?, nil):
            return "\(Int(low.rounded()))"
        case let (nil, high?):
            return "\(Int(high.rounded()))"
        case (nil, nil):
            return "—"
        }
    }

    private func copyList() {
        let lines = filteredEntries.map { entry -> String in
            let r = entry.recommendation
            return "\(r.title) — \(r.artist) (\(r.version))"
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        copied = true
    }
}

#Preview {
    let b1 = Block(id: "bhangra", name: "Bhangra Peak", kind: .main, plannedStart: 0, entries: [])
    let b2 = Block(id: "singalong", name: "Singalong Throwbacks", kind: .main, plannedStart: 2700, entries: [])
    let recs: [Recommendation] = [
        Recommendation(id: "r1", title: "Dhol Diaries", artist: "Sukh Brar", version: "Clean", bpmLow: 127, bpmHigh: 127, why: "Bridges 9A to 10B and lifts the floor", star: true, status: .missing, blockID: "bhangra"),
        Recommendation(id: "r2", title: "Punjab Nights", artist: "Harleen Gill", version: "Radio Edit", bpmLow: 128, bpmHigh: 128, why: "Peak energy, everyone knows the hook", star: true, status: .missing, blockID: "bhangra"),
        Recommendation(id: "r3", title: "Rooftop Giddha", artist: "Mehak & Co.", version: "Intro Clean", bpmLow: 128, bpmHigh: 128, why: "Long intro for a smooth blend", star: false, status: .inFolder, blockID: "bhangra"),
        Recommendation(id: "r4", title: "Chandni Groove", artist: "Noor Kapoor", version: "Clean", bpmLow: 124, bpmHigh: 124, why: "Aunties and uncles singalong", star: true, status: .inFolder, blockID: "singalong"),
        Recommendation(id: "r5", title: "Desi Disco Lights", artist: "Ravi Sethi", version: "Radio Edit", bpmLow: 124, bpmHigh: 124, why: "Throwback with a modern beat", star: false, status: .missing, blockID: "singalong"),
    ]
    let manifest = Manifest(
        createdBy: CreatedBy(tool: "Claude Code", model: "Opus"),
        createdAt: Date(),
        event: Event(name: "Cousin's Party", date: "2026-12-20", timezone: "America/Chicago"),
        tracks: [:],
        timeline: [b1, b2],
        transitions: [],
        recommendations: recs
    )
    let party = PartyItem(
        url: URL(fileURLWithPath: "/Users/demo/Music/Encore/Mixes/Cousin's Party.encore"),
        manifest: manifest,
        report: ValidationReport(issues: []),
        loadError: nil
    )

    ShoppingListScreen(parties: [party])
        .frame(width: 1100, height: 720)
        .preferredColorScheme(.dark)
}
