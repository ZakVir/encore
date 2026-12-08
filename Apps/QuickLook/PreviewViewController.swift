import AppKit
import EncoreKit
import Quartz
import SwiftUI

/// macOS Quick Look preview extension for `.encore` and `.encorez` files.
@MainActor
final class PreviewViewController: NSViewController, QLPreviewingController {
    private var hostingView: NSHostingView<EncoreQuickLookView>?

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
    }

    nonisolated func preparePreviewOfFile(at url: URL) async throws {
        let previewData = try loadPreviewData(from: url)
        await MainActor.run {
            let rootView = EncoreQuickLookView(data: previewData)
            if let hostingView {
                hostingView.rootView = rootView
            } else {
                let host = NSHostingView(rootView: rootView)
                host.translatesAutoresizingMaskIntoConstraints = false
                view.addSubview(host)
                NSLayoutConstraint.activate([
                    host.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                    host.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                    host.topAnchor.constraint(equalTo: view.topAnchor),
                    host.bottomAnchor.constraint(equalTo: view.bottomAnchor)
                ])
                hostingView = host
            }
        }
    }

    private nonisolated func loadPreviewData(from url: URL) throws -> QuickLookPreviewData {
        let packageURL: URL
        var tempDir: URL?
        if url.pathExtension.lowercased() == "encorez" {
            let dir = FileManager.default.temporaryDirectory.appending(path: "encore-ql-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            packageURL = try ZipArchive.unpack(url, into: dir)
            tempDir = dir
        } else {
            packageURL = url
        }
        defer {
            if let tempDir {
                try? FileManager.default.removeItem(at: tempDir)
            }
        }

        let package = try EncorePackage.load(from: packageURL)
        let manifest = package.manifest
        let summary = ManifestSummary(manifest)
        let schedule = MixSchedule(manifest: manifest)

        let thumbnailData: Data? = {
            let thumbURL = packageURL.appending(path: "thumbnail.png")
            if let data = try? Data(contentsOf: thumbURL) { return data }
            if let firstTrackID = manifest.playOrder.first,
               let artRel = manifest.tracks[firstTrackID]?.art {
                return try? Data(contentsOf: packageURL.appending(path: artRel))
            }
            return nil
        }()

        let blocks: [QuickLookPreviewData.BlockRow] = manifest.timeline.map { block in
            let start = schedule.items.first { $0.blockID == block.id }?.start ?? block.plannedStart
            return QuickLookPreviewData.BlockRow(
                id: block.id,
                name: block.name,
                time: ManifestSummary.clock(start),
                trackCount: block.entries.count
            )
        }

        let moments: [QuickLookPreviewData.MomentRow] = manifest.moments.map { moment in
            let start = schedule.items.first { $0.blockID == moment.blockID }?.start ?? 0
            return QuickLookPreviewData.MomentRow(
                id: moment.id,
                name: moment.name,
                time: ManifestSummary.clock(start)
            )
        }

        return QuickLookPreviewData(
            eventName: manifest.event.name,
            eventDate: manifest.event.date,
            venue: manifest.event.venue,
            trackCount: summary.trackCount,
            runTimeText: ManifestSummary.hoursMinutes(summary.totalDuration),
            thumbnailData: thumbnailData,
            blocks: blocks,
            moments: moments
        )
    }
}

struct QuickLookPreviewData: Sendable {
    struct BlockRow: Identifiable, Sendable {
        let id: String
        let name: String
        let time: String
        let trackCount: Int
    }

    struct MomentRow: Identifiable, Sendable {
        let id: String
        let name: String
        let time: String
    }

    let eventName: String
    let eventDate: String
    let venue: String?
    let trackCount: Int
    let runTimeText: String
    let thumbnailData: Data?
    let blocks: [BlockRow]
    let moments: [MomentRow]
}

struct EncoreQuickLookView: View {
    let data: QuickLookPreviewData

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 18) {
                    thumbnailView
                        .frame(width: 112, height: 112)
                        .clipShape(.rect(cornerRadius: 16))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(data.eventName)
                            .font(.title.bold())
                        Text(subtitleText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 14) {
                            Label("\(data.trackCount) songs", systemImage: "music.note.list")
                            Label(data.runTimeText, systemImage: "clock")
                        }
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                if !data.blocks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("The Night")
                            .font(.headline)
                        ForEach(data.blocks) { block in
                            HStack {
                                Text(block.time)
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 56, alignment: .leading)
                                Text(block.name)
                                    .font(.body)
                                Spacer()
                                Text("\(block.trackCount) songs")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 3)
                            Divider()
                        }
                    }
                }

                if !data.moments.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Moments")
                            .font(.headline)
                        ForEach(data.moments) { moment in
                            HStack {
                                Text(moment.name)
                                    .font(.body)
                                Spacer()
                                Text(moment.time)
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private var subtitleText: String {
        if let venue = data.venue, !venue.isEmpty {
            return "\(data.eventDate) · \(venue)"
        }
        return data.eventDate
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if let thumbData = data.thumbnailData, let image = NSImage(data: thumbData) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        } else {
            LinearGradient(
                colors: [.pink, .purple],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay {
                Image(systemName: "opticaldisc")
                    .font(.largeTitle)
                    .foregroundStyle(.white)
            }
        }
    }
}
