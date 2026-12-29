import CaltrackCore
import SwiftUI

/// Today's steps as a tingkat with a face. The handle fills with steps; the lid lifts as the goal gets close.
struct StepAvatar: View {
    var day: ActivityDay, goal: Double, weightKg: Double?
    /// Goes up once for each jump of the lid.
    var jumps: Int
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var scaledArch = 124.0
    @ScaledMetric(relativeTo: .body) private var scaledTin = 42.0

    var body: some View {
        let steps = roundHalfUp(day.steps ?? 0), mood = StepMood(steps: steps, goal: goal)
        let arch = min(scaledArch, 210), tin = min(scaledTin, 64)
        VStack(spacing: 0) {
            count(steps, mood)
                // Room for the lid at its highest resting place, kept in every mood so the count never moves.
                .padding(.horizontal, 24).padding(.bottom, 30)
                .frame(maxWidth: .infinity, minHeight: arch, alignment: .bottom)
                .overlay(alignment: .bottomTrailing) {
                    if mood == .asleep && !size.isAccessibilitySize { Snore().padding(.trailing, 34).padding(.bottom, 2) }
                }
                // The lid may pass behind the count as it jumps, never over it.
                .zIndex(1)
            JumpingLid(mood: mood, jumps: jumps, isStill: reduceMotion)
            Tin(0) {
                Face(mood: mood).scaleEffect(tin / 42).id(mood).transition(.opacity).frame(maxWidth: .infinity).frame(height: tin)
            }
            .accessibilityHidden(true)
            Tin(1) { figure("Distance", distance, height: tin) }
            Tin(2, isLast: true) { figure("Calories Burned", burned, height: tin) }
        }
        .carried(arch: arch, fraction: goal > 0 ? min(steps / goal, 1) : 0)
        .animation(reduceMotion ? nil : .state, value: mood)
        .monospacedDigit()
        .padding(.vertical, 8)
    }

    private func count(_ steps: Double, _ mood: StepMood) -> some View {
        // Sized by the widest words it can hold, so at large text sizes one mood doesn't shrink and shift it.
        VStack(spacing: 0) {
            Text(max(goal, 10_000).whole).hidden()
                .overlay { Text(steps.whole).contentTransition(.numericText()).fixedSize(horizontal: steps < 100_000, vertical: false) }
                .font(.largeTitle.bold())
            ZStack {
                Text("Goal reached")
                Text("\(goal.whole) to go")
            }
            .hidden()
            .overlay { Text(mood == .reached ? "Goal reached" : "\((goal - steps).whole) to go") }
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps")
        .accessibilityValue("\(steps.whole) of \(goal.whole). \(mood.words)")
    }

    private func figure(_ label: String, _ value: String, height: Double) -> some View {
        let stacked = size.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
        return layout {
            Text(label)
            if !stacked { Spacer(minLength: 8) }
            Text(value).fontWeight(.semibold)
        }
        .font(.subheadline).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(TehTarik.ink)
        .padding(.horizontal, 14).padding(.vertical, stacked ? 8 : 0)
        .frame(maxWidth: .infinity, minHeight: stacked ? 0 : height, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var distance: String { day.distance.map { "\($0.kilometres) km" } ?? "No data" }

    private var burned: String {
        switch day.burned(weightKg: weightKg) {
        case .recorded(let kcal): "\(kcal.whole) kcal"
        case .estimated(let kcal): "About \(kcal.whole) kcal"
        case .needsWeight: "Needs your weight"
        case .missing: "No data"
        }
    }
}

private struct JumpingLid: View {
    var mood: StepMood, jumps: Int, isStill: Bool

    private struct Hop { var height = 0.0, turn = 0.0 }

    var body: some View {
        TehTarikLid(mood: mood)
            .keyframeAnimator(initialValue: Hop(), trigger: jumps) { lid, hop in
                lid.rotationEffect(.degrees(-hop.turn), anchor: TehTarikLid.hinge).offset(y: -hop.height)
            } keyframes: { _ in
                KeyframeTrack(\.height) {
                    CubicKeyframe(isStill ? 0 : 34, duration: 0.22)
                    SpringKeyframe(0, duration: 0.5, spring: .bouncy(duration: 0.4, extraBounce: 0.05))
                }
                KeyframeTrack(\.turn) {
                    CubicKeyframe(isStill ? 0 : 6, duration: 0.22)
                    SpringKeyframe(0, duration: 0.5, spring: .bouncy(duration: 0.4, extraBounce: 0.05))
                }
            }
            .overTin(mood)
    }
}
