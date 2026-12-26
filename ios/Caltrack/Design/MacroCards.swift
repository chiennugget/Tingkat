import SwiftUI

/// Protein, carbs and fat against their goals. Side by side, or stacked when text is very large.
struct MacroCards: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Eaten and goal in grams, in the order of `Macro.allCases`.
    var amounts: [(eaten: Double, goal: Double)]

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            ForEach(Array(zip(Macro.allCases, amounts)), id: \.0) { macro, amount in
                MacroCard(macro: macro, eaten: amount.eaten, goal: amount.goal, wide: typeSize.isAccessibilitySize)
            }
        }
    }
}

private struct MacroCard: View {
    var macro: Macro
    var eaten: Double
    var goal: Double
    var wide: Bool

    var body: some View {
        let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 7))
        layout {
            MacroRing(macro: macro, progress: goal > 0 ? eaten / goal : 0)
            VStack(alignment: wide ? .leading : .center, spacing: 0) {
                Text("\(Text(eaten.whole).font(.figure).foregroundStyle(.ink))\(Text(" / \(goal.whole) g").font(.detail).foregroundStyle(.mutedInk))")
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(macro.name).font(.detail).foregroundStyle(.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: wide ? .leading : .center)
        .card(padding: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(macro.name)
        .accessibilityValue("\(eaten.whole) of \(goal.whole) grams")
    }
}

struct MacroRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .callout) private var scale = 1.0

    var macro: Macro
    var progress: Double

    var body: some View {
        let size = 50 * min(scale, 1.7)
        let width = size / 10
        ZStack {
            Circle().fill(macro.softColor).padding(size * 0.17)
            Circle().stroke(.track, lineWidth: width)
            Circle()
                .trim(to: min(1, max(0, progress)))
                .stroke(macro.color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(progress > 0 ? 1 : 0)
            macro.icon.resizable().foregroundStyle(macro.iconColor).padding(size * 0.27)
        }
        .padding(width / 2)
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : .fill, value: progress)
        .accessibilityHidden(true)
    }
}
