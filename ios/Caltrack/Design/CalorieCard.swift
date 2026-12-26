import SwiftUI

/// The day's calories: the arc fills towards the goal, with the mascot underneath.
struct CalorieCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var eaten: Double
    var goal: Double
    var mood = Mascot.Mood.happy

    private var left: Double { goal - eaten }
    private var caption: String { left < 0 ? "kcal over today" : "kcal left today" }

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                Arc().stroke(.track, style: Self.stroke)
                Arc()
                    .trim(to: goal > 0 ? min(1, max(0, eaten / goal)) : 0)
                    .stroke(.calories, style: Self.stroke)
                    // A round cap would leave a dot at zero.
                    .opacity(eaten > 0 ? 1 : 0)
                Mascot(mood: mood, width: 126)
                    .padding(.bottom, 4)
            }
            .aspectRatio(318 / 168, contentMode: .fit)
            .frame(maxWidth: 340)

            if typeSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    remaining
                    Text("\(eaten.whole) eaten of \(goal.whole)").font(.detail).foregroundStyle(.mutedInk).multilineTextAlignment(.center)
                }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    side(eaten, "eaten")
                    remaining.layoutPriority(1)
                    side(goal, "goal")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .card(radius: 30)
        .animation(reduceMotion ? nil : .fill, value: eaten)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories today")
        .accessibilityValue("\(abs(left).whole) \(left < 0 ? "over" : "left"). \(eaten.whole) eaten of \(goal.whole).")
    }

    private var remaining: some View {
        VStack(spacing: -2) {
            Text(abs(left).whole)
                .font(.hero)
                .tracking(-1.5)
                .contentTransition(reduceMotion ? .identity : .numericText(value: -left))
            Text(caption).font(.detail).foregroundStyle(.mutedInk)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .foregroundStyle(.ink)
    }

    private func side(_ value: Double, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value.whole).font(.figure).foregroundStyle(.ink)
            Text(label).font(.detail).foregroundStyle(.mutedInk)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
    }

    private static let stroke = StrokeStyle(lineWidth: 20, lineCap: .round)

    /// A half circle, inset so its round ends stay inside the frame.
    private struct Arc: Shape {
        func path(in rect: CGRect) -> Path {
            let radius = min(rect.width / 2, rect.height) - 14
            return Path { $0.addArc(center: CGPoint(x: rect.midX, y: rect.maxY - 10), radius: radius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false) }
        }
    }
}
