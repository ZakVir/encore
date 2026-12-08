import AppKit
import EncoreKit
import QuickLookThumbnailing

/// macOS Quick Look thumbnail extension for `.encore` and `.encorez` packages.
final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(
        for request: QLFileThumbnailRequest,
        _ handler: @escaping (QLThumbnailReply?, (any Error)?) -> Void
    ) {
        let image = loadThumbnailImage(from: request.fileURL)
        let maxSize = request.maximumSize
        let contextSize = CGSize(width: min(maxSize.width, maxSize.height), height: min(maxSize.width, maxSize.height))

        let reply = QLThumbnailReply(contextSize: contextSize, currentContextDrawing: { () -> Bool in
            let rect = CGRect(origin: .zero, size: contextSize)
            if let image {
                image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
            } else {
                NSColor.systemPink.setFill()
                NSBezierPath(roundedRect: rect, xRadius: contextSize.width * 0.14, yRadius: contextSize.height * 0.14).fill()
            }
            return true
        })

        handler(reply, nil)
    }

    private func loadThumbnailImage(from url: URL) -> NSImage? {
        let packageURL: URL
        var tempDir: URL?
        if url.pathExtension.lowercased() == "encorez" {
            let dir = FileManager.default.temporaryDirectory.appending(path: "encore-thumb-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let unpacked = try? ZipArchive.unpack(url, into: dir) else {
                try? FileManager.default.removeItem(at: dir)
                return nil
            }
            packageURL = unpacked
            tempDir = dir
        } else {
            packageURL = url
        }
        defer {
            if let tempDir {
                try? FileManager.default.removeItem(at: tempDir)
            }
        }

        let thumbURL = packageURL.appending(path: "thumbnail.png")
        if let img = NSImage(contentsOf: thumbURL) {
            return img
        }

        if let package = try? EncorePackage.load(from: packageURL),
           let firstTrackID = package.manifest.playOrder.first,
           let artRel = package.manifest.tracks[firstTrackID]?.art {
            return NSImage(contentsOf: packageURL.appending(path: artRel))
        }
        return nil
    }
}
