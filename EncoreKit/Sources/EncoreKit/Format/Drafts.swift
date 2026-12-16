import CryptoKit
import Foundation
import Observation

/// Unsaved edits to a mix. Edits play live but never touch the package's `manifest.json` until the person saves:
/// they're kept in a recovery file outside the package (Application Support/Encore/Drafts), so a crash loses
/// nothing and the mix itself stays as last saved.
@MainActor @Observable
public final class Drafts {
    public static let shared = Drafts()

    /// Packages (standardized URLs) that have unsaved edits.
    public private(set) var edited: Set<URL> = []

    private init() {
        edited = Set(Self.allDraftPackages())
    }

    public func isEdited(_ package: URL) -> Bool { edited.contains(package.standardizedFileURL) }

    /// Keeps `manifest` as the unsaved working copy of `package`.
    public func write(_ manifest: Manifest, for package: URL) throws {
        // Back to exactly what's saved (e.g. after undo): nothing is unsaved any more.
        if let saved = try? EncorePackage.load(from: package).manifest, saved == manifest {
            discard(package)
            return
        }
        try Self.writeDraft(manifest, for: package)
        edited.insert(package.standardizedFileURL)
    }

    /// Writes the working copy into the package (with the usual rolling backup) and clears the draft.
    public func save(_ package: URL) throws {
        guard let manifest = Self.draftManifest(for: package) else { return }
        try EncorePackage(url: package, manifest: manifest).save()
        discard(package)
    }

    /// Throws away the unsaved edits; the package keeps what was last saved.
    public func discard(_ package: URL) {
        let fm = FileManager.default
        try? fm.removeItem(at: Self.draftURL(for: package))
        try? fm.removeItem(at: Self.pathURL(for: package))
        edited.remove(package.standardizedFileURL)
    }

    // MARK: Files (usable off the main actor)

    public nonisolated static var directory: URL {
        // Test runs keep their drafts out of the person's real Application Support.
        let process = ProcessInfo.processInfo.processName
        if process.contains("xctest") || process.contains("swiftpm-testing-helper") || process.hasSuffix("PackageTests") {
            return FileManager.default.temporaryDirectory.appending(path: "EncoreDrafts-tests")
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appending(path: "Encore/Drafts")
    }

    nonisolated static func key(for package: URL) -> String {
        let digest = SHA256.hash(data: Data(package.standardizedFileURL.path.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func draftURL(for package: URL) -> URL { directory.appending(path: key(for: package) + ".json") }
    nonisolated static func pathURL(for package: URL) -> URL { directory.appending(path: key(for: package) + ".path") }

    nonisolated static func writeDraft(_ manifest: Manifest, for package: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try EncoreCoding.encoder().encode(manifest).write(to: draftURL(for: package), options: .atomic)
        try Data(package.standardizedFileURL.path.utf8).write(to: pathURL(for: package), options: .atomic)
    }

    /// The unsaved working copy of `package`, if there is one.
    public nonisolated static func draftManifest(for package: URL) -> Manifest? {
        guard let data = try? Data(contentsOf: draftURL(for: package)) else { return nil }
        return try? EncorePackage.decodeManifest(data)
    }

    nonisolated static func allDraftPackages() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "path" }.compactMap { file in
            guard let path = try? String(contentsOf: file, encoding: .utf8) else { return nil }
            let url = URL(fileURLWithPath: path).standardizedFileURL
            // A draft whose mix is gone is stale.
            guard FileManager.default.fileExists(atPath: url.path),
                  FileManager.default.fileExists(atPath: draftURL(for: url).path) else { return nil }
            return url
        }
    }
}

extension EncorePackage {
    /// The package with its unsaved edits applied, if it has any (what plays and what Studio shows).
    public static func loadWorking(from url: URL) throws -> EncorePackage {
        var package = try load(from: url)
        if let draft = Drafts.draftManifest(for: url) { package.manifest = draft }
        return package
    }

    /// Keeps this manifest as the unsaved working copy (the package's own file is untouched).
    @MainActor
    public func saveDraft() throws {
        try Drafts.shared.write(manifest, for: url)
    }
}
