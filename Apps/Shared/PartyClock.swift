import EncoreKit
import Foundation

/// Clock times for the party, from the event's start time and time zone.
enum PartyClock {
    static func startDate(_ event: Event) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: event.timezone)
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: "\(event.date) \(event.startTime ?? "18:00")")
    }

    static func time(_ event: Event, offset: Double) -> String {
        guard let start = startDate(event) else { return ManifestSummary.clock(offset) }
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: event.timezone)
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: start.addingTimeInterval(offset))
    }

    static func day(_ event: Event) -> String {
        guard let start = startDate(event) else { return event.date }
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: event.timezone)
        formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: start)
    }

    static func length(_ seconds: Double) -> String {
        let minutes = Int(seconds.rounded()) / 60
        return minutes >= 60 ? "\(minutes / 60) hr \(minutes % 60) min" : "\(minutes) min"
    }
}
