import SwiftUI

/// Press state for custom glyph buttons (HIG: "Always include a press state for a custom button").
/// Scales to 0.88 and dims to 0.6 while pressed, with a spring. Under Reduce Motion only the dimming remains.
/// The label keeps its own foreground; the whole frame is tappable.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressableButtonBody(configuration: configuration)
    }
}

private struct PressableButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.88 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

/// One symbol bounce when `trigger` changes (Mic on/off). Skipped under Reduce Motion.
struct MicBounce: ViewModifier {
    let trigger: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.symbolEffect(.bounce, value: trigger)
        }
    }
}
