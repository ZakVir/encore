import EncoreKit
import SwiftUI

/// 1× / 2× / 4× listening speed for checking a mix quickly. A menu (two clicks), so it can't be hit by accident
/// during the party. Monitoring only: never saved, never exported, back to 1× on launch and when the mic goes on.
struct ReviewSpeedControl: View {
    let engine: PlaybackEngine
    var showsJump = true

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(PlaybackEngine.reviewSpeeds, id: \.self) { speed in
                    Button {
                        engine.setReviewSpeed(speed)
                    } label: {
                        if engine.reviewSpeed == speed { Label(Self.label(speed), systemImage: "checkmark") } else { Text(Self.label(speed)) }
                    }
                }
            } label: {
                Label("Speed \(Self.label(engine.reviewSpeed))", systemImage: "gauge.with.dots.needle.67percent")
                    .font(.subheadline.weight(.semibold))
            }
            .menuStyle(.button)
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .fixedSize()
            .tint(engine.reviewSpeed == 1 ? nil : .orange)
            .help("Listen faster to check the mix (pitch stays the same). Never saved or exported; the mic puts it back to 1×.")
            .accessibilityLabel("Review speed \(Self.label(engine.reviewSpeed))")

            if showsJump {
                Button {
                    engine.jumpToNextTransition()
                } label: {
                    Label("Next Mix −10s", systemImage: "arrow.right.to.line")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .disabled(engine.currentItem == nil || engine.mic.isOn)
                .help("Jump to about 10 seconds before the next mix (or the next song in a playlist set)")
            }
        }
    }

    static func label(_ speed: Double) -> String { "\(Int(speed))×" }
}

/// A loud banner while review speed isn't 1×, with a one-click way back.
struct ReviewSpeedBanner: View {
    let engine: PlaybackEngine

    var body: some View {
        if engine.reviewSpeed != 1 {
            Button {
                engine.setReviewSpeed(1)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "hare.fill")
                    Text("\(ReviewSpeedControl.label(engine.reviewSpeed)) REVIEW SPEED")
                        .font(.subheadline.weight(.heavy))
                    Text("Back to 1×")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(.black.opacity(0.25)))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(.orange))
            }
            .buttonStyle(.plain)
            .shadow(color: .orange.opacity(0.4), radius: 10)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityLabel("Playing at \(ReviewSpeedControl.label(engine.reviewSpeed)) review speed. Back to 1×")
        }
    }
}
