import Foundation

/// A `.encore` document package on disk (a folder Finder shows as one file).
public struct EncorePackage: Sendable {
    public static let fileExtension = "encore"
    public static let zippedExtension = "encorez"
    public static let utiIdentifier = "app.encore.mix"
    public static let zippedUTIIdentifier = "app.encore.mix-zipped"

    public static let standardDirectories = [
        "tracks", "stems", "analysis", "lyrics", "waveforms", "art", "segments", "previews", "backup", "reports",
    ]

    public let url: URL
    public var manifest: Manifest

    public init(url: URL, manifest: Manifest) {
        self.url = url
        self.manifest = manifest
    }

    public var manifestURL: URL { url.appending(path: "manifest.json") }

    public func resolve(_ relativePath: String) -> URL { url.appending(path: relativePath) }

    // MARK: Load

    public static func load(from url: URL) throws -> EncorePackage {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw EncoreError.notAPackage(url.lastPathComponent)
        }
        let manifestURL = url.appending(path: "manifest.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw EncoreError.missingManifest(url.lastPathComponent)
        }
        let data = try Data(contentsOf: manifestURL)
        let manifest = try decodeManifest(data)
        return EncorePackage(url: url, manifest: manifest)
    }

    /// Decodes and migrates a manifest. Throws readable errors.
    public static func decodeManifest(_ data: Data) throws -> Manifest {
        let header: Header
        do {
            header = try EncoreCoding.decoder().decode(Header.self, from: data)
        } catch let error as DecodingError {
            throw EncoreError.invalidManifest(error.readableDescription)
        }
        guard header.format == Manifest.formatName else { throw EncoreError.unsupportedFormat(header.format) }
        guard header.version <= Manifest.currentVersion else { throw EncoreError.unsupportedVersion(header.version) }
        let migrated = try Migrations.migrate(data, from: header.version)
        do {
            return try EncoreCoding.decoder().decode(Manifest.self, from: migrated)
        } catch let error as DecodingError {
            throw EncoreError.invalidManifest(error.readableDescription)
        }
    }

    private struct Header: Decodable {
        var format: String
        var version: Int
    }

    // MARK: Save

    /// Atomically writes `manifest.json`, keeping up to `backupCount` rolling backups in `.backups/`.
    public func save(backupCount: Int = 10) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        if fm.fileExists(atPath: manifestURL.path), backupCount > 0 {
            let backups = url.appending(path: ".backups")
            try fm.createDirectory(at: backups, withIntermediateDirectories: true)
            let stamp = Self.backupStamp(.now)
            let backupURL = backups.appending(path: "manifest-\(stamp).json")
            if !fm.fileExists(atPath: backupURL.path) {
                try fm.copyItem(at: manifestURL, to: backupURL)
            }
            let existing = try fm.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("manifest-") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for old in existing.dropLast(backupCount) { try? fm.removeItem(at: old) }
        }
        let data = try EncoreCoding.encoder().encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    /// Creates an empty package skeleton with the standard folders and the given manifest.
    @discardableResult
    public static func create(at url: URL, manifest: Manifest) throws -> EncorePackage {
        let fm = FileManager.default
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        for directory in standardDirectories {
            try fm.createDirectory(at: url.appending(path: directory), withIntermediateDirectories: true)
        }
        let package = EncorePackage(url: url, manifest: manifest)
        try package.save(backupCount: 0)
        return package
    }
}

extension EncorePackage {
    /// Sortable, filename-safe timestamp, e.g. `20261220T184501`.
    static func backupStamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withYear, .withMonth, .withDay, .withTime]
        formatter.timeZone = .gmt
        return formatter.string(from: date)
    }
}

/// Format migrations. v1 → v2 needs no data change: the decoder reads a v1 top-level `timeline` as one set
/// ("Main"), and `Manifest.encode` writes such a manifest back in the v1 shape. Add a step per future version.
public enum Migrations {
    public static func migrate(_ data: Data, from version: Int) throws -> Data {
        guard Manifest.supportedVersions.contains(version) else { throw EncoreError.unsupportedVersion(version) }
        return data
    }
}
