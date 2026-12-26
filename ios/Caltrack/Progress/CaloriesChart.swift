import CaltrackCore
import Charts
import SwiftUI

/// Calories for each day against the goal. Holds the touch itself, so dragging doesn't redo the rest of Progress.
struct CaloriesChart: View {
    var summary: RangeSummary, goal: Double, today: DateKey
    @Binding var range: ProgressScreen.Range
    @State private var touched: Date?

    var body: some View {
        let axis = Self.axis(for: summary.days.map { roundHalfUp($0.food.calories) }, goal: goal)
        let day = touched.flatMap { date in summary.days.first { $0.date == Day.key(for: date) } }
        VStack(alignment: .leading, spacing: 16) {
            Picker("Range", selection: $range) { ForEach(ProgressScreen.Range.allCases, id: \.self) { Text("\($0.rawValue) Days") } }
                .pickerStyle(.segmented)
            VStack(alignment: .leading, spacing: 0) {
                Text(day.map { $0.date.name(today: today) } ?? "Daily Average").font(.subheadline).foregroundStyle(.secondary)
                Text(figure(for: day)).font(.largeTitle.bold())
            }
            .accessibilityElement(children: .combine)
            Chart {
                ForEach(summary.days, id: \.date) { d in
                    BarMark(x: .value("Day", d.date.date, unit: .day), y: .value("Calories", roundHalfUp(d.food.calories)))
                        .cornerRadius(range == .quarter ? 1 : 4)
                        .foregroundStyle(.tint).opacity(day == nil || day?.date == d.date ? 1 : 0.35)
                        .accessibilityLabel(d.date.name(today: today))
                        .accessibilityValue(d.logged ? "\(d.food.calories.whole) calories" : "Nothing logged")
                }
                RuleMark(y: .value("Goal", goal)).foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .goalLabel()
            }
            .chartYScale(domain: 0...axis[axis.count - 1])
            .chartYAxis { AxisMarks(values: axis) }
            .chartXAxis {
                if range == .week {
                    AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true) }
                } else {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel() }
                }
            }
            .chartXSelection(value: $touched)
            .frame(height: 200)
            // Larger labels would overlap. The figures above the chart grow in full.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .padding(.vertical, 8)
    }

    private func figure(for day: DaySummary?) -> String {
        if let day { return day.logged ? "\(day.food.calories.whole) kcal" : "Nothing logged" }
        return summary.loggedDays == 0 ? "Nothing logged" : "\(summary.average.calories.whole) kcal"
    }

    /// The web app's scale: every 500 kcal, or 1,000 above 3,000, and always clear of the goal line.
    static func axis(for calories: [Double], goal: Double) -> [Double] {
        let top = max(goal * 1.08, calories.max() ?? 0, 1)
        let step = max(top > 3000 ? 1000.0 : 500, (top / 8000).rounded(.up) * (top > 3000 ? 1000 : 500))
        return Array(stride(from: 0, through: (top / step).rounded(.up) * step, by: step))
    }
}
