import EncoreKit
import SwiftUI

struct MenuBarMiniPlayer: View {
    @Environment(\.openWindow) private var openWindow
    let nowPlaying: Track?
    let nextTrack: Track?
    let countdown: String
    var progress: Double = 0.3
    var isPlaying: Bool = true
    var isMicOn: Bool = false
    let onTogglePlayPause: () -> Void
    let onToggleMic: () -> Void
    let onSkipTo: () -> Void
    var artURL: URL? = nil
    /// The playing set and the next one (only for events with more than one set).
    var setName: String? = nil
    var nextSetName: String? = nil
    /// A set-end hold is waiting: the Next Set button reads "Start <set>".
    var isHoldingForSet = false
    var onNextSet: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                CoverImage(url: artURL)
                    .frame(width: 52, height: 52)
                    .clipShape(.rect(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    if let setName {
                        Label(setName, systemImage: "rectangle.stack")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.encorePink)
                            .lineLimit(1)
                            .accessibilityLabel("Current set: \(setName)")
                    }
                    if let nowPlaying {
                        Text(nowPlaying.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(nowPlaying.artist)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("No Track Playing")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }

                    if let subtitle = nextLine {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
            }

            ProgressView(value: min(max(progress, 0), 1))
                .progressViewStyle(.linear)
                .tint(Color.encorePink)
                .accessibilityLabel("Track progress")

            GlassEffectContainer(spacing: 16) {
                HStack(spacing: 16) {
                    Button(action: onTogglePlayPause) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 24, height: 24)
                            .accessibilityLabel(isPlaying ? "Pause" : "Play")
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .help(isPlaying ? "Pause playback (Space)" : "Resume playback (Space)")

                    Button(action: onSkipTo) {
                        Image(systemName: "forward.fill")
                            .frame(width: 24, height: 24)
                            .accessibilityLabel("Skip To")
                    }
                    .buttonStyle(.pressable)
                    .foregroundStyle(.primary)
                    .help("Skip To… (Command-Right Arrow)")
                }
                .frame(maxWidth: .infinity)
            }

            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Button(action: onToggleMic) {
                            Label(isMicOn ? "Resume Music" : "Mic", systemImage: "mic.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(isMicOn ? Color.red : Color.encorePink)
                        .accessibilityLabel(isMicOn ? "Resume Music" : "Mic")
                        .help("Fade music out for an announcement (M)")

                        Button(action: onSkipTo) {
                            Text("Skip To…")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .accessibilityLabel("Skip To")
                        .help("Jump to any song in the mix")
                    }
                    nextSetButton
                }
            }
            Divider()
            Button {
                openWindow(id: "updater")
                NSApp.activate()
            } label: {
                Label("Check for Updates…", systemImage: "arrow.triangle.2.circlepath")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 320)
    }

    /// "Next Set" (or "Start <set>" while a set-end hold waits). Only for events with more than one set.
    @ViewBuilder private var nextSetButton: some View {
        if let nextSetName, let onNextSet {
            if isHoldingForSet {
                Button(action: onNextSet) {
                    Label("Start \(nextSetName)", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Color.encorePink)
                .accessibilityLabel("Start \(nextSetName)")
                .help("Start \(nextSetName)")
            } else {
                Button(action: onNextSet) {
                    Label("Next Set", systemImage: "forward.end.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Next Set: \(nextSetName)")
                .help("Go to \(nextSetName) on the next bar (Shift-Command-Right Arrow)")
            }
        }
    }

    private var nextLine: String? {
        switch (nextTrack, countdown.isEmpty) {
        case let (next?, false):
            return "Next: \(next.title) · \(countdown)"
        case let (next?, true):
            return "Next: \(next.title)"
        case (nil, false):
            return countdown
        case (nil, true):
            return nil
        }
    }
}

#Preview {
    let sampleBeatgrid = Beatgrid(beats: [0, 0.5, 1.0, 1.5], downbeats: [0])
    let now = Track(
        id: "t1",
        title: "Saffron Skies",
        artist: "Arjun Mehra",
        duration: 223,
        bpm: 124,
        key: "A minor",
        camelot: "8A",
        energy: 7,
        genre: "Desi House",
        file: "tracks/t1.flac",
        beatgrid: sampleBeatgrid
    )
    let next = Track(
        id: "t2",
        title: "Golden Hour Bhangra",
        artist: "Kiran Dhillon",
        duration: 229,
        bpm: 126,
        key: "E minor",
        camelot: "9A",
        energy: 8,
        genre: "Bhangra",
        file: "tracks/t2.flac",
        beatgrid: sampleBeatgrid
    )

    MenuBarMiniPlayer(
        nowPlaying: now,
        nextTrack: next,
        countdown: "Echo Out in 0:42",
        progress: 0.3,
        isPlaying: true,
        isMicOn: false,
        onTogglePlayPause: {},
        onToggleMic: {},
        onSkipTo: {}
    )
}
