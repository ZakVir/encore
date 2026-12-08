import EncoreKit
import Foundation
import Observation

/// One `.encore` found in the library folder, with its validation result.
struct PartyItem: Identifiable, Hashable {
    let url: URL
    let manifest: Manifest?
    let report: ValidationReport
    let loadError: String?

    var id: URL { url }
    var name: String { manifest?.event.name ?? url.deletingPathExtension().lastPathComponent }
    var summary: ManifestSummary? { manifest.map(ManifestSummary.init) }

    static func == (lhs: PartyItem, rhs: PartyItem) -> Bool { lhs.url == rhs.url && lhs.manifest == rhs.manifest }
    func hash(into hasher: inout Hasher) { hasher.combine(url) }
}

/// The Encore library: `~/Music/Encore/{Mixes,Inbox,Briefs}` on the Mac, the app's Documents on iPhone.
/// Auto-imports: a FolderWatcher rescans when a `.encore` lands in Mixes/ or Inbox/ (see `startWatching()`).
@MainActor @Observable
final class LibraryStore {
    private(set) var parties: [PartyItem] = []
    private(set) var isScanning = false
    /// "Cousin's Party — 186 songs, 4:02 — ready" after a new or updated mix arrives.
    var toast: String?
    /// The party that just arrived or changed (the Mac shows the Import / Validate sheet for it, B2.4).
    var arrived: PartyItem?

    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var hasScannedOnce = false

    let root: URL
    var mixesFolder: URL { root.appending(path: "Mixes") }
    var inboxFolder: URL { root.appending(path: "Inbox") }
    var briefsFolder: URL { root.appending(path: "Briefs") }

    init(root: URL = LibraryStore.defaultRoot) {
        self.root = root
    }

    static var defaultRoot: URL {
        #if os(macOS)
        URL.musicDirectory.appending(path: "Encore")
        #else
        URL.documentsDirectory.appending(path: "Encore")
        #endif
    }

    func prepareFolders() {
        for folder in [mixesFolder, inboxFolder, briefsFolder] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    func rescan() async {
        isScanning = true
        defer { isScanning = false }
        prepareFolders()
        let folders = [mixesFolder, inboxFolder]
        let found = await Task.detached(priority: .userInitiated) { () -> [PartyItem] in
            let urls = folders.flatMap { folder in
                (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            }.filter { $0.pathExtension == EncorePackage.fileExtension }
            return urls.map(Self.load).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }.value
        // Toast and Import sheet for a party that newly arrived since the last scan (not on first launch).
        // Edits saved from inside the app (Studio) change the manifest in place; those must not reopen the sheet.
        if hasScannedOnce {
            let old = Set(parties.map(\.url))
            if let arrived = found.first(where: { !old.contains($0.url) }) {
                toast = arrived.summary?.toastLine ?? "\(arrived.name) couldn’t be opened. See Needs Your Eye."
                self.arrived = arrived
            }
        }
        hasScannedOnce = true
        parties = found
        watcher?.watch(folders: folders)
    }

    /// Starts auto-import: rescans whenever a `.encore` lands in or changes inside Mixes/ or Inbox/.
    func startWatching() {
        guard watcher == nil else { return }
        let watcher = FolderWatcher { [weak self] in
            Task { @MainActor in await self?.rescan() }
        }
        self.watcher = watcher
        watcher.watch(folders: [mixesFolder, inboxFolder])
    }

    nonisolated static func load(_ url: URL) -> PartyItem {
        do {
            let package = try EncorePackage.load(from: url)
            let report = Validator(packageURL: url).validate(package.manifest)
            return PartyItem(url: url, manifest: package.manifest, report: report, loadError: nil)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            return PartyItem(url: url, manifest: nil, report: ValidationReport(issues: []), loadError: message)
        }
    }

    /// Imports a `.encore` (copied into Mixes/) or a `.encorez` (unpacked into Mixes/).
    func importMix(at url: URL) async throws {
        prepareFolders()
        let mixes = mixesFolder
        try await Task.detached(priority: .userInitiated) {
            if url.pathExtension == EncorePackage.zippedExtension {
                try ZipArchive.unpack(url, into: mixes)
            } else if url.deletingLastPathComponent().standardizedFileURL != mixes.standardizedFileURL {
                let destination = mixes.appending(path: url.lastPathComponent)
                if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
                try FileManager.default.copyItem(at: url, to: destination)
            }
        }.value
        await rescan()
    }

    /// Deletes a party from the library. On the Mac it goes to the Trash (recoverable); on iPhone it is removed.
    func delete(_ party: PartyItem) async throws {
        let url = party.url
        try await Task.detached(priority: .userInitiated) {
            #if os(macOS)
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            #else
            try FileManager.default.removeItem(at: url)
            #endif
        }.value
        if arrived?.url == url { arrived = nil }
        await rescan()
    }

    /// Builds the demo mix into the library. Debug harness only (`-screen`, snapshots); not offered in the UI.
    func installDemo() async throws {
        prepareFolders()
        let destination = mixesFolder.appending(path: "Cousin's Party.encore")
        try await Task.detached(priority: .userInitiated) { _ = try DemoBuilder().build(at: destination) }.value
        await rescan()
    }
}

extension Double {
    /// `1:07`, or `1:02:07` past an hour.
    var clockString: String { ManifestSummary.clock(self) }
}
