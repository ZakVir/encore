import EncoreKit
import SwiftUI

/// Emergency Skip picker sheet (MacSkip.png): searchable list of every song in the mix,
/// followed by the timing confirmation panel showing the auto-chosen technique and countdown.
struct SkipPickerSheet: View {
    let currentTrack: Track
    let currentPosition: Double
    /// Time until a spot in the playing song, not counting sections cut out of it.
    var secondsUntil: ((Double) -> Double)?
    let tracks: [Track]
    /// Builds the plan for a target and timing. The engine supplies this so a skip out of a moment also works.
    let planFor: (String, SkipTiming) -> SkipPlan?

    let onConfirm: (SkipPlan) -> Void
    let onCancel: () -> Void

    @State private var searchQuery = ""
    @State private var selectedTrackID: String?
    @State private var selectedTiming: SkipTiming = .nextBar

    init(
        currentTrack: Track,
        currentPosition: Double,
        secondsUntil: ((Double) -> Double)? = nil,
        tracks: [Track],
        planFor: @escaping (String, SkipTiming) -> SkipPlan?,
        initialTargetID: String? = nil,
        onConfirm: @escaping (SkipPlan) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.currentTrack = currentTrack
        self.currentPosition = currentPosition
        self.secondsUntil = secondsUntil
        self.tracks = tracks
        self.planFor = planFor
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _selectedTrackID = State(initialValue: initialTargetID ?? tracks.first(where: { $0.id != currentTrack.id })?.id)
    }

    private var filteredTracks: [Track] {
        let candidates = tracks.filter { $0.id != currentTrack.id }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return candidates }
        return candidates.filter {
            $0.title.localizedStandardContains(query) || $0.artist.localizedStandardContains(query)
        }
    }

    private var selectedTrack: Track? {
        filteredTracks.first { $0.id == selectedTrackID } ?? tracks.first { $0.id == selectedTrackID }
    }

    private func plan(for track: Track, timing: SkipTiming) -> SkipPlan? {
        planFor(track.id, timing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Skip To…")
                .font(.title2.bold())

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search \(tracks.count) songs", text: $searchQuery)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))

            List(filteredTracks, selection: $selectedTrackID) { track in
                let previewPlan = plan(for: track, timing: selectedTiming)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.body.weight(.medium))
                        Text("\(track.artist) · \(Int(track.bpm.rounded())) BPM · \(track.camelot)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let previewPlan {
                        Text(Self.techniqueSummary(previewPlan))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
                .tag(track.id)
            }
            .listStyle(.inset)
            .frame(minHeight: 170, maxHeight: 220)
            .clipShape(.rect(cornerRadius: 10))

            if let target = selectedTrack {
                timingPanel(for: target)

                Text("Afterwards the mix carries on from \(target.title) in the planned order.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)

                Button("Skip") {
                    if let target = selectedTrack, let chosenPlan = plan(for: target, timing: selectedTiming) {
                        onConfirm(chosenPlan)
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(.pink)
                .keyboardShortcut(.defaultAction)
                .disabled(selectedTrack.flatMap { plan(for: $0, timing: selectedTiming) } == nil)
            }
        }
        .padding(24)
        .frame(width: 540)
    }

    private func timingPanel(for target: Track) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach([SkipTiming.nextBar, .nextBeat, .phraseEnd], id: \.self) { timing in
                let timingPlan = plan(for: target, timing: timing)
                Button {
                    selectedTiming = timing
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: selectedTiming == timing ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(selectedTiming == timing ? Color.accentColor : Color.secondary)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(Self.timingTitle(timing))
                                    .font(.body.weight(.semibold))
                                if let timingPlan {
                                    Text("· \(Self.timingDetail(timingPlan, timing: timing, seconds: secondsUntil?(timingPlan.startTime) ?? max(0, timingPlan.startTime - currentPosition)))")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Spacer()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.timingTitle(timing))
            }
        }
        .padding(.vertical, 4)
    }

    /// Sentence-case titles, as in the MacSkip reference.
    private static func timingTitle(_ timing: SkipTiming) -> String {
        switch timing {
        case .nextBar: "On the next bar"
        case .nextBeat: "Right now"
        case .phraseEnd: "At the end of this phrase"
        }
    }

    private static func techniqueSummary(_ plan: SkipPlan) -> String {
        let bars = Int(plan.lengthBars.rounded())
        if bars <= 0 {
            return plan.technique.displayName
        }
        return "\(plan.technique.displayName) · \(bars) \(bars == 1 ? "bar" : "bars")"
    }

    private static func timingDetail(_ plan: SkipPlan, timing: SkipTiming, seconds: Double) -> String {
        let delta = max(0, Int(seconds.rounded()))
        let countdown = String(format: "%d:%02d", delta / 60, delta % 60)
        switch timing {
        case .nextBar:
            return "\(techniqueSummary(plan)) · lands on \(plan.landing.label.lowercased())"
        case .nextBeat:
            return "\(plan.technique.displayName) on the next beat"
        case .phraseEnd:
            return "\(techniqueSummary(plan)) · smoothest · in \(countdown)"
        }
    }
}

#Preview {
    let grid124 = Beatgrid.steady(bpm: 124, duration: 223)
    let grid126 = Beatgrid.steady(bpm: 126, duration: 229)
    let phrases = [
        Phrase(startBar: 1, bars: 8, label: .intro),
        Phrase(startBar: 9, bars: 8, label: .verse),
        Phrase(startBar: 17, bars: 8, label: .chorus),
        Phrase(startBar: 25, bars: 8, label: .outro)
    ]
    let current = Track(
        id: "saffron-skies",
        title: "Saffron Skies",
        artist: "Arjun Mehra",
        duration: 223,
        bpm: 124,
        key: "A minor",
        camelot: "8A",
        energy: 6,
        genre: "Bollywood",
        file: "tracks/saffron-skies.flac",
        beatgrid: grid124,
        phrases: phrases,
        entryCues: [EntryCue(rank: 1, bar: 1, time: 0, label: "Vocal-free intro", vocalFree: true)]
    )
    let dhol = Track(
        id: "dhol-diaries",
        title: "Dhol Diaries",
        artist: "Sukh Brar",
        duration: 282,
        bpm: 102,
        key: "A minor",
        camelot: "8A",
        energy: 8,
        genre: "Bhangra",
        file: "tracks/dhol-diaries.flac",
        beatgrid: Beatgrid.steady(bpm: 102, duration: 282),
        phrases: phrases,
        entryCues: [EntryCue(rank: 1, bar: 1, time: 0, label: "Vocal-free intro", vocalFree: true)]
    )
    let punjab = Track(
        id: "punjab-nights",
        title: "Punjab Nights",
        artist: "Harleen Gill",
        duration: 263,
        bpm: 126,
        key: "E minor",
        camelot: "9A",
        energy: 9,
        genre: "Bhangra",
        file: "tracks/punjab-nights.flac",
        beatgrid: grid126,
        phrases: phrases,
        entryCues: [EntryCue(rank: 1, bar: 1, time: 0, label: "Intro", vocalFree: true)]
    )

    SkipPickerSheet(
        currentTrack: current,
        currentPosition: 22,
        tracks: [current, dhol, punjab],
        planFor: { id, timing in
            guard let target = [dhol, punjab].first(where: { $0.id == id }) else { return nil }
            return try? SkipPlanner().plan(from: current, at: 22, to: target, timing: timing)
        },
        onConfirm: { _ in },
        onCancel: {}
    )
}
