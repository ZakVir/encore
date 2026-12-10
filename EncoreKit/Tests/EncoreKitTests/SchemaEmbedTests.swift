import Foundation
import Testing
@testable import EncoreKit

@Suite struct SchemaEmbedTests {
    /// `encore schema` prints the embedded copy; it must match the published schema exactly.
    @Test func embeddedSchemaMatchesFormatFolder() throws {
        let published = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../Format/encore.schema.json").standardizedFileURL
        let expected = try String(contentsOf: published, encoding: .utf8)
        let embedded = String(decoding: try EncoreCoding.schemaData(), as: UTF8.self)
        #expect(embedded == expected)
        #expect((try? JSONSerialization.jsonObject(with: EncoreCoding.schemaData())) != nil)
    }
}
