import CaltrackCore
import SwiftUI
import WidgetKit

@main
struct TingkatWidgets: WidgetBundle {
    var body: some Widget {
        StepsWidget()
        CaloriesBurnedWidget()
    }
}

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "steps", provider: TodayProvider()) { StepsView(entry: $0) }
            .configurationDisplayName("Steps").description("Today’s steps and how many are left to your goal.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryInline])
            .contentMarginsDisabled()
    }
}

struct CaloriesBurnedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "burned", provider: TodayProvider()) { BurnedView(entry: $0) }
            .configurationDisplayName("Calories Burned").description("Calories you’ve burned by moving today.")
            .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
    }
}

// MARK: When it's read

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (TodayEntry) -> Void) {
        if context.isPreview { return completion(.sample) }
        Task { completion(TodayEntry(date: .now, reading: await .now(), goal: StepGoalSignal.received())) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<TodayEntry>) -> Void) {
        Task { completion(.today(await .now(), goal: StepGoalSignal.received())) }
    }
}

struct TodayEntry: TimelineEntry {
    var date: Date
    var reading: Reading
    var goal = Settings.usualStepGoal

    /// What the widget gallery shows.
    static var sample: TodayEntry {
        let today = Day.key(), day = ActivityDay(date: today, steps: 7420, distanceKm: 5.3, calories: 236)
        return TodayEntry(date: .now, reading: .figures(ActivityGlance(week: [today: day], weightKg: nil, on: today)))
    }
}

extension Timeline where EntryType == TodayEntry {
    /// The figures now, and 0 from midnight in case iOS doesn't read again before then. It's asked to in 20 minutes, but decides itself.
    static func today(_ reading: Reading, goal: Double) -> Timeline {
        var entries = [TodayEntry(date: .now, reading: reading, goal: goal)]
        if case .figures(let figures) = reading, let midnight = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 0), matchingPolicy: .nextTime) {
            entries.append(TodayEntry(date: midnight, reading: .figures(figures.on(Day.key(for: midnight))), goal: goal))
        }
        return Timeline(entries: entries, policy: .after(.now.addingTimeInterval(20 * 60)))
    }
}
