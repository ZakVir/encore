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
    }
}

/// A big round Liquid Glass button.
struct GlassCircleButton: View {
    let systemImage: String
    var size: CGFloat = 46
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.4, weight: .semibold))
                .frame(width: size, height: size)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A big full-width pill (Resume Music, Start …, Go to …).
struct WatchPillButton: View {
    let title: String
    var systemImage: String?
    var color: Color = .encorePink
    var height: CGFloat = 42
    let action: () -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6 * k) {
                if let systemImage { Image(systemName: systemImage).watchFont(13, .bold) }
                Text(title).watchFont(16, .semibold).lineLimit(1).minimumScaleFactor(0.65)
            }
            .padding(.horizontal, 10 * k)
            .frame(maxWidth: .infinity)
            .frame(height: height * k)
            .background(Capsule().fill(color))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct DoubleTapHint: View {
    @Environment(\.watchScale) private var k
    var body: some View {
        Text("or double tap").watchFont(10.5).foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity).padding(.top, 6 * k).padding(.bottom, 12 * k)
    }
}

enum WatchTab: CaseIterable {
    case now, queue, sets
    var title: String { switch self { case .now: "Now"; case .queue: "Up Next"; case .sets: "Sets" } }
    var symbol: String { switch self { case .now: "music.note"; case .queue: "list.bullet"; case .sets: "square.stack.fill" } }
}

/// The buttons to every main page, along the bottom.
struct WatchTabBar: View {
    let current: WatchTab
    let go: (WatchTab) -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        HStack(spacing: 5 * k) {
            ForEach(WatchTab.allCases, id: \.self) { tab in
                Button { go(tab) } label: {
                    VStack(spacing: 1 * k) {
                        Image(systemName: tab.symbol).font(.system(size: 13 * k, weight: .semibold)).frame(height: 15 * k)
                        Text(tab.title).font(.system(size: 10 * k, weight: .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(tab == current ? Color.encorePink : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34 * k)
                    .background(RoundedRectangle(cornerRadius: 13 * k, style: .continuous)
                        .fill(tab == current ? Color.encorePink.opacity(0.22) : .white.opacity(0.14)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == current ? .isSelected : [])
            }
        }
        .padding(.horizontal, 14 * k)
        .padding(.top, 5 * k)
        .padding(.bottom, 8 * k)
    }
}

/// A long list, always showing whole rows that fit the screen. The Crown moves it row by row; a swipe up or down or
/// the arrows move it a screenful.
struct WatchPager<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let perPage: Int
    let spacing: CGFloat
    /// The item that must be visible at first.
    let start: Int?
    @ViewBuilder let row: (Item) -> Row
    /// The first row on screen.
    @State private var top = 0
    @State private var crown = 0.0
    @Environment(\.watchScale) private var k

    private var lastTop: Int { max(0, items.count - perPage) }
    private var shown: Int { min(top, lastTop) }

    var body: some View {
        HStack(alignment: .top, spacing: 5 * k) {
            VStack(spacing: spacing * k) {
                ForEach(items.dropFirst(shown).prefix(perPage)) { row($0) }
            }
            .frame(maxWidth: .infinity, alignment: .top)
            if lastTop > 0 {
                VStack(spacing: 3 * k) {
                    arrow("chevron.up", "Up", by: -perPage)
                    Text("\(min(shown + perPage, items.count))/\(items.count)").watchFont(10.5, .medium).monospacedDigit()
                        .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    arrow("chevron.down", "Down", by: perPage)
                }
                .frame(width: 30 * k)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 18).onEnded { drag in
            guard abs(drag.translation.height) > abs(drag.translation.width) else { return }
            go(to: shown + (drag.translation.height < 0 ? perPage : -perPage))
        })
        .focusable(lastTop > 0)
        .digitalCrownRotation($crown, from: 0, through: Double(max(1, lastTop)), by: 1, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: crown) { _, value in
            let target = min(max(0, Int(value.rounded())), lastTop)
            if target != top { top = target }
        }
        .onAppear {
            var first = start.map { $0 < perPage ? 0 : $0 } ?? 0
            #if DEBUG
            if WatchDemo.requested?.hasSuffix("2") == true { first = perPage }
            #endif
            go(to: first)
        }
    }

    private func go(to target: Int) {
        top = min(max(0, target), lastTop)
        crown = Double(top)
    }

    private func arrow(_ name: String, _ label: String, by rows: Int) -> some View {
        Button { go(to: shown + rows) } label: {
            Image(systemName: name).watchFont(13, .bold)
                .frame(maxWidth: .infinity, maxHeight: 62 * k)
                .background(RoundedRectangle(cornerRadius: 11 * k, style: .continuous).fill(.white.opacity(0.14)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(rows < 0 ? shown == 0 : shown == lastTop)
        .accessibilityLabel(label)
    }
}

/// One full-screen page: a background, the title on the clock's line (with a back button when there's somewhere to go
/// back to), and the content below it.
struct WatchPage<Background: View, Content: View>: View {
    let title: String
    var back: (() -> Void)?
    /// Side margin at the design's size (lists sit wider than text).
    var edge: CGFloat = 16
    /// Main pages show the buttons to the other pages.
    var tab: WatchTab?
    var go: ((WatchTab) -> Void)?
    @ViewBuilder let background: Background
    @ViewBuilder let content: Content
    @Environment(\.watchScale) private var k
    @Environment(\.clockInset) private var clockInset

    var body: some View {
        ZStack(alignment: .top) {
            background
            VStack(spacing: 0) {
                HStack(spacing: 6 * k) {
                    if let back {
                        Button(action: back) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 13 * k, weight: .bold))
                                .frame(width: 27 * k, height: 27 * k)
                                .glassEffect(.regular.interactive(), in: .circle)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")
                    }
                    Text(title).watchFont(16, .semibold).foregroundStyle(Color.encorePink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 62 * k) // the clock
                }
                .padding(.leading, (back == nil ? 16 : 14) * k)
                // On the clock's line.
                .frame(height: 28 * k)
                .padding(.top, max(0, clockInset * 0.42 - 14 * k))
                content
                    .padding(.horizontal, edge * k)
                    .padding(.top, 8 * k)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                if let tab, let go { WatchTabBar(current: tab, go: go) }
            }
        }
    }
}

extension EnvironmentValues {
    /// This Watch's width against the designs' 208 pt.
    @Entry var watchScale: CGFloat = 1
    /// Height of the band the clock sits in.
    @Entry var clockInset: CGFloat = 40
}

/// The designs' text sizes, scaled to the Watch, and a little to the person's text size: every screen must fit without scrolling.
private struct WatchFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.watchScale) private var k
    @ScaledMetric(relativeTo: .body) private var dynamic: CGFloat = 100
    func body(content: Content) -> some View {
        content.font(.system(size: size * max(k, 0.8) * min(max(dynamic / 100, 0.9), 1.08), weight: weight))
    }
}

extension View {
    func watchFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View { modifier(WatchFont(size: size, weight: weight)) }
}

extension Double {
    /// 1:25, 12:40
    var watchClock: String {
        // Clamped: Int is 32-bit on Apple Watch, and a stale date could be years away.
        let s = isFinite ? Int(min(max(0, self), 359_999).rounded()) : 0
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
