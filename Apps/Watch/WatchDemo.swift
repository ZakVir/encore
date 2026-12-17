#if DEBUG
import SwiftUI
import UIKit

/// Screens with sample data for layout checks in the simulator: launch with `-demo <name>`.
enum WatchDemo {
    static var requested: String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "-demo"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func state(_ name: String) -> WatchState? {
        if name == "connect" { return nil }
        let now = Date.now
        func song(_ id: String, _ title: String, _ artist: String) -> WatchState.Song { .init(id: id, title: title, artist: artist, art: cover(id)) }
        let next = song("ghb", "Golden Hour Bhangra", "Kiran Dhillon")
        var s = WatchState(sentAt: now, partyName: "Cousin's Party", now: song("ss", "Saffron Skies", "Arjun Mehra"),
                           elapsed: 138, duration: 223, isPlaying: true, volume: 0.7,
                           transition: .init(technique: "Echo Out", startsAt: now.addingTimeInterval(42), lengthBars: 8, length: 15, next: next),
                           currentSetID: "dance", currentSetName: "Dance Floor",
                           sets: [.init(id: "m", name: "Mehndi Vibes", kind: "background", rule: "Loops · quiet", status: .done),
                                  .init(id: "dance", name: "Dance Floor", kind: "dance", rule: "Until 9:30", status: .playing),
                                  .init(id: "c", name: "Cousins' Dance", kind: "performance", rule: "After Dance Floor", status: .upNext),
                                  .init(id: "cake", name: "Cake", kind: "ceremony", rule: "When you tap", status: .later)],
                           queue: [.init(song: next, transitionLabel: "Echo Out · 8 bars", setID: "dance", setName: "Dance Floor"),
                                   .init(song: song("dd", "Dhol Diaries", "Sukh Brar"), transitionLabel: "Blend · 16 bars", setID: "dance", setName: "Dance Floor"),
                                   .init(song: song("rg", "Rooftop Giddha", "Mehak & Co."), transitionLabel: nil, setID: "dance", setName: "Dance Floor")],
                           route: "iPhone · Mac")
        switch name {
        case "mixing": s.transition?.startsAt = now.addingTimeInterval(-6); s.transition?.length = 60
        case "mic": s.micOn = true; s.micSince = now.addingTimeInterval(-24)
        case "hold": s.micOn = true; s.micSince = now; s.holdName = "Family Dance Medley"
        case "queue2":
            s.queue += (1...6).map { .init(song: song("x\($0)", "A Much Longer Song Title \($0)", "Some Artist feat. Another"), transitionLabel: "Blend · 16 bars", setID: "c", setName: "Cousins' Dance") }
        case "sets2":
            s.sets += [.init(id: "late", name: "Late Night Bhangra", kind: "dance", rule: "Until midnight", status: .later),
                       .init(id: "end", name: "Last Song", kind: "dance", rule: "When you tap", status: .later)]
        case "pending": s.pending = .init(kind: .skip, name: "Rooftop Giddha", at: now.addingTimeInterval(14))
        default: break
        }
        for i in s.sets.indices { s.sets[i].art = cover(s.sets[i].id) }
        s.holdArt = cover("hold")
        return s
    }

    /// A made-up cover: a colour per song with two shapes.
    private static func cover(_ id: String) -> Data? {
        let hue = Double(id.unicodeScalars.reduce(7) { ($0 * 31 + Int($1.value)) % 360 }) / 360
        guard let c = CGContext(data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.setFillColor(UIColor(hue: hue, saturation: 0.75, brightness: 0.6, alpha: 1).cgColor); c.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
        c.setFillColor(UIColor(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.6, brightness: 0.95, alpha: 1).cgColor)
        c.fillEllipse(in: CGRect(x: 20, y: 24, width: 56, height: 56))
        c.setFillColor(UIColor(white: 0, alpha: 0.35).cgColor); c.fill(CGRect(x: 0, y: 0, width: 96, height: 26))
        return c.makeImage().flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.8) }
    }
}
#endif
