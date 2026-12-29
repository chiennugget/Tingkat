import CaltrackCore
import SwiftUI
import WidgetKit

struct StepsView: View {
    var entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: Label(steps.map { "\($0.whole) steps" } ?? "No step data", systemImage: "figure.walk")
            case .accessoryCircular: ring
            default: home
            }
        }
        .monospacedDigit()
        .tingkatWidget()
    }

    private var steps: Double? { entry.reading.figures?.steps.map(roundHalfUp) }
    private var mood: StepMood { StepMood(steps: steps ?? 0, goal: entry.goal) }

    private var home: some View {
        GeometryReader { space in
            // Drawn for the usual widget and scaled, so smaller iPhones show the same thing.
            let height = 158.0, scale = space.size.height / height
            Group { if family == .systemMedium { medium } else { small } }
                .frame(width: space.size.width / scale, height: height)
                .scaleEffect(scale, anchor: .topLeading)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                count(.title.bold(), left: .caption)
                bar
            }
            .padding(.top, 14)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .modifier(StepsSpoken(steps: steps, goal: entry.goal, problem: entry.reading.problem))
            Spacer(minLength: 0)
            PeekingTingkat(mood: mood, face: 36, faceScale: 0.72)
        }
        .padding(.horizontal, 16)
    }

    private var medium: some View {
        HStack(alignment: .bottom, spacing: 20) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    count(.largeTitle.bold(), left: .subheadline)
                    Spacer(minLength: 0)
                    bar
                }
                .modifier(StepsSpoken(steps: steps, goal: entry.goal, problem: entry.reading.problem))
                if !others.isEmpty {
                    Text(others.map(\.shown).joined(separator: "  ·  ")).font(.subheadline.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityLabel(others.map(\.spoken).joined(separator: ", "))
                }
            }
            .padding(.vertical, 18)
            // A widget can't grow with its text.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(maxWidth: .infinity, alignment: .leading)
            PeekingTingkat(mood: mood, face: 46, faceScale: 0.85).frame(width: 142)
        }
        .padding(.horizontal, 18)
    }

    private func count(_ font: Font, left: Font) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let steps {
                Text(steps.whole).font(font)
                Text(mood == .reached ? "Goal reached" : "\((entry.goal - steps).whole) to go").font(left).foregroundStyle(.secondary)
            } else {
                Text("Steps").font(.headline)
                Text(entry.reading.problem).font(left).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }

    @ViewBuilder private var bar: some View {
        if let steps {
            Capsule().fill(Color(.systemFill)).frame(height: 7).overlay(alignment: .leading) {
                GeometryReader { track in
                    // Never shorter than it is tall, so the first steps still make a round end.
                    if steps > 0 { Capsule().fill(.tint).frame(width: max(track.size.width * min(steps / entry.goal, 1), 7)).widgetAccentable() }
                }
            }
        }
    }

    /// Distance and calories burned, leaving out what Health doesn't have.
    private var others: [(shown: String, spoken: String)] {
        let burned = entry.reading.burned
        return [
            entry.reading.figures?.distanceKm.map { ("\($0.kilometres) km", "Distance \($0.kilometres) km") },
            burned.kcal.map { ("\(burned.isEstimate ? "~" : "")\($0.whole) kcal", "Calories Burned \(burned.text)") },
        ].compactMap(\.self)
    }

    private var ring: some View {
        Gauge(value: min((steps ?? 0) / entry.goal, 1)) { EmptyView() }
            .gaugeStyle(.accessoryCircularCapacity)
            // Laid over, because the gauge makes its own label very small.
            .overlay {
                VStack(spacing: 0) {
                    Image(systemName: "figure.walk").font(.caption2)
                    Text(steps?.brief ?? "–").font(.headline)
                }
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 9)
            }
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Steps")
            .accessibilityValue(steps.map { "\($0.whole) of \(entry.goal.whole)" } ?? entry.reading.problem)
    }
}

private struct StepsSpoken: ViewModifier {
    var steps: Double?, goal: Double, problem: String

    func body(content: Content) -> some View {
        content.accessibilityElement(children: .ignore)
            .accessibilityLabel("Steps")
            .accessibilityValue(steps.map { "\($0.whole) of \(goal.whole). \(StepMood(steps: $0, goal: goal).words)" } ?? problem)
    }
}

/// The lid and face of the steps tingkat, looking in from the widget's bottom edge.
private struct PeekingTingkat: View {
    var mood: StepMood, face: Double, faceScale: Double

    var body: some View {
        VStack(spacing: 0) {
            TehTarikLid(mood: mood).overTin(mood)
            Tin(0) {
                // Longer than what shows, so its round corners stay below the edge.
                Color.clear.frame(height: face + 18).overlay(alignment: .top) { Face(mood: mood).scaleEffect(faceScale).frame(height: face) }
            }
            .padding(.bottom, -18)
        }
        .accessibilityHidden(true)
    }
}
