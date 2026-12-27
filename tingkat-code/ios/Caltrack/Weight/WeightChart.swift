import CaltrackCore
import Charts
import SwiftUI

struct WeightChart: View {
    enum Range: String, CaseIterable {
        case month = "30 Days", quarter = "90 Days", year = "1 Year", all = "All"
        var days: Int? { switch self { case .month: 30; case .quarter: 90; case .year: 365; case .all: nil } }
    }

    var trend: [TrendPoint], goalKg: Double?, unit: Settings.WeightUnit, today: DateKey
    @State private var range = Range.quarter
    @State private var touched: Date?

    var body: some View {
        let start = range.days.map { Day.adding(-$0, to: today) }
        let points = trend.filter { start == nil || $0.date >= start! }
        VStack(alignment: .leading, spacing: 16) {
            Picker("Range", selection: $range) { ForEach(Range.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
            heading(points)
            if points.count > 1 { chart(points) } else {
                Text("Your chart starts with two weigh-ins in this range.").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .padding(.vertical, 8)
    }

    /// The trend now, or on the day being touched.
    private func heading(_ points: [TrendPoint]) -> some View {
        let touchedPoint = point(at: touched, in: points)
        let shown = touchedPoint ?? trend[trend.count - 1]
        return VStack(alignment: .leading, spacing: 0) {
            Text("Trend Weight").font(.subheadline).foregroundStyle(.secondary)
            Text(unit.text(shown.trend)).font(.largeTitle.bold())
            Group {
                if let p = touchedPoint { Text("\(p.date.name(today: today)), weighed \(unit.text(p.weight))") }
                else if let first = points.first, points.count > 1 { Text("\(unit.change(shown.trend - first.trend)) since \(first.date.short(today: today))") }
                else { Text(shown.date.name(today: today)) }
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    private func point(at date: Date?, in points: [TrendPoint]) -> TrendPoint? {
        guard let date else { return nil }
        return points.min { abs($0.date.date.timeIntervalSince(date)) < abs($1.date.date.timeIntervalSince(date)) }
    }

    private func chart(_ points: [TrendPoint]) -> some View {
        let shown = points.map { (date: $0.date.date, weight: Weight.display($0.weight, in: unit), trend: Weight.display($0.trend, in: unit)) }
        let goal = goalKg.map { Weight.display($0, in: unit) }
        let axis = Self.axis(for: shown.flatMap { [$0.weight, $0.trend] }, goal: goal)
        return Chart {
            if let goal, goal > axis[0], goal < axis[axis.count - 1] {
                RuleMark(y: .value("Goal", goal)).foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .goalLabel()
            }
            ForEach(shown, id: \.date) { p in
                PointMark(x: .value("Day", p.date), y: .value("Weight", p.weight)).symbolSize(18).foregroundStyle(Color(.systemGray2))
                    .accessibilityLabel(p.date.formatted(date: .abbreviated, time: .omitted))
                    .accessibilityValue("Weighed \(p.weight.typed), trend \(p.trend.typed) \(unit.rawValue)")
            }
            ForEach(shown, id: \.date) { p in
                LineMark(x: .value("Day", p.date), y: .value("Trend", p.trend))
                    .interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            if let p = point(at: touched, in: points) {
                RuleMark(x: .value("Day", p.date.date)).foregroundStyle(Color(.systemGray3)).lineStyle(StrokeStyle(lineWidth: 1))
                PointMark(x: .value("Day", p.date.date), y: .value("Trend", Weight.display(p.trend, in: unit))).symbolSize(80).foregroundStyle(.tint)
            }
        }
        .chartYScale(domain: axis[0]...axis[axis.count - 1])
        .chartYAxis { AxisMarks(values: axis) }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel() } }
        .chartXSelection(value: $touched)
        .frame(height: 220)
        // Larger labels would overlap. The figures above the chart grow in full.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// The web app's scale: whole numbers 1, 2 or 5 apart. A goal far from the data is left off, as it would flatten the line.
    static func axis(for values: [Double], goal: Double?) -> [Double] {
        guard var low = values.min(), var high = values.max() else { return [0, 1] }
        if let goal, goal >= low - 2, goal <= high + 2 { (low, high) = (min(low, goal), max(high, goal)) }
        (low, high) = (low - 0.5, high + 0.5)
        let step = high - low <= 6 ? 1.0 : high - low <= 14 ? 2 : max(5, ((high - low) / 40).rounded(.up) * 5)
        return Array(stride(from: (low / step).rounded(.down) * step, through: (high / step).rounded(.up) * step, by: step))
    }
}
