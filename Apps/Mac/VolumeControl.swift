import EncoreKit
import SwiftUI

/// The party's master volume: the same `engine.volume` the iPhone slider and the Watch's Crown set, so all three follow
/// each other. Live only: never saved in the mix, never exported, and 100% at launch. Orange whenever it isn't 100%.
struct VolumeControl: View {
    let engine: PlaybackEngine
    /// False in a narrower toolbar: the icon and percentage, with the slider one click away.
    var showsSlider = true
    /// False in the smallest windows: the icon alone (still orange below 100%).
    var showsNumber = true
    @State private var showsPopover = false

    private var level: Double { Double(engine.volume) }
    private var isFull: Bool { Self.percent(engine.volume) == 100 }

    var body: some View {
        if showsSlider {
            row(width: 110).padding(.horizontal, 8)
        } else {
            Button { showsPopover.toggle() } label: { readout }
                .help("Volume \(Self.percent(engine.volume))% (⌘↑ and ⌘↓)")
                .accessibilityLabel("Volume \(Self.percent(engine.volume)) percent")
                .popover(isPresented: $showsPopover, arrowEdge: .bottom) { row(width: 200).padding(16) }
        }
    }

    private func row(width: CGFloat) -> some View {
        HStack(spacing: 8) {
            icon
            Slider(value: Binding { level } set: { engine.volume = Float(min(max($0, 0), 1)) }, in: 0...1)
                .controlSize(.small)
                .frame(width: width)
                .tint(isFull ? Color.encorePink : .orange)
                .accessibilityLabel("Volume")
                .accessibilityValue("\(Self.percent(engine.volume)) percent")
            number
        }
        .help("Volume of the whole party, on this Mac, the iPhone and the Watch (⌘↑ and ⌘↓)")
    }

    private var readout: some View { HStack(spacing: 5) { icon; if showsNumber { number } } }

    private var icon: some View {
        Image(systemName: engine.volume <= 0.004 ? "speaker.slash.fill" : "speaker.wave.3.fill", variableValue: level)
            .foregroundStyle(isFull ? Color.primary : .orange)
            .frame(width: 20)
            .accessibilityHidden(true)
    }

    private var number: some View {
        Text("\(Self.percent(engine.volume))%")
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(isFull ? Color.primary : .orange)
            .frame(width: 42, alignment: .trailing)
            .accessibilityHidden(true)
    }

    static func percent(_ volume: Float) -> Int { Int((volume * 100).rounded()) }

    /// One menu step (5%), landing on a multiple of 5 and staying within 0–100%.
    static func stepped(_ volume: Float, up: Bool) -> Float {
        let steps = (Double(volume) * 20 * 1000).rounded() / 1000
        let next = up ? steps.rounded(.down) + 1 : steps.rounded(.up) - 1
        return Float(min(max(next, 0), 20) / 20)
    }
}
