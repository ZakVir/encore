import ActivityKit
import AppIntents
import EncoreKit
import SwiftUI
import WidgetKit

@main
struct EncoreWidgetsBundle: WidgetBundle {
    var body: some Widget {
        EncoreLiveActivity()
        EncoreMicControl()
        NextMomentWidget()
    }
}

// MARK: - Live Activity (Lock Screen + Dynamic Island)

struct EncoreLiveActivity: Widget {
    var body: some WidgetConfiguration {
        liveActivity
            // Apple Watch shows it in the Smart Stack with the small layout.
            .supplementalActivityFamilies([.small])
    }

    private var liveActivity: some WidgetConfiguration {
        ActivityConfiguration(for: EncoreActivityAttributes.self) { context in
            FamilyAwareLiveActivityView(state: context.state)
                .activityBackgroundTint(.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        artBadge(size: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(context.state.nowTitle)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(context.state.micOn ? "Mic On" : "Next: \(context.state.nextTitle)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.micOn, let since = context.state.micSince {
                        Text(since, style: .timer)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.red)
                    } else if context.state.mixAt > .now {
                        Text(timerInterval: Date.now...context.state.mixAt, countsDown: true)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        if let next = context.state.holdSetName, context.state.micOn {
                            Text("\(context.state.setName ?? "Set") ended · waiting for \(next)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else if context.state.micOn {
                            Text("Music paused for announcement")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("\(context.state.transitionStyle) into \(context.state.nextTitle)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Button(intent: ToggleMicIntent(on: !context.state.micOn)) {
                            Label(
                                context.state.micOn ? (context.state.holdSetName.map { "Start \($0)" } ?? "Resume") : "Mic",
                                systemImage: context.state.micOn ? "mic.fill" : "mic"
                            )
                            .font(.caption.weight(.semibold))
                        }
                        .tint(context.state.micOn ? .red : .pink)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.micOn ? "mic.fill" : "waveform")
                    .foregroundStyle(context.state.micOn ? .red : .pink)
                    .accessibilityLabel(context.state.micOn ? "Mic On" : "Encore Playing")
            } compactTrailing: {
                if context.state.micOn, let since = context.state.micSince {
                    Text(since, style: .timer)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.red)
                        .frame(maxWidth: 44)
                } else if context.state.mixAt > .now {
                    Text(timerInterval: Date.now...context.state.mixAt, countsDown: true)
                        .font(.caption2.monospacedDigit())
                        .frame(maxWidth: 44)
                } else {
                    Text("Mix")
                        .font(.caption2)
                }
            } minimal: {
                Image(systemName: context.state.micOn ? "mic.fill" : "waveform")
                    .foregroundStyle(context.state.micOn ? .red : .pink)
                    .accessibilityLabel(context.state.micOn ? "Mic On" : "Encore")
            }
        }
    }

    private func artBadge(size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [.pink, .purple, .indigo],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: size, height: size)
            .overlay {
                Circle()
                    .fill(.white.opacity(0.75))
                    .padding(size * 0.28)
                    .blur(radius: 2)
            }
            .accessibilityHidden(true)
    }
}

private struct LockScreenLiveActivityView: View {
    let state: EncoreActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.pink, .purple, .indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 52, height: 52)
                    .overlay {
                        Circle()
                            .fill(.white.opacity(0.8))
                            .padding(14)
                            .blur(radius: 2)
                    }
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    if let setName = state.setName {
                        Text(setName.uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    Text(state.nowTitle)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if state.micOn {
                        HStack(spacing: 4) {
                            Text(state.holdSetName != nil ? "Set ended · waiting" : "Mic on · music paused")
                            if let since = state.micSince {
                                Text("·")
                                Text(since, style: .timer)
                            }
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.red)
                    } else if state.mixAt > .now {
                        HStack(spacing: 4) {
                            Text("Next: \(state.nextTitle) · \(state.transitionStyle) in")
                            Text(timerInterval: Date.now...state.mixAt, countsDown: true)
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                    } else {
                        Text("Next: \(state.nextTitle) · \(state.transitionStyle)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            Capsule()
                .fill(.white.opacity(0.25))
                .frame(height: 5)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(.white)
                        .frame(width: 180)
                }

            HStack(spacing: 40) {
                Button(intent: TogglePlaybackIntent()) {
                    Image(systemName: state.micOn ? "play.fill" : "pause.fill")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state.micOn ? "Play" : "Pause")

                Button(intent: ToggleMicIntent(on: !state.micOn)) {
                    Label(
                        state.micOn ? (state.holdSetName.map { "Start \($0)" } ?? "Resume Music") : "Mic",
                        systemImage: state.micOn ? "mic.fill" : "mic"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(
                        state.micOn ? Color.red : Color.white.opacity(0.18),
                        in: .capsule
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state.micOn ? (state.holdSetName.map { "Start \($0)" } ?? "Mic On, Resume Music") : "Mic, Fade Music Out")
            }
        }
        .padding(16)
    }
}

// MARK: - Control Center Mic Toggle

struct EncoreMicControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "app.encore.ios.widgets.mic") {
            ControlWidgetToggle(
                "Mic",
                isOn: false,
                action: ControlMicIntent()
            ) { isOn in
                Label(isOn ? "Mic On" : "Mic", systemImage: isOn ? "mic.fill" : "mic")
            }
            .tint(.red)
        }
        .displayName("Encore Mic")
        .description("Fade the party music out for an announcement, or resume it.")
    }
}

// MARK: - Next Moment Home Screen Widget

struct NextMomentEntry: TimelineEntry {
    let date: Date
    let momentName: String
    let scheduledTime: String
    let detail: String
    let holdBefore: Bool
}

struct NextMomentProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextMomentEntry {
        NextMomentEntry(
            date: .now,
            momentName: "Family Dance Medley",
            scheduledTime: "8:15 PM",
            detail: "4 songs · 6 min 40 sec",
            holdBefore: true
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (NextMomentEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextMomentEntry>) -> Void) {
        let entry = placeholder(in: context)
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(900))))
    }
}

struct NextMomentWidget: Widget {
    let kind = "app.encore.ios.widgets.next-moment"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextMomentProvider()) { entry in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Up Next · \(entry.scheduledTime)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.pink)
                    Spacer()
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.pink)
                        .accessibilityHidden(true)
                }

                Text(entry.momentName)
                    .font(.headline)
                    .lineLimit(2)

                Text(entry.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if entry.holdBefore {
                    Label("Hold Point · Tap Mic to Start", systemImage: "mic")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Next Moment")
        .description("Shows the next scheduled moment and hold point for tonight's party.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}


/// The Lock Screen layout on iPhone; a compact one on Apple Watch's Smart Stack (and CarPlay).
struct FamilyAwareLiveActivityView: View {
    let state: EncoreActivityAttributes.ContentState
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: WatchLiveActivityView(state: state)
        default: LockScreenLiveActivityView(state: state)
        }
    }
}

/// Smart Stack on Apple Watch: the song, "Echo Out in 0:42 · Set", Pause and a Mic button.
struct WatchLiveActivityView: View {
    let state: EncoreActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(state.nowTitle).font(.headline).lineLimit(1)
                Group {
                    if state.micOn {
                        Text("Mic on · music paused").foregroundStyle(.red)
                    } else if state.mixAt > .now {
                        (Text("\(state.transitionStyle) in ") + Text(timerInterval: Date.now...state.mixAt, countsDown: true)
                            + Text(state.setName.map { " · \($0)" } ?? ""))
                    } else {
                        Text(state.setName ?? "Next: \(state.nextTitle)")
                    }
                }
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack(spacing: 6) {
                Button(intent: TogglePlaybackIntent()) {
                    Image(systemName: "pause.fill").frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .background(Circle().fill(.white.opacity(0.18)))
                .accessibilityLabel("Play or pause")
                Button(intent: ToggleMicIntent(on: !state.micOn)) {
                    Label(state.micOn ? "Resume" : "Mic", systemImage: "mic.fill")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.plain)
                .background(Capsule().fill(state.micOn ? Color.red : .white.opacity(0.18)))
                .accessibilityLabel(state.micOn ? "Resume music" : "Mic on")
            }
        }
        .padding(10)
    }
}
