import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

/// Four-quadrant color palette extracted from album artwork, darkened for legible UI overlays.
struct ArtPalette: Sendable, Equatable {
    let topLeading: Color
    let topTrailing: Color
    let bottomLeading: Color
    let bottomTrailing: Color
    let average: Color

    static let fallback = ArtPalette(
        topLeading: Color(red: 0.36, green: 0.17, blue: 0.33),
        topTrailing: Color(red: 0.23, green: 0.17, blue: 0.42),
        bottomLeading: Color(red: 0.29, green: 0.12, blue: 0.17),
        bottomTrailing: Color(red: 0.14, green: 0.13, blue: 0.22),
        average: Color(red: 0.26, green: 0.15, blue: 0.29)
    )

    private final class Box: @unchecked Sendable {
        let palette: ArtPalette
        init(_ palette: ArtPalette) { self.palette = palette }
    }

    private final class Cache: @unchecked Sendable {
        let storage = NSCache<NSURL, Box>()
    }

    private static let cache = Cache()

    static func from(url: URL?) -> ArtPalette? {
        guard let url else { return nil }
        let key = url as NSURL
        if let cached = cache.storage.object(forKey: key) {
            return cached.palette
        }

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 32,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let size = 32
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: &pixels,
                width: size,
                height: size,
                bitsPerComponent: 8,
                bytesPerRow: size * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        func averageColor(xRange: Range<Int>, yRange: Range<Int>) -> Color {
            var rSum = 0.0, gSum = 0.0, bSum = 0.0, count = 0.0
            for y in yRange {
                for x in xRange {
                    let i = (y * size + x) * 4
                    rSum += Double(pixels[i]) / 255.0
                    gSum += Double(pixels[i + 1]) / 255.0
                    bSum += Double(pixels[i + 2]) / 255.0
                    count += 1
                }
            }
            guard count > 0 else { return Color(red: 0.25, green: 0.16, blue: 0.28) }
            return darkenedLegibleColor(r: rSum / count, g: gSum / count, b: bSum / count)
        }

        let half = size / 2
        let tl = averageColor(xRange: 0..<half, yRange: 0..<half)
        let tr = averageColor(xRange: half..<size, yRange: 0..<half)
        let bl = averageColor(xRange: 0..<half, yRange: half..<size)
        let br = averageColor(xRange: half..<size, yRange: half..<size)
        let avg = averageColor(xRange: 0..<size, yRange: 0..<size)

        let palette = ArtPalette(
            topLeading: tl,
            topTrailing: tr,
            bottomLeading: bl,
            bottomTrailing: br,
            average: avg
        )
        cache.storage.setObject(Box(palette), forKey: key)
        return palette
    }

    private static func darkenedLegibleColor(r: Double, g: Double, b: Double) -> Color {
        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let delta = maxC - minC

        var hue = 0.0
        if delta > 0.0001 {
            if maxC == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
            } else if maxC == g {
                hue = ((b - r) / delta) + 2
            } else {
                hue = ((r - g) / delta) + 4
            }
            hue /= 6.0
            if hue < 0 { hue += 1 }
        }

        let rawSat = maxC > 0.0001 ? (delta / maxC) : 0
        let saturation = min(max(rawSat, 0.22), 0.92)
        // Map brightness into 0.35...0.45 for consistent dark legibility
        let brightness = 0.35 + min(max(maxC, 0), 1) * 0.10

        return Color(hue: hue, saturation: saturation, brightness: brightness)
    }
}

/// Animated 3×3 `MeshGradient` driven by `ArtPalette`, cross-fading over 1.5 s on track change.
struct ArtMeshBackground: View {
    let palette: ArtPalette

    init(palette: ArtPalette) {
        self.palette = palette
    }

    init(url: URL?) {
        self.palette = ArtPalette.from(url: url) ?? .fallback
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let dx = Float(sin(t * 0.25) * 0.06)
            let dy = Float(cos(t * 0.2) * 0.06)

            ZStack {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5 + dx, 0.0], [1.0, 0.0],
                        [0.0, 0.5 + dy], [0.5 - dx, 0.5 - dy], [1.0, 0.5 + dx],
                        [0.0, 1.0], [0.5 - dy, 1.0], [1.0, 1.0]
                    ],
                    colors: [
                        palette.topLeading, palette.average, palette.topTrailing,
                        palette.topLeading.opacity(0.9), palette.average, palette.topTrailing.opacity(0.9),
                        palette.bottomLeading, Color.black.opacity(0.85), palette.bottomTrailing
                    ]
                )
                LinearGradient(
                    colors: [.black.opacity(0.1), .black.opacity(0.45)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .animation(.easeInOut(duration: 1.5), value: palette)
        .ignoresSafeArea()
    }
}
