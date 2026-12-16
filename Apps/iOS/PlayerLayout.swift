import SwiftUI

/// The player's cover and controls on any screen: stacked on a tall one (the cover takes the room that's left), side by
/// side on a wide one (landscape, iPad, a resized Mirroring window). Controls scroll only if they can't fit at all.
struct PlayerLayout<Art: View, Controls: View>: View {
    @ViewBuilder let art: Art
    @ViewBuilder let controls: Controls

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > geo.size.height {
                HStack(spacing: 12) {
                    art.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 12).clipped()
                    fitted.frame(width: min(520, geo.size.width * 0.5))
                }
            } else {
                VStack(spacing: 8) {
                    art.frame(minHeight: 120, maxHeight: .infinity)
                    controls.frame(maxWidth: 560).layoutPriority(1)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    private var fitted: some View {
        ViewThatFits(in: .vertical) {
            controls
            ScrollView(.vertical) { controls }.scrollIndicators(.hidden)
        }
        .frame(maxHeight: .infinity)
    }
}

/// Draws fixed-size artwork choreography at its design size, scaled to the room it gets.
struct ScaledStage<Content: View>: View {
    let design: CGSize
    var maxScale: CGFloat = 1.7
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geo in
            let scale = max(0.2, min(geo.size.width / design.width, geo.size.height / design.height, maxScale))
            content
                .frame(width: design.width, height: design.height)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// Mic at the left; Previous · Play/Pause · Skip evenly spaced with Play/Pause exactly in the middle.
struct PlayerTransport: View {
    let isPlaying: Bool
    let micOn: Bool
    let onMic: () -> Void
    let onPrevious: () -> Void
    let onPlayPause: () -> Void
    let onSkip: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onMic) {
                Image(systemName: "mic.fill")
                    .modifier(MicBounce(trigger: micOn))
                    .font(.title3.weight(.medium))
                    .frame(width: 54, height: 54)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(micOn ? .red : nil).interactive(), in: .circle)
            .accessibilityLabel(micOn ? "Resume Music" : "Mic, fade music out for an announcement")
            .frame(maxWidth: .infinity)

            side("backward.fill", "Previous, back to the start or the song before", onPrevious)

            Button(action: onPlayPause) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .font(.system(size: 42, weight: .semibold))
                    .frame(width: 60, height: 60)
            }
            .buttonStyle(.pressable)
            .sensoryFeedback(.impact(weight: .light), trigger: isPlaying)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            .frame(maxWidth: .infinity)

            side("forward.fill", "Skip, choose a song to jump to", onSkip)

            // Balances the Mic so Play/Pause sits dead centre.
            Color.clear.frame(height: 1).frame(maxWidth: .infinity)
        }
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity, minHeight: 60)
    }

    private func side(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
                .frame(width: 54, height: 60)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
        .frame(maxWidth: .infinity)
    }
}
