import CaltrackCore
import SwiftUI
import WidgetKit

/// The day as a tiffin carrier: the handle fills with calories and each tier is a macro.
struct Tingkat: View {
    var total: Nutrients, goals: Goals
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .title) private var scaledArch = 112.0

    var body: some View {
        let large = size > .xLarge, arch = min(scaledArch, 190)
        let fraction = goals.calories > 0 ? min(total.calories / goals.calories, 1) : 0
        VStack(spacing: 16) {
            VStack(spacing: 0) {
                Group {
                    if large { remaining } else {
                        HStack(alignment: .lastTextBaseline, spacing: 10) {
                            figure(total.calories, "Eaten")
                            remaining.layoutPriority(1)
                            figure(goals.calories, "Goal")
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 12)
                .frame(maxWidth: .infinity, minHeight: arch, alignment: .bottom)
                Tiers(amounts: total, goals: goals)
            }
            .carried(arch: arch, fraction: fraction)
            if large {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("Eaten", value: "\(total.calories.whole) kcal")
                    LabeledContent("Goal", value: "\(goals.calories.whole) kcal")
                }
            }
        }
        .monospacedDigit()
        .padding(.vertical, 8)
    }

    private var remaining: some View {
        // From the rounded figures beside it, so the three always add up.
        let left = roundHalfUp(goals.calories) - roundHalfUp(total.calories)
        return VStack(spacing: 0) {
            Text("\(left < 0 ? "+" : "")\(abs(left).whole)").font(.largeTitle.bold()).contentTransition(.numericText())
                .foregroundStyle(left < 0 ? .over : .primary)
            Text(left < 0 ? "Over" : "Remaining").font(.subheadline).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(abs(left).whole) calories \(left < 0 ? "over" : "remaining")")
    }

    private func figure(_ value: Double, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value.whole).font(.title3.weight(.semibold)).contentTransition(.numericText())
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value.whole) calories")
    }
}

/// The lid and its three macro tiers. Progress shows them on their own for average days.
struct Tiers: View {
    var amounts: Nutrients, goals: Goals

    var body: some View {
        VStack(spacing: 0) {
            Lid(color: Color(.systemGray4), knob: Color(.systemGray3))
            ForEach(Macro.allCases, id: \.self) { macro in
                Tier(macro: macro, eaten: macro.amount(in: amounts), goal: macro.goal(in: goals))
            }
        }
        .monospacedDigit()
    }
}

struct Lid: View {
    var color: Color, knob: Color

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(knob).frame(width: 40, height: 7)
            UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16).fill(color).frame(height: 16).padding(.horizontal, 10)
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Puts the tins and the figures above them, `arch` high, inside a handle filled to `fraction`.
    func carried(arch: Double, fraction: Double) -> some View { modifier(Carrier(arch: arch, fraction: fraction)) }
}

private struct Carrier: ViewModifier {
    var arch: Double, fraction: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.widgetRenderingMode) private var mode
    private let rail = 8.0

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, rail + 6).padding(.top, rail + 4)
            .background {
                let stroke = StrokeStyle(lineWidth: rail, lineCap: .round, lineJoin: .round)
                ZStack {
                    Handle(top: arch + 14).stroke(Color(.systemFill), style: stroke)
                    if fraction > 0 { Handle(top: arch + 14).trim(from: 0, to: fraction).stroke(.tint, style: stroke).widgetAccentable() }
                }
                .padding(rail / 2)
                .overlay(alignment: .bottom) { clips }
                .animation(reduceMotion ? nil : .state, value: fraction)
                .accessibilityHidden(true)
            }
    }

    /// What holds the handle to the bottom tier.
    private var clips: some View {
        HStack {
            ForEach(0..<2) { n in
                if n == 1 { Spacer() }
                RoundedRectangle(cornerRadius: 3).fill(mode.isPlain ? .primary.opacity(0.4) : Color(.systemGray3)).frame(width: rail + 9, height: 10)
            }
        }
        .padding(.bottom, Handle.end - 5)
    }
}

/// Up the left side, over a rounded top, down the right side.
private struct Handle: Shape {
    /// How far above the base it stops.
    static let end = 21.0
    var top: Double

    func path(in r: CGRect) -> Path {
        let y = r.minY + min(top, r.height * 0.6), k = 0.66
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY - Self.end))
            p.addLine(to: CGPoint(x: r.minX, y: y))
            p.addCurve(to: CGPoint(x: r.midX, y: r.minY), control1: CGPoint(x: r.minX, y: y - (y - r.minY) * k), control2: CGPoint(x: r.midX - r.width / 2 * k, y: r.minY))
            p.addCurve(to: CGPoint(x: r.maxX, y: y), control1: CGPoint(x: r.midX + r.width / 2 * k, y: r.minY), control2: CGPoint(x: r.maxX, y: y - (y - r.minY) * k))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - Self.end))
        }
    }
}

private struct Tier: View {
    var macro: Macro, eaten: Double, goal: Double
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var height = 42.0

    var body: some View {
        let fraction = goal > 0 ? min(eaten / goal, 1) : 0
        let radius = macro == .fat ? 18.0 : 9.0, stacked = size.isAccessibilitySize
        VStack(spacing: 0) {
            // The lip each tier rests on.
            Capsule().fill(macro.color).frame(height: 3)
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
            layout {
                Text(macro.rawValue)
                if !stacked { Spacer(minLength: 8) }
                Text("\(Text(eaten.whole).fontWeight(.semibold)) \(Text("/ \(goal.whole)g").foregroundStyle(.primary.opacity(0.85)))")
            }
            .font(.subheadline).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 14).padding(.vertical, stacked ? 8 : 0)
            .frame(maxWidth: .infinity, minHeight: stacked ? 0 : height, alignment: .leading)
            .background(alignment: .leading) {
                GeometryReader { space in macro.color.opacity(0.38).frame(width: space.size.width * fraction) }
            }
            .background(Color(.tertiarySystemFill))
            .clipShape(.rect(bottomLeadingRadius: radius, bottomTrailingRadius: radius))
            .padding(.horizontal, 3)
        }
        .animation(reduceMotion ? nil : .state, value: fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(macro.rawValue)
        .accessibilityValue("\(eaten.whole) of \(goal.whole) grams")
    }
}
