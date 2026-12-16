import AppIntents
import SwiftUI
import WidgetKit

@main
struct EncoreWatchWidgets: WidgetBundle {
    var body: some Widget {
        EncoreComplication()
        NextMomentWatchWidget()
        EncoreWatchMicControl()
    }
}

// MARK: - Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchSnapshot?
    var relevance: TimelineEntryRelevance?
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: WatchSnapshot(songTitle: "Saffron Skies", technique: "Echo Out",
                                                          transitionAt: .now.addingTimeInterval(42), cycleStart: .now.addingTimeInterval(-60),
                                                          setName: "Dance Floor", micOn: false, nextMomentName: "Cake",
                                                          nextMomentAt: .now.addingTimeInterval(760)))
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(WatchSnapshot.load().map { SnapshotEntry(date: .now, snapshot: $0) } ?? placeholder(in: context))
    }

    /// One entry a minute for the next half hour (the countdown text runs itself); rises in the Smart Stack as the
    /// next moment gets close.
    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snap = WatchSnapshot.load()
        let now = Date.now
        let entries = (0..<30).map { i -> SnapshotEntry in
            let date = now.addingTimeInterval(Double(i) * 60)
            var score: Float = 0.1
            if let at = snap?.nextMomentAt {
                let minutes = at.timeIntervalSince(date) / 60
                score = minutes < 0 ? 0.1 : minutes < 5 ? 1 : minutes < 20 ? 0.7 : 0.3
            }
            if snap?.micOn == true { score = 1 }
            return SnapshotEntry(date: date, snapshot: snap, relevance: TimelineEntryRelevance(score: score))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Complications (circular: Mic + ring to the next mix; rectangular: ENCORE / Echo Out in 0:42 / set)

struct EncoreComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EncoreComplication", provider: SnapshotProvider()) { entry in
            ComplicationView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "encore://now"))
        }
        .configurationDisplayName("Encore")
        .description("The next mix, and the Mic.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct ComplicationView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let snap = entry.snapshot
        switch family {
        case .accessoryCircular:
            Gauge(value: snap?.ringProgress(at: entry.date) ?? 0) {
                Image(systemName: "mic.fill")
            } currentValueLabel: {
                Image(systemName: "mic.fill").foregroundStyle(snap?.micOn == true ? Color.red : .white)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(Color.encorePink)
            .accessibilityLabel(snap?.micOn == true ? "Mic on" : "Encore, Mic")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text("ENCORE").font(.caption2.weight(.semibold)).foregroundStyle(Color.encorePink)
                transitionText(snap).font(.headline).lineLimit(1)
                Text(snap?.setName ?? snap?.songTitle ?? "Open Encore on iPhone").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            transitionText(snap)
        default:
            Image(systemName: snap?.micOn == true ? "mic.fill" : "music.note")
                .widgetLabel { transitionText(snap) }
        }
    }

    @ViewBuilder func transitionText(_ snap: WatchSnapshot?) -> some View {
        if snap?.micOn == true {
            Text("Mic on")
        } else if let t = snap?.technique, let at = snap?.transitionAt, at > entry.date {
            Text("\(t) in ") + Text(timerInterval: entry.date...at, countsDown: true)
        } else {
            Text(snap?.songTitle ?? "Encore")
        }
    }
}

// MARK: - Smart Stack: the next moment or set ("Cake · in 12:40")

struct NextMomentWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EncoreNextMoment", provider: SnapshotProvider()) { entry in
            NextMomentView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "encore://sets"))
        }
        .configurationDisplayName("Next Moment")
        .description("The next moment or set tonight.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct NextMomentView: View {
    let entry: SnapshotEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("ENCORE · NEXT MOMENT").font(.caption2.weight(.semibold)).foregroundStyle(Color.encorePink)
            if let name = entry.snapshot?.nextMomentName {
                if let at = entry.snapshot?.nextMomentAt, at > entry.date {
                    (Text("\(name) · in ") + Text(timerInterval: entry.date...at, countsDown: true)).font(.headline).lineLimit(1)
                } else {
                    Text(name).font(.headline).lineLimit(1)
                }
            } else {
                Text("Nothing planned").font(.headline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Control Center / Action button: Mic

struct EncoreWatchMicControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "EncoreWatchMic") {
            ControlWidgetToggle("Mic", isOn: WatchSnapshot.load()?.micOn ?? false, action: WatchMicIntent()) { on in
                Label(on ? "Mic On" : "Mic", systemImage: "mic.fill")
            }
            .tint(.red)
        }
        .displayName("Encore Mic")
        .description("Fade the party music out for an announcement, or bring it back.")
    }
}
