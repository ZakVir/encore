import EncoreKit
import SwiftUI

/// Mini player transition accessory (frames `iT1` → `iT2` → `iT3` → `iT4`).
struct MiniPlayerTransitionView: View {
    enum Phase: String, CaseIterable, Sendable {
        /// Normal mini player with "Up Next in 0:42" subtitle (`iT1`).
        case countdown
        /// Unfolds upward ~15 s before the mix showing next song & style (`iT2`).
        case unfolding
        /// During the mix: diagonal covers beside bar segments and time left (`iT3`).
        case mixing
        /// Folds back to normal mini player with the new song (`iT4`).
        case settled
    }

    let phase: Phase
    let outgoingTitle: String
    let incomingTitle: String
    let incomingArtist: String
    let styleName: String
    let secondsRemaining: Int
    let barPosition: Double
    let totalBars: Int
    let beatFraction: Double
    let isPlaying: Bool
    let isMicOn: Bool
    var outgoingArtURL: URL? = nil
    var incomingArtURL: URL? = nil

    let onTap: () -> Void
    let onPlayPause: () -> Void
    let onMicToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            Group {
                switch phase {
                case .countdown:
                    compactRow(
                        title: outgoingTitle,
                        subtitle: "Up Next in \(Self.formatClock(secondsRemaining))",
                        useIncomingArt: false
                    )
                case .unfolding:
                    unfoldingCard
                case .mixing:
                    mixingCard
                case .settled:
                    compactRow(
                        title: incomingTitle,
                        subtitle: incomingArtist,
                        useIncomingArt: true
                    )
                }
            }
            .contentShape(.rect)
            .onTapGesture(perform: onTap)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: phase == .mixing || phase == .unfolding ? 24 : 28))
            .animation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(duration: 0.45, bounce: 0.16), value: phase)
        }
    }

    private func compactRow(title: String, subtitle: String, useIncomingArt: Bool) -> some View {
        HStack(spacing: 12) {
            miniArtwork(incoming: useIncomingArt)
                .frame(width: 40, height: 40)
                .clipShape(.rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(action: onMicToggle) {
                Image(systemName: "mic.fill")
                    .modifier(MicBounce(trigger: isMicOn))
                    .font(.subheadline)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .tint(isMicOn ? .red : nil)
            .accessibilityLabel(isMicOn ? "Resume Music" : "Mic")

            Button(action: onPlayPause) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .font(.title3)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var unfoldingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                miniArtwork(incoming: false)
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(outgoingTitle)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(Self.formatClock(secondsRemaining)) left")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button(action: onPlayPause) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .font(.title3)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(isPlaying ? "Pause" : "Play")
            }

            Divider()

            HStack(spacing: 10) {
                miniArtwork(incoming: true)
                    .frame(width: 24, height: 24)
                    .clipShape(.rect(cornerRadius: 6))

                Text("Up Next · \(incomingTitle)")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(styleName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var mixingCard: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { _ in
            HStack(spacing: 14) {
                ZStack(alignment: .topLeading) {
                    miniArtwork(incoming: false)
                        .frame(width: 44, height: 44)
                        .clipShape(.rect(cornerRadius: 9))
                        .opacity(0.75)

                    miniArtwork(incoming: true)
                        .frame(width: 56, height: 56)
                        .clipShape(.rect(cornerRadius: 11))
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                        .offset(x: 24, y: 20)
                }
                .frame(width: 82, height: 78, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(styleName)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(Self.formatClock(secondsRemaining))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    MixBarSegmentsView(
                        barPosition: barPosition,
                        totalBars: totalBars,
                        beatFraction: beatFraction
                    )

                    VStack(alignment: .leading, spacing: 1) {
                        Text(incomingTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text("mixing from \(outgoingTitle)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private func miniArtwork(incoming: Bool) -> some View {
        let artURL = incoming ? incomingArtURL : outgoingArtURL
        if let artURL, let image = UIImage(contentsOfFile: artURL.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if incoming {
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
                        .frame(width: w * 0.2, height: w * 0.2)
                        .position(x: w * 0.72, y: h * 0.28)
                }
            }
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.72, green: 0.45, blue: 0.42), Color(red: 0.34, green: 0.22, blue: 0.46)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.99, green: 0.82, blue: 0.64), Color(red: 0.85, green: 0.56, blue: 0.42)],
                            center: .topLeading,
                            startRadius: 2,
                            endRadius: 22
                        )
                    )
                    .padding(10)
            }
        }
    }

    private static func formatClock(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        return String(format: "%d:%02d", clamped / 60, clamped % 60)
    }
}

#Preview("Mini Player Phases") {
    @Previewable @State var selectedPhase: MiniPlayerTransitionView.Phase = .mixing
    VStack(spacing: 24) {
        Picker("Phase", selection: $selectedPhase) {
            Text("iT1").tag(MiniPlayerTransitionView.Phase.countdown)
            Text("iT2").tag(MiniPlayerTransitionView.Phase.unfolding)
            Text("iT3").tag(MiniPlayerTransitionView.Phase.mixing)
            Text("iT4").tag(MiniPlayerTransitionView.Phase.settled)
        }
        .pickerStyle(.segmented)

        Spacer()

        MiniPlayerTransitionView(
            phase: selectedPhase,
            outgoingTitle: "Saffron Skies",
            incomingTitle: "Golden Hour Bhangra",
            incomingArtist: "Kiran Dhillon",
            styleName: "Echo Out",
            secondsRemaining: selectedPhase == .countdown ? 42 : (selectedPhase == .unfolding ? 15 : 14),
            barPosition: 3.2,
            totalBars: 8,
            beatFraction: 0.2,
            isPlaying: true,
            isMicOn: false,
            onTap: {},
            onPlayPause: {},
            onMicToggle: {}
        )
        .padding(.horizontal, 16)
    }
    .padding()
    .background(.black)
    .preferredColorScheme(.dark)
}
