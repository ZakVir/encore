import EncoreKit
import SwiftUI

/// Signature Now Playing mix animation (frames `iNowPlaying` → `iNP2` → `iNP3` → `iNP4`),
/// driven by the audio engine's beat/bar clock (`barPosition`, `totalBars`, `beatFraction`).
struct MixTransitionView: View {
    let outgoingTitle: String
    let outgoingArtist: String
    let incomingTitle: String
    let incomingArtist: String
    let styleName: String
    /// Negative during step-back (`-1..<0`), `0..<Double(totalBars)` during mix, `>= Double(totalBars)` when settled.
    let barPosition: Double
    let totalBars: Int
    /// Fractional position within the current beat (`0..<1`) for subtle pulse.
    let beatFraction: Double
    let timeRemainingSeconds: Int
    let elapsedSeconds: Double
    let durationSeconds: Double
    let isPlaying: Bool
    let isMicOn: Bool
    var outgoingArtURL: URL? = nil
    var incomingArtURL: URL? = nil

    let onPlayPause: () -> Void
    let onMicToggle: () -> Void
    let onSkip: () -> Void
    var onPrevious: () -> Void = {}
    @Binding var volume: Double
    var onLyrics: () -> Void = {}
    var onAirPlay: () -> Void = {}
    var onQueue: () -> Void = {}
    var onMore: () -> Void = {}
    var transitionOptions: [Technique] = []
    var onChooseTransition: (Technique) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var heightClass
    @Namespace private var coverNamespace
    /// Cover beside the controls (landscape): the next cover shows whole instead of peeking past the screen's edge.
    @State private var isWide = false

    /// Landscape on a phone: tighter gaps so the controls fit.
    private func gap(_ points: CGFloat) -> CGFloat { heightClass == .compact ? points * 0.4 : points }

    private enum Phase {
        case preMix      // barPosition < -1
        case stepBack    // -1 <= barPosition < 0 (iNP2)
        case mixing      // 0 <= barPosition < totalBars (iNP3)
        case settled     // barPosition >= totalBars (iNP4)
    }

    private var phase: Phase {
        if barPosition < -1 { return .preMix }
        if barPosition < 0 { return .stepBack }
        if barPosition < Double(totalBars) { return .mixing }
        return .settled
    }

    private var mixProgress: Double {
        guard totalBars > 0 else { return 0 }
        return min(max(barPosition / Double(totalBars), 0), 1)
    }

    var body: some View {
        ZStack {
            meshBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                PlayerLayout {
                    ScaledStage(design: CGSize(width: isWide && phase == .stepBack ? 468 : 353, height: 360)) { artworkStage }
                        .padding(.horizontal, 20)
                } controls: {
                    VStack(spacing: 0) {
                        titleAndScrubber
                            .padding(.horizontal, 26)

                        transportRow
                            .padding(.top, gap(22))
                            .padding(.horizontal, 26)

                        volumeRow
                            .padding(.top, gap(22))
                            .padding(.horizontal, 26)

                        bottomBar
                            .padding(.top, gap(24))
                            .padding(.bottom, gap(16))
                    }
                }
            }
            .foregroundStyle(.white)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isWide = $0 }
        .preferredColorScheme(.dark)
    }

    // MARK: - Background

    private var meshBackground: some View {
        let settled = phase == .settled
        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.5, 0.5], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1]
            ],
            colors: settled
                ? [
                    Color(red: 0.34, green: 0.16, blue: 0.22), Color(red: 0.22, green: 0.10, blue: 0.18), Color(red: 0.12, green: 0.08, blue: 0.14),
                    Color(red: 0.28, green: 0.14, blue: 0.18), Color(red: 0.24, green: 0.12, blue: 0.22), Color(red: 0.16, green: 0.08, blue: 0.20),
                    Color(red: 0.10, green: 0.06, blue: 0.10), Color(red: 0.12, green: 0.07, blue: 0.14), Color(red: 0.08, green: 0.05, blue: 0.09)
                ]
                : [
                    Color(red: 0.26, green: 0.12, blue: 0.24), Color(red: 0.18, green: 0.10, blue: 0.22), Color(red: 0.10, green: 0.08, blue: 0.14),
                    Color(red: 0.22, green: 0.11, blue: 0.18), Color(red: 0.16, green: 0.10, blue: 0.24), Color(red: 0.18, green: 0.10, blue: 0.26),
                    Color(red: 0.09, green: 0.07, blue: 0.12), Color(red: 0.12, green: 0.08, blue: 0.16), Color(red: 0.08, green: 0.06, blue: 0.10)
                ]
        )
        .animation(.easeInOut(duration: 1.5), value: settled)
    }

    // MARK: - Artwork Choreography

    private var artworkStage: some View {
        Group {
            if reduceMotion {
                reduceMotionArtwork
            } else {
                animatedArtwork
            }
        }
    }

    private var reduceMotionArtwork: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if phase == .mixing || phase == .settled {
                    incomingArtwork
                } else {
                    outgoingArtwork
                }
            }
            .frame(width: 310, height: 310)
            .clipShape(.rect(cornerRadius: 16))
            .shadow(color: .black.opacity(0.45), radius: 28, y: 14)
            .animation(.easeInOut(duration: 0.4), value: phase == .mixing || phase == .settled)

            if phase == .stepBack || phase == .mixing {
                transitionCard
                    .padding(8)
            }
        }
    }

    private var animatedArtwork: some View {
        let trigger = phase == .mixing ? 1 : (phase == .settled ? 2 : 0)
        return KeyframeAnimator(initialValue: CoverChoreography(), trigger: trigger) { values in
            ZStack {
                if phase == .settled {
                    incomingArtwork
                        .matchedGeometryEffect(id: "incomingCover", in: coverNamespace)
                        .frame(width: 320, height: 320)
                        .clipShape(.rect(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.45), radius: 30, y: 16)
                } else if phase == .preMix {
                    outgoingArtwork
                        .matchedGeometryEffect(id: "outgoingCover", in: coverNamespace)
                        .frame(width: 320, height: 320)
                        .clipShape(.rect(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.45), radius: 30, y: 16)
                } else if phase == .stepBack {
                    // iNP2: current cover stepped left, next cover peeking from right edge, card below
                    VStack(spacing: 18) {
                        ZStack(alignment: .topLeading) {
                            outgoingArtwork
                                .matchedGeometryEffect(id: "outgoingCover", in: coverNamespace)
                                .frame(width: 248, height: 248)
                                .clipShape(.rect(cornerRadius: 16))
                                .shadow(color: .black.opacity(0.4), radius: 22, y: 10)
                                .scaleEffect(values.outgoingScale)
                                .offset(x: 4, y: 0)

                            incomingArtwork
                                .matchedGeometryEffect(id: "incomingCover", in: coverNamespace)
                                .frame(width: 170, height: 170)
                                .clipShape(.rect(cornerRadius: 14))
                                .offset(x: 290, y: 84)
                                .opacity(0.95)
                        }
                        .frame(maxWidth: .infinity, minHeight: 256, maxHeight: 256, alignment: .topLeading)

                        transitionCard
                            .frame(maxWidth: 230)
                    }
                } else {
                    // iNP3: diagonal covers + glass transition card in open top-right corner
                    ZStack(alignment: .topLeading) {
                        outgoingArtwork
                            .matchedGeometryEffect(id: "outgoingCover", in: coverNamespace)
                            .frame(width: 172, height: 172)
                            .clipShape(.rect(cornerRadius: 14))
                            .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
                            .opacity(max(0.35, 1.0 - mixProgress * 0.45))
                            .offset(x: 4, y: 4)

                        transitionCard
                            .frame(width: 172)
                            .offset(x: 184, y: 8)

                        incomingArtwork
                            .matchedGeometryEffect(id: "incomingCover", in: coverNamespace)
                            .frame(width: 226, height: 226)
                            .clipShape(.rect(cornerRadius: 16))
                            .shadow(color: .black.opacity(0.48), radius: 26, y: 14)
                            .scaleEffect(values.incomingScale)
                            .offset(x: 126, y: 118)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        } keyframes: { _ in
            KeyframeTrack(\.outgoingScale) {
                SpringKeyframe(0.96, duration: 0.25, spring: .smooth)
                SpringKeyframe(1.0, duration: 0.35, spring: .snappy)
            }
            KeyframeTrack(\.incomingScale) {
                SpringKeyframe(1.03, duration: 0.25, spring: .smooth)
                SpringKeyframe(1.0, duration: 0.35, spring: .snappy)
            }
        }
        .animation(.spring(duration: 0.6, bounce: 0.18), value: phase)
    }

    @ViewBuilder private var transitionCard: some View {
        if phase == .stepBack, !transitionOptions.isEmpty {
            Menu {
                Section("Change the transition") {
                    ForEach(transitionOptions, id: \.self) { technique in
                        Button(technique.displayName) { onChooseTransition(technique) }
                    }
                }
            } label: { transitionCardBody }
            .buttonStyle(.plain)
            .accessibilityHint("Change how this song mixes into the next")
        } else {
            transitionCardBody
        }
    }

    private var transitionCardBody: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { _ in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    Text(styleName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Self.formatClock(timeRemainingSeconds))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                }

                MixBarSegmentsView(
                    barPosition: max(0, barPosition),
                    totalBars: totalBars,
                    beatFraction: beatFraction
                )

                Text(phase == .stepBack ? (timeRemainingSeconds > 2 ? "Starts in \(timeRemainingSeconds) seconds" : "Starting now") : "\(outgoingTitle) fades out")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(styleName), \(Self.formatClock(timeRemainingSeconds)) remaining")
        }
    }

    // MARK: - Title, Scrubber & Controls

    private var titleAndScrubber: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(phase == .mixing || phase == .settled ? incomingTitle : outgoingTitle)
                        .font(.title2.bold())
                        .lineLimit(1)
                        .contentTransition(.interpolate)

                    Text(subtitleText)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                        .contentTransition(.interpolate)
                }

                Spacer()

                Button(action: onMore) {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("More Options")
            }

            VStack(spacing: 6) {
                GeometryReader { proxy in
                    let ratio = min(max(elapsedSeconds / max(durationSeconds, 1), 0), 1)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.25))
                        Capsule().fill(.white)
                            .frame(width: proxy.size.width * ratio)
                    }
                }
                .frame(height: 5)

                HStack {
                    Text(Self.formatClock(Int(elapsedSeconds)))
                    Spacer()
                    Text("-\(Self.formatClock(max(0, Int(durationSeconds - elapsedSeconds))))")
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.62))
            }

            if phase == .stepBack {
                Text("\(incomingTitle) is coming in")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(maxWidth: .infinity, alignment: .center)
            } else if phase == .preMix {
                Text("Next: \(incomingTitle) · \(styleName) in \(Self.formatClock(timeRemainingSeconds))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }

    private var subtitleText: String {
        switch phase {
        case .preMix, .stepBack:
            outgoingArtist
        case .mixing:
            "\(incomingArtist) · mixing from \(outgoingTitle)"
        case .settled:
            incomingArtist
        }
    }

    private var transportRow: some View {
        PlayerTransport(isPlaying: isPlaying, micOn: isMicOn, onMic: onMicToggle, onPrevious: onPrevious,
                        onPlayPause: onPlayPause, onSkip: onSkip)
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

    private var bottomBar: some View {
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

    // MARK: - Artwork (real cover art with motif fallback)

    @ViewBuilder
    private var outgoingArtwork: some View {
        if let url = outgoingArtURL, let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.72, green: 0.45, blue: 0.42), Color(red: 0.34, green: 0.22, blue: 0.46), Color(red: 0.62, green: 0.18, blue: 0.34)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.99, green: 0.82, blue: 0.64), Color(red: 0.85, green: 0.56, blue: 0.42)],
                            center: .topLeading,
                            startRadius: 10,
                            endRadius: 90
                        )
                    )
                    .padding(54)
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
            }
        }
    }

    @ViewBuilder
    private var incomingArtwork: some View {
        if let url = incomingArtURL, let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.96, green: 0.68, blue: 0.38), Color(red: 0.82, green: 0.36, blue: 0.38)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: h * 0.68))
                        path.addQuadCurve(to: CGPoint(x: w, y: h * 0.72), control: CGPoint(x: w * 0.48, y: h * 0.46))
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h))
                        path.closeSubpath()
                    }
                    .fill(Color(red: 0.26, green: 0.12, blue: 0.20))

                    Circle()
                        .fill(Color(red: 1.0, green: 0.95, blue: 0.82))
                        .frame(width: w * 0.18, height: w * 0.18)
                        .position(x: w * 0.72, y: h * 0.28)
                }
            }
        }
    }

    private static func formatClock(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        return String(format: "%d:%02d", clamped / 60, clamped % 60)
    }
}

private struct CoverChoreography {
    var outgoingScale: CGFloat = 1.0
    var incomingScale: CGFloat = 1.0
}

/// Shared per-bar progress segments used by both `MixTransitionView` and `MiniPlayerTransitionView`.
struct MixBarSegmentsView: View {
    let barPosition: Double
    let totalBars: Int
    let beatFraction: Double

    var body: some View {
        let count = max(1, totalBars)
        let currentBarIndex = Int(floor(barPosition))
        let pulseOpacity = 0.65 + 0.35 * cos(beatFraction * .pi * 2)

        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(fillColor(for: index, current: currentBarIndex, pulse: pulseOpacity))
                    .frame(height: 3.5)
            }
        }
        .accessibilityLabel("Bar \(min(currentBarIndex + 1, count)) of \(count)")
    }

    private func fillColor(for index: Int, current: Int, pulse: Double) -> Color {
        if index < current {
            return .white
        }
        if index == current && barPosition > 0 {
            return .white.opacity(pulse)
        }
        return .white.opacity(0.28)
    }
}

#Preview("Scrub All Phases") {
    @Previewable @State var barPos: Double = 3.2
    VStack(spacing: 0) {
        MixTransitionView(
            outgoingTitle: "Saffron Skies",
            outgoingArtist: "Arjun Mehra",
            incomingTitle: "Golden Hour Bhangra",
            incomingArtist: "Kiran Dhillon",
            styleName: "Echo Out",
            barPosition: barPos,
            totalBars: 8,
            beatFraction: 0.2,
            timeRemainingSeconds: max(0, Int((8 - max(0, barPos)) * 2.5)),
            elapsedSeconds: barPos >= 0 ? 9 : 178,
            durationSeconds: 218,
            isPlaying: true,
            isMicOn: false,
            onPlayPause: {},
            onMicToggle: {},
            onSkip: {},
            volume: .constant(0.68)
        )
        HStack {
            Text("Bar \(String(format: "%.1f", barPos))")
                .font(.caption.monospacedDigit())
            Slider(value: $barPos, in: -2...9, step: 0.1)
        }
        .padding()
        .background(.black)
    }
}
