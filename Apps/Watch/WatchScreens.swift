import SwiftUI
import WatchKit

// MARK: - Root

struct WatchRootView: View {
    @State private var store = WatchStore.shared
    @Environment(\.isLuminanceReduced) private var alwaysOn
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.periodic(from: .now, by: alwaysOn ? 60 : 0.5)) { context in
            let date = context.date
            ZStack {
                if let state = store.state {
                    screen(for: state, at: date)
                        .opacity(store.showsConnect(at: date) ? 0.25 : 1)
                        .allowsHitTesting(!store.showsConnect(at: date))
                }
                if store.showsConnect(at: date) {
                    ConnectScreen { store.refresh() }
                }
            }
        }
        .onAppear { store.refresh(); store.handlePendingMic() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.handlePendingMic() }
        }
    }

    @ViewBuilder
    private func screen(for state: WatchState, at date: Date) -> some View {
        if alwaysOn {
            AlwaysOnScreen(state: state, date: date)
        } else if let hold = state.holdName {
            HoldScreen(name: hold, art: state.holdArt) { store.send(.startHold) }
        } else if state.micOn {
            MicScreen(since: state.micSince, date: date) { store.send(.mic(on: false)) }
        } else {
            NowPlayingScreen(state: state, date: date)
        }
    }
}

// MARK: - Now Playing / Mixing (wNowPlaying, wMixing)

struct NowPlayingScreen: View {
    let state: WatchState
    let date: Date
    @State private var store = WatchStore.shared
    @State private var showQueue = false
    @State private var showSets = false
    @State private var crown = 0.68
    @State private var volumeShownUntil = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var mixing: Double? { state.transitionProgress(at: date) }

    var body: some View {
        NavigationStack {
            ZStack {
                WatchWash(tint: CoverTint.color(for: (mixing != nil ? state.transition?.next?.art : nil) ?? state.now?.art))
                VStack(spacing: 6) {
                    if let mixing, let t = state.transition {
                        MixingTop(state: state, transition: t, progress: mixing, reduceMotion: reduceMotion)
                    } else {
                        playingTop
                    }
                    Spacer(minLength: 4)
                    controls
                    bottomRow
                }
                .padding(.horizontal, 4)
                if date < volumeShownUntil { volumeBadge }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(mixing != nil ? "Mixing" : "Now Playing")
                        .font(.headline).foregroundStyle(Color.encorePink)
                }
            }
            .sheet(isPresented: $showQueue) { QueueScreen(state: state) }
            .sheet(isPresented: $showSets) { SetsScreen(state: state) }
        }
        .focusable()
        .digitalCrownRotation($crown, from: 0, through: 1, by: 0.05, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: crown) { _, value in
            volumeShownUntil = .now.addingTimeInterval(1.5)
            store.send(.setVolume(value))
        }
        .onAppear { crown = state.volume }
    }

    private var playingTop: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                WatchCover(data: state.now?.art, size: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.now?.title ?? "Nothing playing").font(.headline).lineLimit(1)
                    Text(state.now?.artist ?? state.partyName ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            ProgressView(value: state.progress(at: date))
                .progressViewStyle(.linear).tint(.white)
            HStack {
                Text(state.elapsed(at: date).watchClock).foregroundStyle(.secondary)
                Spacer()
                if let line = transitionLine { Text(line).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.7) }
                Spacer()
                Text("-" + max(0, state.duration - state.elapsed(at: date)).watchClock).foregroundStyle(.secondary)
            }
            .font(.caption2.monospacedDigit())
        }
    }

    private var transitionLine: String? {
        if let p = state.pending {
            let left = p.at.map { " in " + $0.timeIntervalSince(date).watchClock } ?? ""
            return (p.kind == .set ? "Going to " : "Skip to ") + p.name + left
        }
        guard let t = state.transition, let s = state.secondsUntilTransition(at: date) else { return nil }
        return "\(t.technique) in \(s.watchClock)"
    }

    private var controls: some View {
        HStack(spacing: 6) {
            GlassCircleButton(systemImage: "mic.fill", size: 40, label: "Mic") { store.send(.mic(on: true)) }
                .handGestureShortcut(.primaryAction)
            GlassCircleButton(systemImage: state.isPlaying ? "pause.fill" : "play.fill", size: 50,
                              label: state.isPlaying ? "Pause" : "Play") {
                store.send(state.isPlaying ? .pause : .play)
            }
            GlassCircleButton(systemImage: "forward.fill", size: 40, tint: .encorePink, label: "Skip, opens Up Next") { showQueue = true }
        }
    }

    private var bottomRow: some View {
        HStack {
            Button { showQueue = true } label: { Image(systemName: "ellipsis") }
                .buttonStyle(.plain).accessibilityLabel("Up Next")
            Spacer()
            Label(state.macMissing ? "Mac not connected" : state.route, systemImage: "iphone")
                .font(.caption2).foregroundStyle(state.macMissing ? Color.orange : .secondary).lineLimit(1)
            Spacer()
            Button { showSets = true } label: { Image(systemName: "square.3.layers.3d") }
                .buttonStyle(.plain).accessibilityLabel("Sets")
                .opacity(state.sets.count > 1 ? 1 : 0.3).disabled(state.sets.count < 2)
        }
        .font(.body)
        .overlay(alignment: .top) {
            if let problem = store.problem {
                Text(problem).font(.caption2).foregroundStyle(.orange).offset(y: -16)
            }
        }
    }

    private var volumeBadge: some View {
        VStack {
            Label("\(Int((crown * 100).rounded()))%", systemImage: crown == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .glassEffect(.regular, in: .capsule)
            Spacer()
        }
        .padding(.top, 2)
        .accessibilityLabel("Volume \(Int((crown * 100).rounded())) percent")
    }
}

/// During a mix: the two covers on a diagonal, a glass card with the technique, time left and bars.
struct MixingTop: View {
    let state: WatchState
    let transition: WatchState.Transition
    let progress: Double
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                WatchCover(data: state.now?.art, size: 46, corner: 10)
                    .opacity(reduceMotion ? 1 - progress : 1 - progress * 0.5)
                WatchCover(data: transition.next?.art, size: 56, corner: 12)
                    .offset(x: reduceMotion ? 0 : 38 - progress * 6, y: reduceMotion ? 0 : 20 - progress * 4)
                    .opacity(reduceMotion ? progress : 1)
                    .shadow(radius: 6)
                card.offset(x: 90, y: 10)
            }
            .frame(height: 82, alignment: .topLeading)
            (Text("into ").foregroundStyle(.secondary) + Text(transition.next?.title ?? "next song").fontWeight(.semibold))
                .font(.subheadline).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(transition.technique), \(Int(left)) seconds left, into \(transition.next?.title ?? "the next song")")
    }

    private var left: Double { max(0, (1 - progress) * transition.length) }

    private var card: some View {
        let bars = max(1, min(transition.lengthBars, 16))
        let done = progress * Double(bars)
        return VStack(alignment: .leading, spacing: 2) {
            Text(transition.technique).font(.footnote.weight(.semibold)).lineLimit(1)
            Text("\(left.watchClock) left").font(.caption2).foregroundStyle(.secondary)
            HStack(spacing: 2) {
                ForEach(0..<bars, id: \.self) { i in
                    Capsule()
                        .fill(Double(i) < done.rounded(.down) ? Color.white : Double(i) < done ? Color.white.opacity(0.6) : Color.white.opacity(0.22))
                        .frame(width: 7, height: 5)
                        .phaseAnimator([1.0, 0.45]) { view, phase in
                            view.opacity(Int(done) == i ? phase : 1)
                        } animation: { _ in .easeInOut(duration: 0.4) }
                }
            }
        }
        .padding(7)
        .frame(width: 96, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 12))
    }
}

// MARK: - Mic on (wMic)

struct MicScreen: View {
    let since: Date?
    let date: Date
    let onResume: () -> Void

    var body: some View {
        ZStack {
            ZStack {
                Color.black
                RadialGradient(colors: [Color.micRed.opacity(0.45), .clear], center: .init(x: 0.5, y: 0.3), startRadius: 0, endRadius: 170)
            }.ignoresSafeArea()
            VStack(spacing: 6) {
                WatchHeader(title: "Encore")
                ZStack {
                    Circle().fill(Color.micRed.opacity(0.25)).frame(width: 74, height: 74)
                    Circle().fill(Color.micRed).frame(width: 60, height: 60)
                    Image(systemName: "mic.fill").font(.title2.weight(.semibold))
                }
                .accessibilityHidden(true)
                Text("Mic on").font(.title3.weight(.bold))
                Text("Music paused · \(date.timeIntervalSince(since ?? date).watchClock)")
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                Spacer(minLength: 2)
                WatchPillButton(title: "Resume Music", color: .micRed, action: onResume)
                    .handGestureShortcut(.primaryAction)
                Text("or double tap").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Hold point (wHold)

struct HoldScreen: View {
    let name: String
    let art: Data?
    let onStart: () -> Void

    var body: some View {
        ZStack {
            WatchWash(tint: Color(red: 0.2, green: 0.25, blue: 0.6))
            VStack(alignment: .leading, spacing: 8) {
                WatchHeader(title: "Hold Point")
                HStack(alignment: .top, spacing: 8) {
                    WatchCover(data: art, size: 44)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Up next").font(.footnote).foregroundStyle(.secondary)
                        Text(name).font(.headline).lineLimit(2)
                    }
                }
                Text("Music faded out as planned. Talk, then start it.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                WatchPillButton(title: "Start \(Self.short(name))", systemImage: "play.fill", action: onStart)
                    .handGestureShortcut(.primaryAction)
                Text("or double tap").font(.caption2).foregroundStyle(.tertiary).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 4)
        }
    }

    /// "Family Dance Medley" → "Medley" on the button when it's long.
    static func short(_ name: String) -> String {
        name.count <= 12 ? name : (name.split(separator: " ").last.map(String.init) ?? name)
    }
}

// MARK: - Always On

struct AlwaysOnScreen: View {
    let state: WatchState
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.micOn ? "Mic on" : "Encore").font(.headline).foregroundStyle(state.micOn ? Color.micRed : Color.encorePink.opacity(0.7))
            Text(state.now?.title ?? "—").font(.title3.weight(.semibold)).lineLimit(1)
            if let t = state.transition, let s = state.secondsUntilTransition(at: date) {
                Text("\(t.technique) in ~\(Int((s / 60).rounded(.up))) min").font(.footnote).foregroundStyle(.secondary)
            }
            if let hold = state.holdName { Text("Waiting: \(hold)").font(.footnote).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 6)
    }
}

// MARK: - Sets (wSets, wGoToSet)

struct SetsScreen: View {
    let state: WatchState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(state.sets) { set in
                    NavigationLink {
                        GoToSetScreen(set: set, state: state) { dismiss() }
                    } label: {
                        SetRowView(set: set, art: set.id == state.currentSetID ? state.now?.art : nil)
                    }
                    .disabled(set.status == .playing)
                }
            }
            .navigationTitle { Text("Tonight").foregroundStyle(Color.encorePink) }
        }
    }
}

struct SetRowView: View {
    let set: WatchState.SetRow
    let art: Data?

    var body: some View {
        HStack(spacing: 8) {
            WatchCover(data: art, size: 34, corner: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(set.name).font(.headline).lineLimit(1)
                Text(set.status == .later ? "Tap to start" : set.rule).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 2)
            status
        }
        .opacity(set.status == .done ? 0.5 : 1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var status: some View {
        switch set.status {
        case .done: Text("Done").font(.caption2).foregroundStyle(.secondary)
        case .playing:
            HStack(spacing: 3) { Circle().fill(Color.encorePink).frame(width: 5); Text("Playing") }
                .font(.caption2.weight(.semibold)).foregroundStyle(Color.encorePink)
        case .starting: Text("Starting").font(.caption2).foregroundStyle(Color.encorePink)
        case .upNext: Text("Up next").font(.caption2).foregroundStyle(.secondary)
        case .later: EmptyView()
        }
    }
}

struct GoToSetScreen: View {
    let set: WatchState.SetRow
    let state: WatchState
    let onDone: () -> Void
    @State private var timing: WatchCommand.Timing = .nextBar
    @State private var store = WatchStore.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if let pending = store.state?.pending, pending.kind == .set {
                    PendingCountdown(pending: pending) { store.send(.cancelSetChange) }
                } else {
                    TimingChoices(timing: $timing)
                    WatchPillButton(title: "Go to \(set.name)") {
                        store.send(.goToSet(id: set.id, timing: timing))
                    }
                    .handGestureShortcut(.primaryAction)
                    .padding(.top, 4)
                }
            }
        }
        .navigationTitle { Text(set.name).foregroundStyle(Color.encorePink) }
    }
}

/// Next bar / End of phrase / Now, each with what it means.
struct TimingChoices: View {
    @Binding var timing: WatchCommand.Timing

    var body: some View {
        VStack(spacing: 4) {
            choice(.nextBar, "Next bar", "Quick blend · 2 bars")
            choice(.phraseEnd, "End of phrase", "Smoothest")
            choice(.now, "Now", "Quick fade")
        }
    }

    private func choice(_ value: WatchCommand.Timing, _ title: String, _ detail: String) -> some View {
        Button { timing = value } label: {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                if timing == value { Image(systemName: "checkmark").foregroundStyle(Color.encorePink).fontWeight(.bold) }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(timing == value ? 0.16 : 0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(timing == value ? .isSelected : [])
    }
}

/// "Going to Cake in 0:09" with Cancel.
struct PendingCountdown: View {
    let pending: WatchState.Pending
    let onCancel: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            VStack(spacing: 8) {
                Text(pending.kind == .set ? "Going to" : "Skipping to").font(.footnote).foregroundStyle(.secondary)
                Text(pending.name).font(.headline).multilineTextAlignment(.center)
                if let at = pending.at {
                    Text(max(0, at.timeIntervalSince(context.date)).watchClock).font(.title.monospacedDigit().weight(.semibold))
                }
                Button("Cancel", role: .cancel, action: onCancel).buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Up Next (wQueue)

struct QueueScreen: View {
    let state: WatchState
    @State private var store = WatchStore.shared
    @State private var skipTarget: WatchState.QueueRow?

    private var groups: [(name: String?, rows: [WatchState.QueueRow])] {
        let withSets = Set(state.queue.compactMap(\.setID)).count > 1
        guard withSets else { return [(nil, state.queue)] }
        var out: [(String?, [WatchState.QueueRow])] = []
        for row in state.queue {
            if out.last?.0 == row.setName { out[out.count - 1].1.append(row) } else { out.append((row.setName, [row])) }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            List {
                if let pending = store.state?.pending, pending.kind == .skip {
                    PendingCountdown(pending: pending) { store.send(.cancelSkip) }
                }
                if let now = state.now {
                    HStack(spacing: 8) {
                        WatchCover(data: now.art, size: 34, corner: 8)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(now.title).font(.headline).foregroundStyle(Color.encorePink).lineLimit(1)
                            Text("Now playing").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    Section {
                        ForEach(group.rows) { row in
                            VStack(alignment: .leading, spacing: 4) {
                                if let label = row.transitionLabel {
                                    Text(label).font(.caption2).foregroundStyle(.tertiary)
                                }
                                HStack(spacing: 8) {
                                    WatchCover(data: row.song.art, size: 34, corner: 8)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(row.song.title).font(.headline).lineLimit(1)
                                        Text(row.song.artist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing) {
                                Button { skipTarget = row } label: { Label("Skip Here", systemImage: "forward.fill") }
                                    .tint(.encorePink)
                            }
                            .accessibilityAction(named: "Skip Here") { skipTarget = row }
                        }
                    } header: {
                        if let name = group.name { Text(name) }
                    }
                }
            }
            .navigationTitle { Text("Up Next").foregroundStyle(Color.encorePink) }
            .sheet(item: $skipTarget) { row in
                SkipTimingScreen(row: row) { skipTarget = nil }
            }
        }
    }
}

struct SkipTimingScreen: View {
    let row: WatchState.QueueRow
    let onDone: () -> Void
    @State private var timing: WatchCommand.Timing = .nextBar
    @State private var store = WatchStore.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("Skip to \(row.song.title)").font(.headline).multilineTextAlignment(.center)
                TimingChoices(timing: $timing)
                WatchPillButton(title: "Skip Here", systemImage: "forward.fill") {
                    store.send(.skip(to: row.song.id, timing: timing))
                    onDone()
                }
                .handGestureShortcut(.primaryAction)
            }
        }
    }
}

// MARK: - Not connected (wConnect)

struct ConnectScreen: View {
    let onRetry: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            VStack(spacing: 6) {
                WatchHeader(title: "Encore")
                HStack(spacing: 8) {
                    icon("iphone", bright: true)
                    PulsingDots()
                    icon("mic.fill", bright: false)
                }
                .accessibilityHidden(true)
                Text("Open Encore on your iPhone").font(.headline).multilineTextAlignment(.center)
                Text("Encore on Watch works through your iPhone. Keep it nearby.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try Again", action: onRetry)
                    .buttonStyle(.glass).buttonBorderShape(.capsule)
                    .handGestureShortcut(.primaryAction)
            }
            .padding(.horizontal, 4)
        }
    }

    private func icon(_ name: String, bright: Bool) -> some View {
        Image(systemName: name)
            .font(.title3)
            .foregroundStyle(bright ? .white : .gray)
            .frame(width: 44, height: 44)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(bright ? 0.16 : 0.07)))
    }
}

struct PulsingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.35)) { context in
            let step = Int(context.date.timeIntervalSinceReferenceDate / 0.35) % 3
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Color.encorePink.opacity(reduceMotion ? 0.8 : (i == step ? 1 : 0.35))).frame(width: 6, height: 6)
                }
            }
        }
    }
}
