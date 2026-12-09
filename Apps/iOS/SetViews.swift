import EncoreKit
import SwiftUI

/// Where a set is in the night.
enum SetStatus: Equatable {
    case playing, starting, upNext, done, later

    var label: String? {
        switch self {
        case .playing: "Playing"
        case .starting: "Starting"
        case .upNext: "Up Next"
        case .done: "Done"
        case .later: nil
        }
    }
}

/// Press state for a content card: a small dip, no big scale (the glyph style's 0.88 is too much for a card).
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardPressBody(configuration: configuration)
    }
}

private struct CardPressBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

// MARK: - Home: the Sets shelf

/// "Sets" shelf on Home (events with more than one set): a card per set. Tap one to go to it.
struct SetsShelf: View {
    @Environment(PhoneModel.self) private var model
    @State private var target: SetSummary?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Sets")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(model.sets) { set in
                        Button { tapped(set) } label: {
                            SetCard(set: set, artURL: model.setArtURL(for: set.id), status: model.setStatus(for: set.id))
                        }
                        .buttonStyle(CardPressStyle())
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 16, for: .scrollContent)
        }
        .confirmationDialog(
            target.map { "Go to \($0.name)" } ?? "Go to Set",
            isPresented: Binding { target != nil } set: { if !$0 { target = nil } },
            titleVisibility: .visible,
            presenting: target
        ) { set in
            if model.holdingForSetID == set.id {
                Button("Start \(set.name)") { go(to: set, timing: .nextBar) }
            } else {
                ForEach(MixSet.Entry.Timing.allCases, id: \.self) { timing in
                    Button(timing.displayName) { go(to: set, timing: timing.skipTiming) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { set in
            Text(model.holdingForSetID == set.id ? "The music is waiting for you." : "\(set.kindName) · \(set.startDescription)")
        }
    }

    private func tapped(_ set: SetSummary) {
        // The set that's playing just opens Now Playing; anything else asks when to go.
        if model.setStatus(for: set.id) == .playing { model.requestNowPlaying() } else { target = set }
    }

    private func go(to set: SetSummary, timing: SkipTiming) {
        let wasPlaying = model.isPlaying
        model.goToSet(set.id, timing: timing)
        if !wasPlaying { model.requestNowPlaying() }
    }
}

/// One set on the shelf: art is content (not glass), with a status badge.
struct SetCard: View {
    let set: SetSummary
    let artURL: URL?
    let status: SetStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtImage(url: artURL)
                .frame(width: 140, height: 140)
                .clipShape(.rect(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    if let label = status.label {
                        Text(label)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(status == .playing || status == .starting ? Color.pink : Color.black.opacity(0.6), in: .capsule)
                            .padding(8)
                    }
                }
                .opacity(status == .done ? 0.6 : 1)
            Text(set.name).font(.body).lineLimit(1)
            Text("\(set.kindName) · \(set.startDescription)")
                .font(.subheadline).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
        .frame(width: 140, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(set.name), \(set.kindName), \(set.startDescription)\(status.label.map { ", \($0)" } ?? "")")
        .accessibilityHint(status == .playing ? "Opens Now Playing" : "Choose when to go to this set")
    }
}

// MARK: - Now Playing: the Sets menu

/// A set in the Sets menu.
struct SetMenuOption: Identifiable, Equatable {
    let id: String
    let name: String
    /// The set that's playing.
    let isCurrent: Bool
    /// A set-end hold is waiting to start this set.
    let isHolding: Bool
}

/// The Sets button on Now Playing: a native glass Menu. "Go to <set>" opens a submenu of timings;
/// the held set is a single "Start <set>". "Cancel Set Change" shows while one is pending.
struct SetsMenu: View {
    let options: [SetMenuOption]
    let onGoToSet: (String, SkipTiming) -> Void
    /// Non-nil while a set change is pending or scheduled.
    var onCancelSetChange: (() -> Void)? = nil

    var body: some View {
        Menu {
            ForEach(options) { option in
                if option.isHolding {
                    Button("Start \(option.name)", systemImage: "play.fill") { onGoToSet(option.id, .nextBar) }
                } else if option.isCurrent {
                    Button(option.name, systemImage: "checkmark") {}
                        .disabled(true)
                } else {
                    Menu {
                        ForEach(MixSet.Entry.Timing.allCases, id: \.self) { timing in
                            Button(timing.displayName) { onGoToSet(option.id, timing.skipTiming) }
                        }
                    } label: {
                        Label("Go to \(option.name)", systemImage: "arrow.right")
                    }
                }
            }
            if let onCancelSetChange {
                Divider()
                Button("Cancel Set Change", systemImage: "xmark.circle", role: .destructive, action: onCancelSetChange)
            }
        } label: {
            Image(systemName: "rectangle.stack")
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Sets")
        .accessibilityHint("Go to another set")
    }
}
