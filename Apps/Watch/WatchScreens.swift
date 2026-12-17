import SwiftUI
import WatchKit

// MARK: - Root

struct WatchRootView: View {
    /// One screen at a time, each with its own title beside the clock (as in the designs).
    enum Page: Equatable { case now, queue, sets, goToSet(String), skip(String) }

    @State private var store = WatchStore.shared
    @State private var page: Page = .now
    @Environment(\.isLuminanceReduced) private var alwaysOn
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let inset = geo.safeAreaInsets
            let full = CGSize(width: geo.size.width + inset.leading + inset.trailing, height: geo.size.height + inset.top + inset.bottom)
            TimelineView(.periodic(from: .now, by: alwaysOn ? 60 : 0.5)) { context in
                let date = context.date
                ZStack {
                    Color.black
                    if let state = store.state {
                        screen(for: state, at: date)
                            .opacity(store.showsConnect(at: date) ? 0.2 : 1)
                            .allowsHitTesting(!store.showsConnect(at: date))
                    }
                    if store.showsConnect(at: date) {
                        ConnectScreen { store.refresh() }
                    }
                }
            }
            // Exactly the whole screen, so nothing can end up below its edge.
            .frame(width: full.width, height: full.height)
            .offset(x: -inset.leading, y: -inset.top)
            // Everything is drawn at the designs' 208 × 248 pt and scaled to this Watch.
            .environment(\.watchScale, min(full.width / 208, full.height / 248))
            .environment(\.clockInset, inset.top)
        }
        .onAppear {
            store.refresh(); store.handlePendingMic()
            #if DEBUG
            switch WatchDemo.requested {
            case "queue", "queue2": page = .queue
            case "sets", "sets2": page = .sets
            case "gotoset": page = .goToSet("cake")
            case "skip": page = .skip("dd")
            default: break
            }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.handlePendingMic() }
        }
        // Mic on and hold points always come to the front.
        .onChange(of: store.state?.micOn) { _, on in if on == true { page = .now } }
    }

    private func go(_ tab: WatchTab) {
        switch tab { case .now: page = .now; case .queue: page = .queue; case .sets: page = .sets }
    }

    @ViewBuilder
    private func screen(for state: WatchState, at date: Date) -> some View {
        if alwaysOn {
            AlwaysOnScreen(state: state, date: date)
        } else if let hold = state.holdName {
            HoldScreen(name: hold, art: state.holdArt) { store.send(.startHold) }
        // A plain pause (the announcement fade) stays on Now Playing, with a Play button.
        } else {
            switch page {
            case .now: NowPlayingScreen(state: state, date: date, go: go)
            case .queue: QueueScreen(state: state, go: go, skip: { page = .skip($0) })
            case .sets: SetsScreen(state: state, go: go, open: { page = .goToSet($0) })
            case .goToSet(let id):
                if let set = state.sets.first(where: { $0.id == id }) { GoToSetScreen(set: set) { page = .sets } }
                else { SetsScreen(state: state, go: go, open: { page = .goToSet($0) }) }
            case .skip(let id):
                if let row = state.queue.first(where: { $0.song.id == id }) { SkipTimingScreen(row: row) { page = $0 ? .now : .queue } }
                else { NowPlayingScreen(state: state, date: date, go: go) }
            }
        }
    }
}

// MARK: - Now Playing / Mixing (wNowPlaying, wMixing)

struct NowPlayingScreen: View {
    let state: WatchState
    let date: Date
    let go: (WatchTab) -> Void
    @State private var store = WatchStore.shared
    @State private var crown = 0.68
    @State private var crownReady = false
    @State private var volumeShownUntil = Date.distantPast
    @Environment(\.watchScale) private var k

    private var mixing: Double? { state.transitionProgress(at: date) }

    var body: some View {
        WatchPage(title: mixing != nil ? "Mixing" : "Now Playing", tab: .now, go: go) {
            WatchWash(tint: CoverTint.color(for: (mixing != nil ? state.transition?.next?.art : nil) ?? state.now?.art))
        } content: {
            VStack(spacing: 0) {
                if let mixing, let t = state.transition {
                    MixingTop(state: state, transition: t, progress: mixing)
                } else {
                    playingTop
                }
                Spacer(minLength: 2 * k)
                controls
                Spacer(minLength: 2 * k)
            }
        }
        .overlay(alignment: .top) { if date < volumeShownUntil { volumeBadge } }
        .focusable()
        .digitalCrownRotation($crown, from: 0, through: 1, by: 0.05, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: crown) { _, value in
            // Setting the Crown to the Mac's volume when the screen opens isn't a turn of the Crown.
            guard crownReady, abs(value - state.volume) > 0.001 else { return }
            volumeShownUntil = .now.addingTimeInterval(1.5)
            store.send(.setVolume(value))
        }
        .onAppear {
            crown = state.volume
            Task { @MainActor in try? await Task.sleep(for: .milliseconds(300)); crownReady = true }
        }
    }

    private var playingTop: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9 * k) {
                WatchCover(data: state.now?.art, size: 48 * k, corner: 9 * k)
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.now?.title ?? "Nothing playing").watchFont(16, .semibold).lineLimit(1).minimumScaleFactor(0.75)
                    Text(state.now?.artist ?? state.partyName ?? "").watchFont(14).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22))
                    Capsule().fill(.white).frame(width: geo.size.width * state.progress(at: date))
                }
            }
            .frame(height: 4 * k)
            .padding(.top, 12 * k)
            .accessibilityLabel("Progress")
            ZStack {
                HStack {
                    Text(state.elapsed(at: date).watchClock)
                    Spacer()
                    Text("-" + max(0, state.duration - state.elapsed(at: date)).watchClock)
                }
                .foregroundStyle(.secondary)
                // A warning or a coming skip gets the whole line.
                .opacity(warning == nil && state.pending == nil ? 1 : 0)
                if let warning {
                    Text(warning).foregroundStyle(.orange).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.65)
                } else if let line = transitionLine {
                    Text(line).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, state.pending == nil ? 32 * k : 0)
                }
            }
            .watchFont(11.5)
            .monospacedDigit()
            .padding(.top, 5 * k)
        }
    }

    private var warning: String? { store.problem ?? (state.macMissing ? "Mac not connected" : nil) }

    private var transitionLine: String? {
        if let p = state.pending {
            let left = p.at.map { " in " + $0.timeIntervalSince(date).watchClock } ?? ""
            return (p.kind == .set ? "Going to " : "Skip to ") + p.name + left
        }
        guard let t = state.transition, let s = state.secondsUntilTransition(at: date) else { return nil }
        return "\(t.technique) in \(s.watchClock)"
    }

    private var controls: some View {
        HStack(spacing: 11 * k) {
            // Pause is the announcement fade (out over 1.5 s); Play fades back in. Double tap does the same.
            let playing = state.isPlaying && !state.micOn
            GlassCircleButton(systemImage: playing ? "pause.fill" : "play.fill", size: 56 * k,
                              label: playing ? "Pause, fades the music out" : "Play, fades the music back in") {
                store.send(state.micOn ? .mic(on: false) : playing ? .mic(on: true) : .play)
            }
            .handGestureShortcut(.primaryAction)
            GlassCircleButton(systemImage: "forward.fill", size: 48 * k, label: "Skip, opens Up Next") { go(.queue) }
        }
    }

    private var volumeBadge: some View {
        Label("\(Int((crown * 100).rounded()))%", systemImage: crown == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
            .watchFont(13, .semibold)
            .padding(.horizontal, 12 * k).padding(.vertical, 6 * k)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, 44 * k)
            .accessibilityLabel("Volume \(Int((crown * 100).rounded())) percent")
    }
}

/// During a mix: the two covers on a diagonal, a glass card with the technique, time left and bars.
struct MixingTop: View {
    let state: WatchState
    let transition: WatchState.Transition
    let progress: Double
    @Environment(\.watchScale) private var k
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 9 * k) {
            ZStack(alignment: .topLeading) {
                WatchCover(data: state.now?.art, size: 46 * k, corner: 9 * k)
                    .opacity(reduceMotion ? 1 - progress : 1 - progress * 0.5)
                WatchCover(data: transition.next?.art, size: 55 * k, corner: 9 * k)
                    .shadow(radius: 5 * k)
                    .opacity(reduceMotion ? progress : 1)
                    .offset(x: (reduceMotion ? 39 : 39 - progress * 5) * k, y: (reduceMotion ? 19 : 19 - progress * 4) * k)
                card.offset(x: 87 * k, y: 10 * k)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 75 * k, alignment: .topLeading)
            (Text("into ").foregroundStyle(.secondary) + Text(transition.next?.title ?? "next song").fontWeight(.semibold))
                .watchFont(13.5).lineLimit(1).minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(transition.technique), \(Int(left)) seconds left, into \(transition.next?.title ?? "the next song")")
    }

    private var left: Double { max(0, (1 - progress) * transition.length) }

    private var card: some View {
        // At most eight segments, so long blends still fit the card.
        let bars = max(1, min(transition.lengthBars, 8))
        let done = progress * Double(bars)
        return VStack(alignment: .leading, spacing: 1 * k) {
            Text(transition.technique).watchFont(12, .semibold).lineLimit(1).minimumScaleFactor(0.7)
            Text("\(left.watchClock) left").watchFont(11).foregroundStyle(.secondary).monospacedDigit()
            HStack(spacing: 2 * k) {
                ForEach(0..<bars, id: \.self) { i in
                    Capsule()
                        .fill(Color.white.opacity(Double(i + 1) <= done ? 1 : Double(i) < done ? 0.6 : 0.22))
                        .frame(height: 5 * k)
                }
            }
            .padding(.top, 3 * k)
        }
        .padding(.horizontal, 7 * k).padding(.vertical, 6 * k)
        .frame(width: 88 * k, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 11 * k))
    }
}

// MARK: - Mic on (wMic)

struct MicScreen: View {
    let since: Date?
    let date: Date
    let onResume: () -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        WatchPage(title: "Encore") {
            ZStack {
                Color.black
                RadialGradient(colors: [Color.micRed.opacity(0.5), .clear], center: .init(x: 0.5, y: 0.3), startRadius: 0, endRadius: 150 * k)
            }
        } content: {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(Color.micRed.opacity(0.3)).frame(width: 72 * k)
                    Circle().fill(Color.micRed).frame(width: 59 * k)
                    Image(systemName: "mic.fill").font(.system(size: 26 * k, weight: .semibold))
                }
                .frame(height: 72 * k)
                .accessibilityHidden(true)
                Text("Mic on").watchFont(20, .bold).padding(.top, 4 * k)
                Text("Music paused · \(date.timeIntervalSince(since ?? date).watchClock)")
                    .watchFont(13.5).monospacedDigit().foregroundStyle(.secondary)
                Spacer(minLength: 4 * k)
                WatchPillButton(title: "Resume Music", color: .micRed, action: onResume)
                    .handGestureShortcut(.primaryAction)
                DoubleTapHint()
            }
        }
    }
}

// MARK: - Hold point (wHold)

struct HoldScreen: View {
    let name: String
    let art: Data?
    let onStart: () -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        WatchPage(title: "Hold Point") {
            WatchWash(tint: Color(red: 0.2, green: 0.25, blue: 0.6))
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8 * k) {
                    WatchCover(data: art, size: 42 * k, corner: 8 * k)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Up next").watchFont(12).foregroundStyle(.secondary)
                        Text(name).watchFont(15, .semibold).lineLimit(2).minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Music faded out as planned. Talk, then start it.")
                    .watchFont(12.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10 * k)
                Spacer(minLength: 4 * k)
                WatchPillButton(title: "Start \(Self.short(name))", systemImage: "play.fill", action: onStart)
                    .handGestureShortcut(.primaryAction)
                DoubleTapHint()
            }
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
                Text("\(t.technique) in ~\(Int((min(s, 86_400) / 60).rounded(.up))) min").font(.footnote).foregroundStyle(.secondary)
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
    let go: (WatchTab) -> Void
    let open: (String) -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        WatchPage(title: "Tonight", edge: 11, tab: .sets, go: go) { Color.black } content: {
            WatchPager(items: state.sets, perPage: 4, spacing: 4, start: state.sets.firstIndex { $0.id == state.currentSetID }) { set in
                Button { open(set.id) } label: {
                    SetRowView(set: set, art: set.art ?? (set.id == state.currentSetID ? state.now?.art : nil))
                }
                .buttonStyle(.plain)
                .allowsHitTesting(set.status != .playing)
            }
        }
    }
}

struct SetRowView: View {
    let set: WatchState.SetRow
    let art: Data?
    @Environment(\.watchScale) private var k

    var body: some View {
        HStack(spacing: 7 * k) {
            WatchCover(data: art, size: 28 * k, corner: 5 * k)
            VStack(alignment: .leading, spacing: 0) {
                Text(set.name).watchFont(14, .semibold).lineLimit(1).minimumScaleFactor(0.75)
                Text(set.status == .later ? "Tap to start" : set.rule).watchFont(11).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            status.watchFont(11.5).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 8 * k)
        .frame(minHeight: 30 * k, maxHeight: 38 * k)
        .background(RoundedRectangle(cornerRadius: 13 * k, style: .continuous).fill(.white.opacity(set.status == .done ? 0.08 : 0.14)))
        .opacity(set.status == .done ? 0.6 : 1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var status: some View {
        switch set.status {
        case .done: Text("Done").foregroundStyle(.secondary)
        case .playing:
            HStack(spacing: 3 * k) { Circle().frame(width: 5 * k); Text("Playing").fontWeight(.semibold) }.foregroundStyle(Color.encorePink)
        case .starting: Text("Starting").foregroundStyle(Color.encorePink)
        case .upNext: Text("Up next").foregroundStyle(.secondary)
        case .later: Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }
    }
}

struct GoToSetScreen: View {
    let set: WatchState.SetRow
    let back: () -> Void
    @State private var timing: WatchCommand.Timing = .nextBar
    @State private var store = WatchStore.shared

    var body: some View {
        WatchPage(title: "Go to Set", back: back, edge: 11) { Color.black } content: {
            if let pending = store.state?.pending, pending.kind == .set {
                PendingCountdown(pending: pending) { store.send(.cancelSetChange) }
            } else {
                TimingPicker(art: set.art, title: set.name, detail: set.rule, timing: $timing, button: "Go to Set") { store.send(.goToSet(id: set.id, timing: timing)) }
            }
        }
    }
}

/// Next bar / End of phrase / Now, and the big button that does it.
struct TimingPicker: View {
    let art: Data?
    let title, detail: String
    @Binding var timing: WatchCommand.Timing
    let button: String
    let go: () -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        VStack(spacing: 4 * k) {
            HStack(spacing: 7 * k) {
                WatchCover(data: art, size: 30 * k, corner: 6 * k)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).watchFont(13.5, .semibold).lineLimit(1).minimumScaleFactor(0.8)
                    Text(detail).watchFont(10.5).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4 * k)
            choice(.nextBar, "Next bar", "Soonest clean moment")
            choice(.phraseEnd, "End of phrase", "Smoothest")
            choice(.now, "Now", "Quick fade")
            Spacer(minLength: 2 * k)
            WatchPillButton(title: button, height: 38, action: go)
                .handGestureShortcut(.primaryAction)
                .padding(.horizontal, 4 * k)
                .padding(.bottom, 12 * k)
        }
    }

    private func choice(_ value: WatchCommand.Timing, _ title: String, _ detail: String) -> some View {
        Button { timing = value } label: {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).watchFont(13.5, .semibold)
                    Text(detail).watchFont(10.5).foregroundStyle(.secondary)
                }
                Spacer()
                if timing == value { Image(systemName: "checkmark").watchFont(13, .bold).foregroundStyle(Color.encorePink) }
            }
            .padding(.horizontal, 10 * k)
            .frame(height: 33 * k)
            .background(RoundedRectangle(cornerRadius: 12 * k, style: .continuous).fill(.white.opacity(timing == value ? 0.16 : 0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(timing == value ? .isSelected : [])
    }
}

/// "Going to Cake in 0:09" with Cancel.
struct PendingCountdown: View {
    let pending: WatchState.Pending
    let onCancel: () -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            VStack(spacing: 5 * k) {
                Spacer(minLength: 0)
                Text(pending.kind == .set ? "Going to" : "Skipping to").watchFont(13).foregroundStyle(.secondary)
                Text(pending.name).watchFont(17, .semibold).multilineTextAlignment(.center).lineLimit(2)
                if let at = pending.at {
                    Text(max(0, at.timeIntervalSince(context.date)).watchClock).watchFont(34, .semibold).monospacedDigit()
                }
                Spacer(minLength: 0)
                WatchPillButton(title: "Cancel", color: .white.opacity(0.18), action: onCancel)
                    .padding(.horizontal, 4 * k).padding(.bottom, 12 * k)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Up Next (wQueue)

struct QueueScreen: View {
    let state: WatchState
    let go: (WatchTab) -> Void
    let skip: (String) -> Void
    @State private var store = WatchStore.shared
    @Environment(\.watchScale) private var k

    var body: some View {
        WatchPage(title: "Up Next", edge: 14, tab: .queue, go: go) { Color.black } content: {
            if let pending = store.state?.pending, pending.kind == .skip {
                PendingCountdown(pending: pending) { store.send(.cancelSkip) }
            } else {
                WatchPager(items: rows, perPage: 3, spacing: 7, start: nil) { item in
                    Button { if let id = item.skipID { skip(id) } } label: {
                        VStack(alignment: .leading, spacing: 3 * k) {
                            if let note = item.note {
                                Text(note).watchFont(10.5).foregroundStyle(.secondary).lineLimit(1).padding(.leading, 36 * k)
                            }
                            row(item.title, item.detail, item.art, current: item.skipID == nil)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(item.skipID != nil)
                    .accessibilityHint(item.skipID == nil ? "" : "Skip here")
                }
            }
        }
    }

    private struct Row: Identifiable {
        let id: Int
        let title, detail: String
        let art: Data?
        /// How the mix gets here, and the set's name where a new set starts.
        let note: String?
        /// Nil for the song playing now.
        let skipID: String?
    }

    private var rows: [Row] {
        var out: [Row] = []
        if let now = state.now { out.append(Row(id: 0, title: now.title, detail: "Now playing", art: now.art, note: nil, skipID: nil)) }
        var setName = state.currentSetName
        for (i, item) in state.queue.enumerated() {
            let newSet = item.setName != setName ? item.setName : nil
            setName = item.setName
            let note = [newSet, item.transitionLabel].compactMap { $0 }.joined(separator: " · ")
            out.append(Row(id: i + 1, title: item.song.title, detail: item.song.artist, art: item.song.art,
                           note: note.isEmpty ? nil : note, skipID: item.song.id))
        }
        return out
    }

    private func row(_ title: String, _ detail: String, _ art: Data?, current: Bool) -> some View {
        HStack(spacing: 7 * k) {
            WatchCover(data: art, size: 29 * k, corner: 5 * k)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).watchFont(13.5, .semibold).foregroundStyle(current ? Color.encorePink : .white).lineLimit(1)
                Text(detail).watchFont(11).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SkipTimingScreen: View {
    let row: WatchState.QueueRow
    /// True once the skip was asked for, false for back.
    let done: (Bool) -> Void
    @State private var timing: WatchCommand.Timing = .nextBar
    @State private var store = WatchStore.shared

    var body: some View {
        WatchPage(title: "Skip To", back: { done(false) }, edge: 11) { Color.black } content: {
            TimingPicker(art: row.song.art, title: row.song.title, detail: row.song.artist, timing: $timing, button: "Skip Here") {
                store.send(.skip(to: row.song.id, timing: timing))
                done(true)
            }
        }
    }
}

// MARK: - Not connected (wConnect)

struct ConnectScreen: View {
    let onRetry: () -> Void
    @Environment(\.watchScale) private var k

    var body: some View {
        WatchPage(title: "Encore") { Color.black.opacity(0.8) } content: {
            VStack(spacing: 0) {
                HStack(spacing: 9 * k) {
                    icon("iphone", bright: true)
                    PulsingDots()
                    icon("mic.fill", bright: false)
                }
                .padding(.top, 5 * k)
                .accessibilityHidden(true)
                Text("Open Encore on your iPhone").watchFont(15, .semibold).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 10 * k)
                Text("Encore on Watch works through your iPhone. Keep it nearby.")
                    .watchFont(11.5).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 3 * k)
                Spacer(minLength: 3 * k)
                WatchPillButton(title: "Try Again", color: .white.opacity(0.18), height: 38, action: onRetry)
                    .handGestureShortcut(.primaryAction)
                    .padding(.bottom, 12 * k)
            }
        }
    }

    private func icon(_ name: String, bright: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 20 * k, weight: .medium))
            .foregroundStyle(bright ? .white : .gray)
            .frame(width: 42 * k, height: 42 * k)
            .background(RoundedRectangle(cornerRadius: 11 * k, style: .continuous).fill(.white.opacity(bright ? 0.16 : 0.06)))
    }
}

struct PulsingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.35)) { context in
            // Int is 32-bit on this Apple Watch: wrap the time first, or the number is too big and crashes.
            let step = Int((context.date.timeIntervalSinceReferenceDate / 0.35).truncatingRemainder(dividingBy: 3))
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Color.encorePink.opacity(reduceMotion ? 0.8 : (i == step ? 1 : 0.35))).frame(width: 6, height: 6)
                }
            }
        }
    }
}
