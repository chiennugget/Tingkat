import SwiftUI

/// The laksa bowl. It is only ever happy, or full just after a meal is logged; never sad.
struct Mascot: View {
    enum Mood { case happy, full }

    var mood = Mood.happy
    var width: CGFloat

    var body: some View {
        Image(mood == .happy ? .mascot : .mascotFull)
            .resizable()
            .scaledToFit()
            .frame(width: width)
            // The face changes at once; fading between the two looks washed out.
            .transaction(value: mood) { $0.animation = nil }
            .modifier(Hop(trigger: mood == .full))
            .accessibilityHidden(true)
    }
}

/// One small hop when a meal lands.
private struct Hop: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var trigger: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, height in
            view.offset(y: height)
        } keyframes: { _ in
            CubicKeyframe(trigger && !reduceMotion ? -10 : 0, duration: 0.17)
            CubicKeyframe(0, duration: 0.25)
        }
    }
}
