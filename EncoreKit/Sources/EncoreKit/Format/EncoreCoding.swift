import Foundation

public enum EncoreCoding {
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// The JSON Schema for `manifest.json` (bundled resource).
    public static func schemaData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "encore.schema", withExtension: "json") else {
            throw EncoreError.missingResource("encore.schema.json")
        }
        return try Data(contentsOf: url)
    }
}

public enum EncoreError: Error, LocalizedError, Equatable {
    case notAPackage(String)
    case missingManifest(String)
    case unsupportedFormat(String)
    case unsupportedVersion(Int)
    case invalidManifest(String)
    case missingResource(String)
    case archive(String)

    public var errorDescription: String? {
        switch self {
        case .notAPackage(let path): "“\(path)” isn’t an Encore mix (expected a .encore folder or a .encorez file)."
        case .missingManifest(let path): "“\(path)” has no manifest.json inside."
        case .unsupportedFormat(let format): "The manifest says format “\(format)”, expected “encore”."
        case .unsupportedVersion(let version):
            "This mix uses format version \(version); this app reads up to version \(Manifest.currentVersion). Update Encore."
        case .invalidManifest(let detail): "manifest.json couldn’t be read: \(detail)"
        case .missingResource(let name): "Missing bundled resource \(name)."
        case .archive(let detail): "Archive error: \(detail)"
        }
    }
}

extension DecodingError {
    /// A plain-English description with the JSON path, for "Copy Errors".
    var readableDescription: String {
        func path(_ context: Context) -> String {
            let keys = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
            return keys.isEmpty ? "(root)" : String(keys.drop { $0 == "." })
        }
        switch self {
        case .keyNotFound(let key, let context): return "\(path(context)): missing required field “\(key.stringValue)”"
        case .typeMismatch(let type, let context): return "\(path(context)): expected \(type). \(context.debugDescription)"
        case .valueNotFound(let type, let context): return "\(path(context)): expected \(type) but found null"
        case .dataCorrupted(let context): return "\(path(context)): \(context.debugDescription)"
        @unknown default: return localizedDescription
        }
    }
}
