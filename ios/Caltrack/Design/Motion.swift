import SwiftUI

extension Animation {
    /// Filling the arc and rings. Fast start, soft landing.
    static let fill = timingCurve(0.23, 1, 0.32, 1, duration: 0.45)
    static let press = timingCurve(0.23, 1, 0.32, 1, duration: 0.12)
}

/// Shrinks slightly the moment a finger lands. With Reduce Motion it dims instead.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(.press, value: configuration.isPressed)
    }
}

/// Plain green text, such as Undo, with a full-size tap area.
struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressStyle().makeBody(configuration: configuration)
            .font(.button)
            .foregroundStyle(.leaf)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }
}

/// The green pill, for the main action on a card or screen.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        PressStyle().makeBody(configuration: configuration)
            .font(.button)
            .foregroundStyle(isEnabled ? .onLeaf : .mutedInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
            .background(isEnabled ? .leaf : .track, in: .capsule)
            .contentShape(.capsule)
    }
}
