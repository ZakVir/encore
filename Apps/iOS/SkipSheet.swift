import EncoreKit
import SwiftUI

struct SkipSheet: View {
    let target: Track
    let current: Track
    let plans: [SkipTiming: SkipPlan]
    let secondsUntil: [SkipTiming: Double]
    var targetArtURL: URL? = nil
    let onSkip: (SkipTiming) -> Void
    let onCancel: () -> Void

    private static let timingOrder: [SkipTiming] = [.nextBar, .nextBeat, .phraseEnd]

    @State private var selectedTiming: SkipTiming = .nextBar
    @State private var skipTriggered = false

    var body: some View {
        VStack(spacing: 0) {
            targetHeader
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 4)

            List {
                Section {
                    ForEach(Self.timingOrder, id: \.self) { timing in
                        timingRow(for: timing)
                    }
                } footer: {
                    Text("Afterwards the mix carries on from \(target.title) in the planned order.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.top, 4, for: .scrollContent)
            .scrollContentBackground(.hidden)

            bottomActions
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Emergency Skip to \(target.title)")
    }

    private var targetHeader: some View {
        HStack(spacing: 14) {
            Group {
                if let targetArtURL, let image = UIImage(contentsOfFile: targetArtURL.path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [.orange, .pink, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: "music.note")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityLabel("Album Artwork for \(target.title)")

            VStack(alignment: .leading, spacing: 2) {
                Text("Skip To")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(target.title)
                    .font(.title3.bold())
                    .lineLimit(1)
                Text(headerSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
    }

    private var headerSubtitle: String {
        var parts = [target.artist, "\(Int(target.bpm.rounded())) BPM"]
        if let label = plans[selectedTiming]?.landing.label, !label.isEmpty {
            parts.append(label == "Planned start" ? "starts where planned" : "enters at the \(label)")
        }
        return parts.joined(separator: " · ")
    }

    private func timingRow(for timing: SkipTiming) -> some View {
        let isSelected = selectedTiming == timing
        return Button {
            selectedTiming = timing
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title(for: timing))
                        .font(.body)
                        .foregroundStyle(.primary)
                    Text(detailText(for: timing))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Selected")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// Sentence case, as the reference shows ("On the next bar").
    private static func title(for timing: SkipTiming) -> String {
        switch timing {
        case .nextBeat: "Right now"
        case .nextBar: "On the next bar"
        case .phraseEnd: "At the end of this phrase"
        }
    }

    /// Used when no plan was passed in (e.g. a moment is playing and nothing can be planned from it).
    private static func fallbackSubtitle(for timing: SkipTiming) -> String {
        switch timing {
        case .nextBeat: "Cuts in on the next beat"
        case .nextBar: "Blends in on the next bar"
        case .phraseEnd: "Waits for the phrase to finish"
        }
    }

    private func detailText(for timing: SkipTiming) -> String {
        var parts: [String] = []
        if let plan = plans[timing] {
            parts.append(plan.technique.displayName)
            let bars = Int(plan.lengthBars.rounded())
            if bars > 0 {
                parts.append(bars == 1 ? "1 bar" : "\(bars) bars")
            }
        }
        if let seconds = secondsUntil[timing], seconds >= 1 {
            parts.append("in \(Self.formatCountdown(seconds))")
        } else if let reason = plans[timing]?.reason, parts.isEmpty {
            parts.append(reason)
        }
        return parts.isEmpty ? Self.fallbackSubtitle(for: timing) : parts.joined(separator: " · ")
    }

    private var bottomActions: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button(role: .cancel) {
                    onCancel()
                } label: {
                    Text("Cancel")
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .tint(.primary)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .containerRelativeFrame(.horizontal) { width, _ in (width - 10) / 3 }

                Button {
                    skipTriggered.toggle()
                    onSkip(selectedTiming)
                } label: {
                    Text("Skip")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .sensoryFeedback(.success, trigger: skipTriggered)
            }
        }
    }

    private static func formatCountdown(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

#Preview {
    let current = Track(
        id: "t-saffron",
        title: "Saffron Skies",
        artist: "Arjun Mehra",
        duration: 223,
        bpm: 124,
        key: "A minor",
        camelot: "8A",
        energy: 8,
        genre: "Bollywood",
        file: "audio/saffron.m4a",
        beatgrid: .steady(bpm: 124, duration: 223),
        entryCues: [EntryCue(rank: 1, bar: 1, time: 0, label: "intro", vocalFree: true)]
    )
    let target = Track(
        id: "t-dhol",
        title: "Dhol Diaries",
        artist: "Sukh Brar",
        duration: 282,
        bpm: 102,
        key: "A minor",
        camelot: "8A",
        energy: 9,
        genre: "Bhangra",
        file: "audio/dhol.m4a",
        beatgrid: .steady(bpm: 102, duration: 282),
        entryCues: [EntryCue(rank: 1, bar: 9, time: 18.8, label: "hook", vocalFree: true)]
    )
    let planner = SkipPlanner()
    let position = 67.0
    let plans: [SkipTiming: SkipPlan] = Dictionary(uniqueKeysWithValues: SkipTiming.allCases.compactMap { timing in
        guard let plan = try? planner.plan(from: current, at: position, to: target, timing: timing) else { return nil }
        return (timing, plan)
    })
    let secondsUntil: [SkipTiming: Double] = [
        .nextBeat: 0.4,
        .nextBar: 1.8,
        .phraseEnd: 9.0
    ]

    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SkipSheet(
                target: target,
                current: current,
                plans: plans,
                secondsUntil: secondsUntil,
                onSkip: { _ in },
                onCancel: {}
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .preferredColorScheme(.dark)
}
