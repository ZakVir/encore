import Foundation

/// Minimal ZIP (store-only, no compression) for `.encorez`.
/// Audio inside a mix is already compressed (FLAC/M4A), so storing is fast and nearly as small.
/// Works on macOS and iOS with no dependencies. Files over 4 GB aren't supported.
public enum ZipArchive {
    struct Entry {
        var path: String
        var data: Data
    }

    // MARK: Pack / unpack .encore <-> .encorez

    /// Zips a `.encore` package folder into a `.encorez` file. Entries are rooted at `<Name>.encore/`.
    public static func pack(package source: URL, to destination: URL) throws {
        let fm = FileManager.default
        let root = source.lastPathComponent
        guard let enumerator = fm.enumerator(at: source, includingPropertiesForKeys: [.isRegularFileKey]) else {
            throw EncoreError.archive("Couldn’t read \(source.path)")
        }
        var entries: [Entry] = []
        let basePath = source.standardizedFileURL.path
        for case let file as URL in enumerator {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let relative = String(file.standardizedFileURL.path.dropFirst(basePath.count + 1))
            if relative.hasPrefix(".backups/") || relative.hasSuffix(".DS_Store") { continue }
            entries.append(Entry(path: "\(root)/\(relative)", data: try Data(contentsOf: file, options: .mappedIfSafe)))
        }
        entries.sort { $0.path < $1.path }
        try write(entries).write(to: destination, options: .atomic)
    }

    /// Unzips a `.encorez` into `directory`, returning the URL of the `.encore` package inside.
    @discardableResult
    public static func unpack(_ archive: URL, into directory: URL) throws -> URL {
        let entries = try read(Data(contentsOf: archive, options: .mappedIfSafe))
        let fm = FileManager.default
        var packageRoot: String?
        for entry in entries {
            let components = entry.path.split(separator: "/").map(String.init)
            guard !components.isEmpty, !components.contains(".."), !entry.path.hasPrefix("/") else {
                throw EncoreError.archive("Unsafe path in archive: \(entry.path)")
            }
            if packageRoot == nil, components[0].hasSuffix(".\(EncorePackage.fileExtension)") { packageRoot = components[0] }
            let target = directory.appending(path: entry.path)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try entry.data.write(to: target, options: .atomic)
        }
        guard let packageRoot else { throw EncoreError.archive("No .encore package inside \(archive.lastPathComponent)") }
        return directory.appending(path: packageRoot)
    }

    // MARK: Format

    static func write(_ entries: [Entry]) throws -> Data {
        var output = Data()
        var central = Data()
        for entry in entries {
            let name = Data(entry.path.utf8)
            guard entry.data.count < Int(UInt32.max), output.count < Int(UInt32.max) else {
                throw EncoreError.archive("Mix too large for .encorez (over 4 GB)")
            }
            let crc = CRC32.checksum(entry.data)
            let offset = UInt32(output.count)
            // Local file header
            output.append(le32: 0x0403_4B50)
            output.append(le16: 20)            // version needed
            output.append(le16: 0x0800)        // flags: UTF-8 names
            output.append(le16: 0)             // method: store
            output.append(le16: 0); output.append(le16: 0x21) // time, date (1980-01-01)
            output.append(le32: crc)
            output.append(le32: UInt32(entry.data.count))
            output.append(le32: UInt32(entry.data.count))
            output.append(le16: UInt16(name.count))
            output.append(le16: 0)
            output.append(name)
            output.append(entry.data)
            // Central directory header
            central.append(le32: 0x0201_4B50)
            central.append(le16: 0x031E)       // made by: Unix, 3.0
            central.append(le16: 20)
            central.append(le16: 0x0800)
            central.append(le16: 0)
            central.append(le16: 0); central.append(le16: 0x21)
            central.append(le32: crc)
            central.append(le32: UInt32(entry.data.count))
            central.append(le32: UInt32(entry.data.count))
            central.append(le16: UInt16(name.count))
            central.append(le16: 0); central.append(le16: 0); central.append(le16: 0); central.append(le16: 0)
            central.append(le32: 0o100644 << 16) // external attrs: regular file 0644
            central.append(le32: offset)
            central.append(name)
        }
        let centralOffset = UInt32(output.count)
        output.append(central)
        output.append(le32: 0x0605_4B50)
        output.append(le16: 0); output.append(le16: 0)
        output.append(le16: UInt16(entries.count)); output.append(le16: UInt16(entries.count))
        output.append(le32: UInt32(central.count))
        output.append(le32: centralOffset)
        output.append(le16: 0)
        return output
    }

    static func read(_ data: Data) throws -> [Entry] {
        let bytes = [UInt8](data)
        func u16(_ at: Int) -> Int { Int(bytes[at]) | Int(bytes[at + 1]) << 8 }
        func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
        // Find end of central directory.
        guard bytes.count >= 22 else { throw EncoreError.archive("Not a zip file") }
        var eocd = bytes.count - 22
        while eocd >= 0, u32(eocd) != 0x0605_4B50 { eocd -= 1 }
        guard eocd >= 0 else { throw EncoreError.archive("Not a zip file") }
        let count = u16(eocd + 10)
        var cursor = u32(eocd + 16)
        var entries: [Entry] = []
        for _ in 0..<count {
            guard cursor + 46 <= bytes.count, u32(cursor) == 0x0201_4B50 else { throw EncoreError.archive("Corrupt central directory") }
            let method = u16(cursor + 10)
            let crc = UInt32(u32(cursor + 16))
            let size = u32(cursor + 20)
            let nameLength = u16(cursor + 28)
            let extraLength = u16(cursor + 30)
            let commentLength = u16(cursor + 32)
            let localOffset = u32(cursor + 42)
            let name = String(decoding: bytes[(cursor + 46)..<(cursor + 46 + nameLength)], as: UTF8.self)
            cursor += 46 + nameLength + extraLength + commentLength
            if name.hasSuffix("/") { continue }
            guard method == 0 else { throw EncoreError.archive("\(name) is compressed; .encorez files must be stored (no compression)") }
            let localNameLength = u16(localOffset + 26)
            let localExtraLength = u16(localOffset + 28)
            let start = localOffset + 30 + localNameLength + localExtraLength
            guard start + size <= bytes.count else { throw EncoreError.archive("Truncated entry \(name)") }
            let payload = data.subdata(in: (data.startIndex + start)..<(data.startIndex + start + size))
            guard CRC32.checksum(payload) == crc else { throw EncoreError.archive("Checksum mismatch in \(name)") }
            entries.append(Entry(path: name, data: payload))
        }
        return entries
    }
}

enum CRC32 {
    static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 { value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
        return value
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { buffer in
            for byte in buffer { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        }
        return crc ^ 0xFFFF_FFFF
    }
}

private extension Data {
    mutating func append(le16 value: UInt16) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    mutating func append(le32 value: UInt32) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
}
