import EncoreKit
import SwiftUI

struct MomentRowItem: Identifiable, Sendable {
    var id: String { moment.id }
    let moment: Moment
    let scheduledTime: String
    let subtitle: String
    let isDone: Bool
    let isWaitingAtHold: Bool
}

struct MomentsListView: View {
    let upNext: MomentRowItem?
    let laterTonight: [MomentRowItem]
    let onStartMoment: (Moment) -> Void
    let onSelectMoment: (Moment) -> Void

    var body: some View {
        NavigationStack {
            List {
                if let upNext {
                    Section {
                        upNextCard(for: upNext)
                    }
                }

                if !laterTonight.isEmpty {
                    Section("Later Tonight") {
                        ForEach(laterTonight) { item in
                            Button {
                                onSelectMoment(item.moment)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.moment.name)
                                            .font(.body)
                                            .foregroundStyle(.primary)
                                        Text(item.subtitle)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 8)
                                    if item.isDone {
                                        Text("Done")
                                            .font(.subheadline)
                                            .foregroundStyle(.green)
                                    } else {
                                        Text(item.scheduledTime)
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Moments")
            .scrollContentBackground(.hidden)
            .background(Color.black)
        }
        .environment(\.colorScheme, .dark)
    }

    private func upNextCard(for item: MomentRowItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if item.isWaitingAtHold {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 24, height: 24)
                        .overlay {
                            Image(systemName: "mic.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .accessibilityHidden(true)
                        }
                    Text("Hold Point · Waiting")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.red)
                }
            } else {
                Text("Up Next · \(item.scheduledTime)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tint)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.moment.name)
                    .font(.title2.bold())
                    .foregroundStyle(.primary)
                Text(item.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if !item.moment.cueSheet.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(item.moment.cueSheet.enumerated()), id: \.offset) { _, cue in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(Self.formatCueTime(cue.time))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 42, alignment: .leading)
                            Text(cue.text)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                        }
                    }
                }
                .padding(.top, 2)
            }

            if item.moment.holdBefore {
                Divider()
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "mic")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(
                        item.isWaitingAtHold
                            ? "Music faded out as planned · talk, then tap Start."
                            : "Hold point: the music fades out before it and waits. Tap the Mic button to start it."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }

            if item.isWaitingAtHold {
                Button {
                    onStartMoment(item.moment)
                } label: {
                    Label("Start \(item.moment.name)", systemImage: "mic.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(.red)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
        .onTapGesture { onSelectMoment(item.moment) }
        .accessibilityAddTraits(.isButton)
    }

    private static func formatCueTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

#Preview("Moments") {
    let medley = Moment(
        id: "m-family",
        name: "Family Dance Medley",
        kind: .performance,
        blockID: "b-family",
        holdBefore: true,
        audio: [MomentAudio(file: "segments/m-family.flac", inTime: 0, outTime: 400)],
        cueSheet: [
            CueSheetLine(time: 0, text: "Two-second pause"),
            CueSheetLine(time: 2, text: "Kids open"),
            CueSheetLine(time: 108, text: "Aunties' verse"),
            CueSheetLine(time: 250, text: "Everyone, finale")
        ]
    )
    let garba = Moment(id: "m-garba", name: "Garba Set", kind: .groupDance, blockID: "b-garba", audio: [])
    let cake = Moment(id: "m-cake", name: "Cake Cutting", kind: .slowSong, blockID: "b-cake", audio: [])
    let entrance = Moment(id: "m-entrance", name: "Couple's Entrance", kind: .entrance, blockID: "b-entrance", audio: [])

    MomentsListView(
        upNext: MomentRowItem(
            moment: medley,
            scheduledTime: "8:15 PM",
            subtitle: "4 songs · 6 min 40 sec · plays exactly as cut",
            isDone: false,
            isWaitingAtHold: false
        ),
        laterTonight: [
            MomentRowItem(moment: garba, scheduledTime: "9:00 PM", subtitle: "24 min · builds 118 → 138 BPM", isDone: false, isWaitingAtHold: false),
            MomentRowItem(moment: cake, scheduledTime: "9:30 PM", subtitle: "Slow song, full length", isDone: false, isWaitingAtHold: false),
            MomentRowItem(moment: entrance, scheduledTime: "7:00 PM", subtitle: "Played · started on the hook", isDone: true, isWaitingAtHold: false)
        ],
        onStartMoment: { _ in },
        onSelectMoment: { _ in }
    )
}

#Preview("Hold Point Waiting") {
    let medley = Moment(
        id: "m-family",
        name: "Family Dance Medley",
        kind: .performance,
        blockID: "b-family",
        holdBefore: true,
        audio: [MomentAudio(file: "segments/m-family.flac", inTime: 0, outTime: 400)],
        cueSheet: [
            CueSheetLine(time: 0, text: "Two-second pause"),
            CueSheetLine(time: 2, text: "Kids open"),
            CueSheetLine(time: 108, text: "Aunties' verse"),
            CueSheetLine(time: 250, text: "Everyone, finale")
        ]
    )

    MomentsListView(
        upNext: MomentRowItem(
            moment: medley,
            scheduledTime: "8:15 PM",
            subtitle: "Performance · plays exactly as cut",
            isDone: false,
            isWaitingAtHold: true
        ),
        laterTonight: [],
        onStartMoment: { _ in },
        onSelectMoment: { _ in }
    )
}
