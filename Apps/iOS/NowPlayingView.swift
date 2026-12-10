import EncoreKit
import SwiftUI

struct NowPlayingView: View {
    let title: String
    let artist: String
    let artColor: Color
    var artURL: URL? = nil
    let elapsed: Double
    let duration: Double
    let isPlaying: Bool
    let micOn: Bool
    let micElapsed: Double
    let nextSongTitle: String?
    let nextTransitionStyle: String?
    let secondsUntilMix: Double?
    @Binding var volume: Double

    let onPlayPause: () -> Void
    let onMicToggle: () -> Void
    let onSkip: () -> Void
    /// Back to the start of the song, or the song before it.
    var onPrevious: () -> Void = {}
    /// Styles to switch the upcoming transition to live (empty = can't change now).
    var transitionOptions: [Technique] = []
    var onChooseTransition: (Technique) -> Void = { _ in }
    let onSeek: (Double) -> Void
    /// While the finger is on the scrubber: where it is (0…1).
    @State private var scrubFraction: Double?
    let onLyrics: () -> Void
    let onAirPlay: () -> Void
    let onQueue: () -> Void
    let onMore: () -> Void
    /// "Resume Music", or "Start <moment>" at a hold point (B4).
    var micButtonTitle: String = "Resume Music"
    /// Banner text: "Mic On" for announcements, "Hold point" when the plan paused the music.
    var micBannerTitle: String = "Mic on"
    /// Set at a hold point: the moment that's waiting (frame iHold).
    var holdMomentName: String? = nil
    /// The set playing now, above the song title (events with more than one set).
    var setName: String? = nil
    /// The Sets menu entries; empty hides the button.
    var setOptions: [SetMenuOption] = []
    var onGoToSet: (String, SkipTiming) -> Void = { _, _ in }
    /// Non-nil while a set change is pending or scheduled: shows "Cancel Set Change" in the Sets menu.
    var onCancelSetChange: (() -> Void)? = nil
    /// "Going to Dance Party in 0:12": replaces the "Next:" line while a set change is pending.
    var setNotice: String? = nil

    var body: some View {
        ZStack {
            ArtMeshBackground(url: artURL)

            VStack(spacing: 0) {
                if micOn {
                    micBanner
                        .padding(.top, 20)
                        .padding(.bottom, 12)
                }

                Spacer(minLength: 16)

                artworkView
                    .padding(.horizontal, micOn ? 62 : 32)

                Spacer(minLength: 24)

                VStack(spacing: 0) {
                    titleRow
                    scrubberSection
                        .padding(.top, 24)
                    statusLine
                        .padding(.top, 6)
                    transportRow
                        .padding(.top, 18)
                    volumeRow
                        .padding(.top, 24)
                    utilityRow
                        .padding(.top, 28)
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var micBanner: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color.red)
                .frame(width: 30, height: 30)
                .overlay {
                    Image(systemName: "mic.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                }

            VStack(alignment: .leading, spacing: 1) {
                Text(micBannerTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(holdMomentName.map { "Before \($0) · waiting" } ?? "Music paused · \(Self.formatTime(micElapsed))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Mic on, music paused for \(Self.formatTime(micElapsed))")
    }

    private var artworkView: some View {
        Group {
            if let artURL, let image = UIImage(contentsOfFile: artURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [artColor, artColor.opacity(0.6), .indigo.opacity(0.8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [.white.opacity(0.85), artColor.opacity(0.6), .clear],
                                center: .init(x: 0.4, y: 0.35),
                                startRadius: 4,
                                endRadius: 90
                            )
                        )
                        .padding(64)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.38), radius: 24, y: 14)
        .opacity(micOn && holdMomentName == nil ? 0.55 : 1.0)
        .saturation(micOn && holdMomentName == nil ? 0.6 : 1.0)
        .accessibilityLabel("Album Artwork for \(title)")
    }

    private var titleRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let setName {
                    Text(setName.uppercased())
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .accessibilityLabel("Set: \(setName)")
                }
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(artist)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if !setOptions.isEmpty {
                        SetsMenu(options: setOptions, onGoToSet: onGoToSet, onCancelSetChange: onCancelSetChange)
                    }
                    Button(action: onMore) {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.semibold))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("More Options")
                }
            }
        }
    }

    private var scrubberSection: some View {
        let shown = scrubFraction.map { $0 * duration } ?? elapsed
        let progress = duration > 0 ? min(max(shown / duration, 0), 1) : 0
        let remaining = max(0, duration - shown)

        return VStack(spacing: 7) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.28))
                    Capsule()
                        .fill(.white.opacity(0.92))
                        .frame(width: proxy.size.width * progress)
                }
                .frame(height: scrubFraction == nil ? 6 : 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            scrubFraction = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                        }
                        .onEnded { value in
                            let fraction = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                            onSeek(fraction * duration)
                            scrubFraction = nil
                        }
                )
            }
            .frame(height: 28)
            .animation(.easeOut(duration: 0.15), value: scrubFraction == nil)
            .accessibilityElement()
            .accessibilityLabel("Playback Position")
            .accessibilityValue("\(Self.formatTime(elapsed)) of \(Self.formatTime(duration))")
            .accessibilityAdjustableAction { direction in
                onSeek(min(max(0, elapsed + (direction == .increment ? 10 : -10)), duration))
            }

            HStack {
                Text(Self.formatTime(shown))
                Spacer()
                Text("-\(Self.formatTime(remaining))")
            }
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if micOn {
            Text(holdMomentName != nil ? "Music faded out as planned · talk, then tap Start"
                 : "Paused at \(Self.formatTime(elapsed)) · fades back in over 2 s")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else if let setNotice {
            Text(setNotice)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.pink)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        } else if let nextSongTitle {
            if transitionOptions.isEmpty {
                Text(nextStatusText(song: nextSongTitle))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            } else {
                Menu {
                    Section("Change the transition") {
                        ForEach(transitionOptions, id: \.self) { technique in
                            Button { onChooseTransition(technique) } label: {
                                if technique.displayName == nextTransitionStyle {
                                    Label(technique.displayName, systemImage: "checkmark")
                                } else {
                                    Text(technique.displayName)
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(nextStatusText(song: nextSongTitle))
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                }
                .accessibilityHint("Change how this song mixes into the next")
            }
        }
    }

    private func nextStatusText(song: String) -> String {
        var text = "Next: \(song)"
        if let style = nextTransitionStyle, let countdown = secondsUntilMix {
            text += " · \(style) in \(Self.formatTime(countdown))"
        } else if let style = nextTransitionStyle {
            text += " · \(style)"
        }
        return text
    }

    private var transportRow: some View {
        Group {
            if micOn {
                Button(action: onMicToggle) {
                    Label(micButtonTitle, systemImage: "mic.fill")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .accessibilityLabel(micButtonTitle)
            } else {
                HStack(spacing: 26) {
                    Button(action: onMicToggle) {
                        Image(systemName: "mic")
                            .font(.title2.weight(.medium))
                            .frame(width: 60, height: 60)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("Mic, fade music out for an announcement")

                    Button(action: onPrevious) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .frame(width: 52, height: 60)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Previous, back to the start or the song before")

                    Button(action: onPlayPause) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .font(.system(size: 42, weight: .semibold))
                            .frame(width: 66, height: 66)
                    }
                    .buttonStyle(.pressable)
                    .sensoryFeedback(.impact(weight: .light), trigger: isPlaying)
                    .accessibilityLabel(isPlaying ? "Pause" : "Play")

                    Button(action: onSkip) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .frame(width: 60, height: 60)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Skip, choose a song to jump to")
                }
            }
        }
        .frame(height: 66)
        .sensoryFeedback(.impact(weight: .light), trigger: micOn)
    }

    private var volumeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.28))
                    Capsule()
                        .fill(.white.opacity(0.92))
                        .frame(width: proxy.size.width * min(max(volume, 0), 1))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard proxy.size.width > 0 else { return }
                            volume = min(max(value.location.x / proxy.size.width, 0), 1)
                        }
                )
            }
            .frame(height: 6)
            .accessibilityElement()
            .accessibilityLabel("Volume")
            .accessibilityValue("\(Int((volume * 100).rounded())) percent")

            Image(systemName: "speaker.wave.3.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private var utilityRow: some View {
        HStack {
            Button(action: onLyrics) {
                Image(systemName: "quote.bubble")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Lyrics")

            Spacer()

            Button(action: onAirPlay) {
                Image(systemName: "airplayaudio")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Audio Output")

            Spacer()

            Button(action: onQueue) {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Playing Next Queue")
        }
        .padding(.horizontal, 18)
    }

    private static func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

#Preview("Now Playing") {
    @Previewable @State var volume = 0.68
    NowPlayingView(
        title: "Saffron Skies",
        artist: "Arjun Mehra",
        artColor: .pink,
        elapsed: 138,
        duration: 223,
        isPlaying: true,
        micOn: false,
        micElapsed: 0,
        nextSongTitle: "Golden Hour Bhangra",
        nextTransitionStyle: "Echo Out",
        secondsUntilMix: 42,
        volume: $volume,
        onPlayPause: {},
        onMicToggle: {},
        onSkip: {},
        onSeek: { _ in },
        onLyrics: {},
        onAirPlay: {},
        onQueue: {},
        onMore: {}
    )
}

#Preview("Mic On") {
    @Previewable @State var volume = 0.68
    NowPlayingView(
        title: "Saffron Skies",
        artist: "Arjun Mehra",
        artColor: .pink,
        elapsed: 138,
        duration: 223,
        isPlaying: false,
        micOn: true,
        micElapsed: 24,
        nextSongTitle: "Golden Hour Bhangra",
        nextTransitionStyle: "Echo Out",
        secondsUntilMix: 42,
        volume: $volume,
        onPlayPause: {},
        onMicToggle: {},
        onSkip: {},
        onSeek: { _ in },
        onLyrics: {},
        onAirPlay: {},
        onQueue: {},
        onMore: {}
    )
}
