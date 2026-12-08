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
    let onSeek: (Double) -> Void
    let onLyrics: () -> Void
    let onAirPlay: () -> Void
    let onQueue: () -> Void
    let onMore: () -> Void
    /// "Resume Music", or "Start <moment>" at a hold point (B4).
    var micButtonTitle: String = "Resume Music"
    /// Banner text: "Mic On" for announcements, the moment's name at a hold point.
    var micBannerTitle: String = "Mic On"

    var body: some View {
        ZStack {
            meshBackground
                .ignoresSafeArea()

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

    private var meshBackground: some View {
        ZStack {
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                    [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
                    [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                ],
                colors: [
                    artColor.opacity(0.65), artColor.opacity(0.35), Color.indigo.opacity(0.5),
                    artColor.opacity(0.45), Color.purple.opacity(0.45), Color.indigo.opacity(0.45),
                    Color.black.opacity(0.85), artColor.opacity(0.3), Color.black.opacity(0.9)
                ]
            )
            LinearGradient(
                colors: [.black.opacity(0.15), .black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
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
                Text("Music paused · \(Self.formatTime(micElapsed))")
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
        .opacity(micOn ? 0.55 : 1.0)
        .saturation(micOn ? 0.6 : 1.0)
        .accessibilityLabel("Album Artwork for \(title)")
    }

    private var titleRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(artist)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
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

    private var scrubberSection: some View {
        let progress = duration > 0 ? min(max(elapsed / duration, 0), 1) : 0
        let remaining = max(0, duration - elapsed)

        return VStack(spacing: 7) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.28))
                    Capsule()
                        .fill(.white.opacity(0.92))
                        .frame(width: proxy.size.width * progress)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { value in
                            guard proxy.size.width > 0 else { return }
                            let fraction = min(max(value.location.x / proxy.size.width, 0), 1)
                            onSeek(fraction * duration)
                        }
                )
            }
            .frame(height: 6)
            .accessibilityElement()
            .accessibilityLabel("Playback Position")
            .accessibilityValue("\(Self.formatTime(elapsed)) of \(Self.formatTime(duration))")

            HStack {
                Text(Self.formatTime(elapsed))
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
            Text("Paused at \(Self.formatTime(elapsed)) · fades back in over 2 s")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else if let nextSongTitle {
            Text(nextStatusText(song: nextSongTitle))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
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
                    Label(micButtonTitle, systemImage: micButtonTitle == "Resume Music" ? "mic.fill" : "play.fill")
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
                HStack(spacing: 48) {
                    Button(action: onMicToggle) {
                        Image(systemName: "mic")
                            .font(.title2.weight(.medium))
                            .frame(width: 60, height: 60)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("Mic, fade music out for an announcement")

                    Button(action: onPlayPause) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 42, weight: .semibold))
                            .frame(width: 66, height: 66)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPlaying ? "Pause" : "Play")

                    Button(action: onSkip) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .frame(width: 60, height: 60)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Skip, choose a song to jump to")
                }
            }
        }
        .frame(height: 66)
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
            .buttonStyle(.plain)
            .accessibilityLabel("Lyrics")

            Spacer()

            Button(action: onAirPlay) {
                Image(systemName: "airplayaudio")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Audio Output")

            Spacer()

            Button(action: onQueue) {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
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
