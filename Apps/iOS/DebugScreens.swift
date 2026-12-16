import SwiftUI

/// Renders individual M6 transition frames with fixed demo data when launched with `-screen <name>`.
struct DebugScreens: View {
    let name: String

    static var requestedScreen: String? {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "-screen"), idx + 1 < args.count else { return nil }
        let value = args[idx + 1]
        let supported: Set<String> = ["iNP2", "iNP3", "iNP4", "iT1", "iT2", "iT3", "iT4"]
        return supported.contains(value) ? value : nil
    }

    var body: some View {
        switch name {
        case "iNP2":
            MixTransitionView(
                outgoingTitle: "Saffron Skies",
                outgoingArtist: "Arjun Mehra",
                incomingTitle: "Golden Hour Bhangra",
                incomingArtist: "Kiran Dhillon",
                styleName: "Echo Out",
                barPosition: -0.4,
                totalBars: 8,
                beatFraction: 0.0,
                timeRemainingSeconds: 24,
                elapsedSeconds: 178,
                durationSeconds: 223,
                isPlaying: true,
                isMicOn: false,
                onPlayPause: {},
                onMicToggle: {},
                onSkip: {},
                volume: .constant(0.68)
            )
        case "iNP3":
            MixTransitionView(
                outgoingTitle: "Saffron Skies",
                outgoingArtist: "Arjun Mehra",
                incomingTitle: "Golden Hour Bhangra",
                incomingArtist: "Kiran Dhillon",
                styleName: "Echo Out",
                barPosition: 3.1,
                totalBars: 8,
                beatFraction: 0.15,
                timeRemainingSeconds: 14,
                elapsedSeconds: 9,
                durationSeconds: 218,
                isPlaying: true,
                isMicOn: false,
                onPlayPause: {},
                onMicToggle: {},
                onSkip: {},
                volume: .constant(0.68)
            )
        case "iNP4":
            MixTransitionView(
                outgoingTitle: "Saffron Skies",
                outgoingArtist: "Arjun Mehra",
                incomingTitle: "Golden Hour Bhangra",
                incomingArtist: "Kiran Dhillon",
                styleName: "Echo Out",
                barPosition: 8.5,
                totalBars: 8,
                beatFraction: 0.0,
                timeRemainingSeconds: 0,
                elapsedSeconds: 24,
                durationSeconds: 218,
                isPlaying: true,
                isMicOn: false,
                onPlayPause: {},
                onMicToggle: {},
                onSkip: {},
                volume: .constant(0.68)
            )
        case "iT1":
            miniPlayerHost(phase: .countdown, secondsRemaining: 42, barPosition: 0)
        case "iT2":
            miniPlayerHost(phase: .unfolding, secondsRemaining: 15, barPosition: 0)
        case "iT3":
            miniPlayerHost(phase: .mixing, secondsRemaining: 14, barPosition: 3.1)
        case "iT4":
            miniPlayerHost(phase: .settled, secondsRemaining: 0, barPosition: 8.0)
        default:
            EmptyView()
        }
    }

    private func miniPlayerHost(phase: MiniPlayerTransitionView.Phase, secondsRemaining: Int, barPosition: Double) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Home")
                        .font(.largeTitle.bold())
                    Spacer()
                    Image(systemName: "plus")
                        .frame(width: 36, height: 36)
                        .glassEffect(.regular, in: .circle)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                RoundedRectangle(cornerRadius: 22)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.42, green: 0.2, blue: 0.48), Color(red: 0.72, green: 0.22, blue: 0.38)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 170)
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("TONIGHT").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                            Text("Cousin's Party").font(.title.bold())
                            Text("Sat, Dec 20 · 4 hr 2 min").font(.body).foregroundStyle(.white.opacity(0.8))
                        }
                        .padding(18)
                    }
                    .padding(.horizontal, 20)

                Spacer()
            }
            .foregroundStyle(.white)

            MiniPlayerTransitionView(
                phase: phase,
                outgoingTitle: "Saffron Skies",
                incomingTitle: "Golden Hour Bhangra",
                incomingArtist: "Kiran Dhillon",
                styleName: "Echo Out",
                secondsRemaining: secondsRemaining,
                barPosition: barPosition,
                totalBars: 8,
                beatFraction: 0.15,
                isPlaying: true,
                isMicOn: false,
                onTap: {},
                onPlayPause: {},
                onMicToggle: {}
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .preferredColorScheme(.dark)
    }
}
