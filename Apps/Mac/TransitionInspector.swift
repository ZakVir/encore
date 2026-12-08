import EncoreKit
import SwiftUI

/// Inspector for editing a single `Transition`'s automation curves, lock state, and plan reset.
struct TransitionInspector: View {
    @Binding var transition: EncoreKit.Transition
    let onReset: () -> Void
    let onPreview: () -> Void

    @State private var selectedLane: EditableLane = .volOut
    @State private var draggingIndex: Int?

    enum EditableLane: String, CaseIterable, Identifiable {
        case volOut = "vol_out"
        case volIn = "vol_in"
        case lowOut = "low_out"
        case lowIn = "low_in"
        case hpIn = "hp_in"

        var id: String { rawValue }

        var shortLabel: String {
            switch self {
            case .volOut: "Vol Out"
            case .volIn: "Vol In"
            case .lowOut: "Low Out"
            case .lowIn: "Low In"
            case .hpIn: "HP In"
            }
        }

        var tint: Color {
            switch self {
            case .volOut, .lowOut: .primary
            case .volIn, .lowIn, .hpIn: .orange
            }
        }

        var defaultPoints: [CurvePoint] {
            switch self {
            case .volOut, .lowOut:
                [CurvePoint(0, 1), CurvePoint(0.5, 0.6), CurvePoint(1, 0)]
            case .volIn, .lowIn:
                [CurvePoint(0, 0), CurvePoint(0.5, 0.4), CurvePoint(1, 1)]
            case .hpIn:
                [CurvePoint(0, 0.7), CurvePoint(0.5, 0.3), CurvePoint(1, 0)]
            }
        }
    }

    private var currentPoints: [CurvePoint] {
        let existing = transition.automation[selectedLane.rawValue]
        return (existing?.isEmpty == false) ? existing! : selectedLane.defaultPoints
    }

    var body: some View {
        Form {
            Section("Transition") {
                LabeledContent("Technique", value: transition.technique.displayName)
                LabeledContent("Length") {
                    Text("\(transition.lengthBars) bars")
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(styleNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Lane", selection: $selectedLane) {
                    ForEach(EditableLane.allCases) { lane in
                        Text(lane.shortLabel).tag(lane)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityLabel("Automation Lane")

                curveEditor
                    .frame(height: 160)
                    .disabled(transition.locked)
                    .opacity(transition.locked ? 0.5 : 1)

                HStack {
                    Button {
                        addControlPoint()
                    } label: {
                        Label("Add Point", systemImage: "plus")
                    }
                    .buttonStyle(.glass)
                    .disabled(transition.locked)

                    Spacer()

                    Button(action: onPreview) {
                        Label("Preview", systemImage: "play.fill")
                    }
                    .buttonStyle(.glass)
                }
            } header: {
                Text("Automation Curves")
            } footer: {
                Text("Drag points to shape \(selectedLane.shortLabel). Values stay within 0–1 and sorted in time.")
                    .font(.footnote)
            }

            Section("Protection") {
                if transition.locked {
                    Label("Locked", systemImage: "lock.fill")
                        .font(.subheadline.weight(.semibold))
                }
                Toggle("Lock Transition", isOn: $transition.locked)

                Button(role: .destructive, action: onReset) {
                    Label("Reset to Original Plan", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(.glass)
                .disabled(transition.locked)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 300)
    }

    /// What this style does, plus the planner's reason, unless that reason describes a different style.
    private var styleNote: String {
        let description = transition.technique.styleDescription
        let reason = transition.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reason.isEmpty else { return description }
        let lowered = reason.lowercased()
        func mentions(_ technique: Technique) -> Bool {
            lowered.contains(technique.displayName.lowercased())
                || lowered.contains(technique.rawValue.replacingOccurrences(of: "_", with: " "))
        }
        let mentionsOther = Technique.allCases.contains { $0 != transition.technique && mentions($0) }
        return mentionsOther && !mentions(transition.technique) ? description : "\(description) \(reason)"
    }

    // MARK: - Curve Editor

    private var curveEditor: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let points = currentPoints

            Canvas { context, canvasSize in
                // Subtle 4x4 grid
                var grid = Path()
                for step in 1..<4 {
                    let x = canvasSize.width * CGFloat(step) / 4
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: canvasSize.height))
                    let y = canvasSize.height * CGFloat(step) / 4
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: canvasSize.width, y: y))
                }
                context.stroke(grid, with: .color(.secondary.opacity(0.2)), lineWidth: 1)

                // Curve polyline
                guard !points.isEmpty else { return }
                var path = Path()
                for (index, pt) in points.enumerated() {
                    let cg = CGPoint(x: pt.t * canvasSize.width, y: (1 - pt.v) * canvasSize.height)
                    if index == 0 {
                        path.move(to: cg)
                    } else {
                        path.addLine(to: cg)
                    }
                }
                context.stroke(path, with: .color(selectedLane.tint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                // Draggable handles
                for (index, pt) in points.enumerated() {
                    let cg = CGPoint(x: pt.t * canvasSize.width, y: (1 - pt.v) * canvasSize.height)
                    let radius: CGFloat = draggingIndex == index ? 7 : 5.5
                    let rect = CGRect(x: cg.x - radius, y: cg.y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(selectedLane.tint))
                    context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1.5)
                }
            }
            .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !transition.locked, size.width > 0, size.height > 0 else { return }
                        var pts = currentPoints
                        if draggingIndex == nil {
                            draggingIndex = nearestPointIndex(to: value.location, in: size, points: pts)
                        }
                        guard let idx = draggingIndex, pts.indices.contains(idx) else { return }
                        let clampedT = min(max(Double(value.location.x / size.width), 0), 1)
                        let clampedV = min(max(1 - Double(value.location.y / size.height), 0), 1)
                        pts[idx] = CurvePoint(clampedT, clampedV)
                        pts.sort { $0.t < $1.t }
                        draggingIndex = pts.firstIndex(where: { $0.t == clampedT && $0.v == clampedV }) ?? idx
                        transition.automation[selectedLane.rawValue] = pts
                        transition.dirty = true
                    }
                    .onEnded { _ in
                        draggingIndex = nil
                    }
            )
            .accessibilityLabel("\(selectedLane.shortLabel) automation curve editor")
        }
    }

    private func nearestPointIndex(to location: CGPoint, in size: CGSize, points: [CurvePoint]) -> Int? {
        points.enumerated().min { lhs, rhs in
            let lPos = CGPoint(x: lhs.element.t * size.width, y: (1 - lhs.element.v) * size.height)
            let rPos = CGPoint(x: rhs.element.t * size.width, y: (1 - rhs.element.v) * size.height)
            let lDist = hypot(lPos.x - location.x, lPos.y - location.y)
            let rDist = hypot(rPos.x - location.x, rPos.y - location.y)
            return lDist < rDist
        }?.offset
    }

    private func addControlPoint() {
        var pts = currentPoints
        pts.append(CurvePoint(0.5, 0.5))
        pts.sort { $0.t < $1.t }
        transition.automation[selectedLane.rawValue] = pts
        transition.dirty = true
    }
}

/// Studio popover for quick transition adjustments (matching `Studio.png`).
struct TransitionPopover: View {
    @Binding var transition: EncoreKit.Transition
    let onPreview: () -> Void
    let onEditCurves: () -> Void

    private var tempoCurveBinding: Binding<TempoPlan.Curve> {
        Binding(
            get: { transition.tempoPlan?.curve ?? .none },
            set: { newCurve in
                if newCurve == .none {
                    transition.tempoPlan = nil
                } else {
                    var plan = transition.tempoPlan ?? TempoPlan(fromBPM: 124, toBPM: 126, curve: newCurve, rampBackBars: 16)
                    plan.curve = newCurve
                    transition.tempoPlan = plan
                }
                transition.dirty = true
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Transition")
                    .font(.headline)
                Spacer()
                Button {
                    transition.locked.toggle()
                } label: {
                    Label(transition.locked ? "Locked" : "Unlocked",
                          systemImage: transition.locked ? "lock.fill" : "lock.open")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(transition.locked ? .primary : .secondary)
                }
                .buttonStyle(.plain)
                .help(transition.locked ? "Unlock this transition to edit it" : "Lock this transition")
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Style")
                        .foregroundStyle(.secondary)
                    Picker("Style", selection: $transition.technique) {
                        ForEach(Technique.allCases, id: \.self) { technique in
                            Text(technique.displayName).tag(technique)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: transition.technique) { _, _ in transition.dirty = true }
                }

                GridRow {
                    Text("Length")
                        .foregroundStyle(.secondary)
                    Stepper(value: $transition.lengthBars, in: 1...32) {
                        Text("\(transition.lengthBars) bars")
                            .font(.body.monospacedDigit())
                    }
                    .onChange(of: transition.lengthBars) { _, _ in transition.dirty = true }
                }

                GridRow {
                    Text("Tempo")
                        .foregroundStyle(.secondary)
                    Picker("Tempo", selection: tempoCurveBinding) {
                        Text("None").tag(TempoPlan.Curve.none)
                        Text("Linear Ramp").tag(TempoPlan.Curve.linear)
                        Text("S-Curve Ramp").tag(TempoPlan.Curve.sCurve)
                    }
                    .labelsHidden()
                }

                GridRow {
                    Text("Vocals")
                        .foregroundStyle(.secondary)
                    Picker("Vocals", selection: $transition.stems.outgoing) {
                        Text("Keep Outgoing").tag(StemChoice.Source.full)
                        Text("Drop Outgoing").tag(StemChoice.Source.instrumental)
                        Text("Acapella Outgoing").tag(StemChoice.Source.acapella)
                    }
                    .labelsHidden()
                    .onChange(of: transition.stems.outgoing) { _, _ in transition.dirty = true }
                }
            }
            .tint(.primary)
            .disabled(transition.locked)

            HStack(spacing: 10) {
                Button("Preview", action: onPreview)
                    .buttonStyle(.glass)
                    .frame(maxWidth: .infinity)

                Button("Edit Curves", action: onEditCurves)
                    .buttonStyle(.glassProminent)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .frame(width: 300)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}

extension Technique {
    /// One plain sentence on what the style does.
    var styleDescription: String {
        switch self {
        case .blend: "Both songs play together while the bass swaps from one to the other."
        case .quickBlend: "A short overlap that brings the next song in quickly."
        case .cut: "A clean cut to the next song on the downbeat."
        case .echoOut: "The outgoing song trails off in an echo as the next one starts."
        case .filterSweep: "A filter sweeps the outgoing song away as the next one comes in."
        case .vocalDrop: "The outgoing vocals drop out before the next song arrives."
        case .acapellaTease: "Only the vocals of the next song play first, then the full song drops in."
        case .backspin: "The outgoing song spins back before the next one starts."
        case .brake: "The outgoing song slows to a stop before the next one starts."
        case .bridgeEdit: "A short edit bridges the two songs."
        case .fade: "The outgoing song fades out as the next one fades in."
        }
    }
}

#Preview {
    @Previewable @State var transition = EncoreKit.Transition(
        id: "tr-01",
        from: "saffron-skies",
        to: "golden-hour-bhangra",
        technique: .echoOut,
        outBar: 25,
        inBar: 1,
        lengthBars: 8,
        tempoPlan: TempoPlan(fromBPM: 124, toBPM: 126, curve: .sCurve, rampBackBars: 16),
        automation: [
            "vol_out": [CurvePoint(0, 1), CurvePoint(0.5, 0.6), CurvePoint(1, 0)],
            "vol_in": [CurvePoint(0, 0), CurvePoint(0.5, 0.2), CurvePoint(1, 1)]
        ],
        stems: StemChoice(outgoing: .instrumental, incoming: .full),
        reason: "8A → 9A is one step up; the echo out keeps the hook from clashing."
    )

    HStack(spacing: 24) {
        TransitionPopover(transition: $transition, onPreview: {}, onEditCurves: {})
        TransitionInspector(transition: $transition, onReset: {}, onPreview: {})
            .frame(width: 340, height: 520)
    }
    .padding(24)
}
