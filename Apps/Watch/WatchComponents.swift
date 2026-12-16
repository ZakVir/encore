import SwiftUI
import UIKit

extension Color {
    static let micRed = Color(red: 1, green: 0.27, blue: 0.23)
}

/// A song's cover from the iPhone's small JPEG, or a soft placeholder.
struct WatchCover: View {
    let data: Data?
    var size: CGFloat = 48
    var corner: CGFloat = 10

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.95, green: 0.62, blue: 0.35), Color(red: 0.42, green: 0.22, blue: 0.32)],
                                   startPoint: .top, endPoint: .bottom)
                    Circle().fill(.white.opacity(0.85)).frame(width: size * 0.18).offset(x: size * 0.15, y: -size * 0.15)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The average colour of a cover, for the background wash.
@MainActor
enum CoverTint {
    private static var cache: [Int: Color] = [:]

    static func color(for data: Data?) -> Color {
        guard let data else { return .encorePink }
        let key = data.hashValue
        if let cached = cache[key] { return cached }
        guard let image = UIImage(data: data)?.cgImage else { return .encorePink }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .medium
        context?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let color = Color(red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[2]) / 255)
        cache[key] = color
        return color
    }
}

/// Pure black with a soft wash: purple from the top left, the cover's colour (or a tint) from the bottom right.
struct WatchWash: View {
    var tint: Color = .encorePink
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [Color(red: 0.42, green: 0.16, blue: 0.48).opacity(0.75), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 190)
            RadialGradient(colors: [tint.opacity(0.65), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 230)
        }
        .ignoresSafeArea()
    }
}

/// A big round Liquid Glass button.
struct GlassCircleButton: View {
    let systemImage: String
    var size: CGFloat = 46
    var tint: Color?
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.38, weight: .semibold))
                .frame(width: size, height: size)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .tint(tint)
        .accessibilityLabel(label)
    }
}

/// "Now Playing" in the tint on the left; the system shows the time on the right.
struct WatchHeader: View {
    let title: String
    var color: Color = .encorePink
    var body: some View {
        Text(title)
            .font(.title3.weight(.semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A big full-width pill (Resume Music, Start …, Go to …).
struct WatchPillButton: View {
    let title: String
    var systemImage: String?
    var color: Color = .encorePink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.body.weight(.bold)) }
                Text(title).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(color)
    }
}

extension Double {
    /// 1:25, 12:40
    var watchClock: String {
        let s = Int(max(0, self).rounded())
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
