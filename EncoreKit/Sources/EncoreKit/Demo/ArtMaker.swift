import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Generated placeholder album art and package thumbnails (no fonts or text, so it renders the same everywhere).
enum ArtMaker {
    static func color(hue: Double, saturation: Double, brightness: Double) -> CGColor {
        let h = (hue.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) * 6
        let c = brightness * saturation
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let m = brightness - c
        let (r, g, b): (Double, Double, Double) = switch Int(h) {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        return CGColor(srgbRed: r + m, green: g + m, blue: b + m, alpha: 1)
    }

    static func cover(hue: Double, seed: String, size: Int) -> CGImage? {
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let s = CGFloat(size)
        let colors = [color(hue: hue, saturation: 0.75, brightness: 0.95), color(hue: hue + 0.08, saturation: 0.85, brightness: 0.45)] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: s, y: s), options: [])
        }
        // A few soft circles, positioned from the title so each cover differs.
        var hash = UInt64(5381)
        for byte in seed.utf8 { hash = hash &* 33 &+ UInt64(byte) }
        for i in 0..<4 {
            hash = hash &* 6_364_136_223_846_793_005 &+ 1
            let x = CGFloat(hash % 1000) / 1000 * s
            let y = CGFloat((hash >> 20) % 1000) / 1000 * s
            let r = s * (0.18 + CGFloat(i) * 0.08)
            context.setFillColor(color(hue: hue + 0.04 * Double(i), saturation: 0.5, brightness: 1).copy(alpha: 0.18)!)
            context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        // A record ring, the Encore motif.
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.35))
        context.setLineWidth(s * 0.012)
        context.strokeEllipse(in: CGRect(x: s * 0.3, y: s * 0.3, width: s * 0.4, height: s * 0.4))
        context.setFillColor(CGColor(gray: 1, alpha: 0.5))
        context.fillEllipse(in: CGRect(x: s * 0.47, y: s * 0.47, width: s * 0.06, height: s * 0.06))
        return context.makeImage()
    }

    static func writeJPEG(hue: Double, title: String, size: Int, to url: URL) throws {
        guard let image = cover(hue: hue, seed: title, size: size) else { return }
        try write(image, type: .jpeg, to: url)
    }

    static func writeThumbnail(hues: [Double], title: String, to url: URL) throws {
        let size = 512
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let tile = size / 2
        for (index, hue) in hues.prefix(4).enumerated() {
            guard let cover = cover(hue: hue, seed: "\(title)\(index)", size: tile) else { continue }
            context.draw(cover, in: CGRect(x: (index % 2) * tile, y: (1 - index / 2) * tile, width: tile, height: tile))
        }
        if let image = context.makeImage() { try write(image, type: .png, to: url) }
    }

    static func write(_ image: CGImage, type: UTType, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw EncoreError.archive("Couldn’t write \(url.lastPathComponent)")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw EncoreError.archive("Couldn’t write \(url.lastPathComponent)") }
    }
}
