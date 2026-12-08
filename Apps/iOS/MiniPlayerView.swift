import EncoreKit
import SwiftUI

struct MiniPlayerView: View {
    let title: String
    let subtitle: String?
    let artColor: Color
    var artURL: URL? = nil
    let isPlaying: Bool
    let micOn: Bool
    let onTap: () -> Void
    let onPlayPause: () -> Void
    let onMicToggle: () -> Void

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var isInline: Bool { placement == .inline }

    var body: some View {
        HStack(spacing: 11) {
            Button(action: onTap) {
                HStack(spacing: 11) {
                    artworkCircle
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if !isInline, let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Now Playing: \(title)")

            Button(action: onPlayPause) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")

            if !isInline {
                micButton
            }
        }
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var artworkCircle: some View {
        let size: CGFloat = isInline ? 30 : 40
        if let artURL, let image = UIImage(contentsOfFile: artURL.path) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(.circle)
                .accessibilityHidden(true)
        } else {
            placeholderArt(size: size)
        }
    }

    private func placeholderArt(size: CGFloat) -> some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [artColor, artColor.opacity(0.6), .indigo.opacity(0.8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                Circle()
                    .fill(.white.opacity(0.75))
                    .padding(size * 0.3)
                    .blur(radius: 2)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var micButton: some View {
        if micOn {
            Button(action: onMicToggle) {
                Image(systemName: "mic.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.red, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mic On, Resume Music")
        } else {
            Button(action: onMicToggle) {
                Image(systemName: "mic")
                    .font(.body.weight(.medium))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mic, Fade Music Out for an Announcement")
        }
    }
}

#Preview("Mini Player") {
    TabView {
        Tab("Home", systemImage: "house") {
            Color.black.ignoresSafeArea()
        }
        Tab("Library", systemImage: "square.grid.2x2") {
            Color.black.ignoresSafeArea()
        }
        Tab("Moments", systemImage: "star") {
            Color.black.ignoresSafeArea()
        }
        Tab("Mac", systemImage: "desktopcomputer") {
            Color.black.ignoresSafeArea()
        }
    }
    .tabViewBottomAccessory {
        MiniPlayerView(
            title: "Saffron Skies",
            subtitle: "Up Next in 0:42",
            artColor: .pink,
            isPlaying: true,
            micOn: false,
            onTap: {},
            onPlayPause: {},
            onMicToggle: {}
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Mini Player — Mic On") {
    TabView {
        Tab("Home", systemImage: "house") {
            Color.black.ignoresSafeArea()
        }
        Tab("Library", systemImage: "square.grid.2x2") {
            Color.black.ignoresSafeArea()
        }
    }
    .tabViewBottomAccessory {
        MiniPlayerView(
            title: "Saffron Skies",
            subtitle: "Mic on · music paused · 0:24",
            artColor: .pink,
            isPlaying: false,
            micOn: true,
            onTap: {},
            onPlayPause: {},
            onMicToggle: {}
        )
    }
    .preferredColorScheme(.dark)
}
