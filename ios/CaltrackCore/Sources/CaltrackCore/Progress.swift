import Foundation

/// The figures on Progress for the last 7, 30 or 90 days. Averages are over logged days only.
public struct RangeSummary: Equatable, Sendable {
    public struct Meal: Equatable, Sendable {
        public var slot: MealSlot
        public var calories: Double
        /// Of the average day, from 0 to 1.
        public var share: Double
    }

    /// Every day, oldest first, logged or not.
    public var days: [DaySummary]
    public var loggedDays: Int
    public var average: Nutrients
    /// Logged days at or under the goal.
    public var daysOnTarget: Int
    public var meals: [Meal]
    /// Change in trend weight, or nil without two weigh-ins to compare.
    public var weightChangeKg: Double?
}

extension AppData {
    public func rangeSummary(days count: Int, endingAt end: DateKey) -> RangeSummary {
        let keys = Day.last(count, endingAt: end)
        let start = keys.first ?? end
        // Grouped once, so 90 days doesn't mean reading the whole diary 90 times.
        let byDay = Dictionary(grouping: entries.filter { $0.date >= start && $0.date <= end }, by: \.date)
        let goal = settings.goals.calories
        let days = keys.map { day in
            let eaten = byDay[day] ?? []
            let food = eaten.total
            return DaySummary(date: day, food: food, goal: goal, remaining: goal - food.calories, logged: !eaten.isEmpty)
        }
        let logged = days.filter(\.logged)
        let share = 1 / Double(max(1, logged.count))
        let eaten = byDay.values.joined()
        let bySlot = MealSlot.allCases.map { slot in (slot, eaten.filter { $0.slot == slot }.total.calories * share) }
        let whole = bySlot.reduce(0) { $0 + $1.1 }
        return RangeSummary(
            days: days, loggedDays: logged.count,
            average: logged.reduce(.zero) { $0 + $1.food } * share,
            daysOnTarget: logged.count { $0.remaining >= 0 },
            meals: bySlot.map { .init(slot: $0.0, calories: $0.1, share: whole > 0 ? $0.1 / whole : 0) },
            weightChangeKg: weightChange(from: Day.adding(-count, to: end), orFirstFrom: start)
        )
    }

    /// Measured from the last trend point on or before `day`, or else the first one in the range.
    private func weightChange(from day: DateKey, orFirstFrom start: DateKey) -> Double? {
        let trend = weightTrend
        guard let last = trend.last, let base = trend.last(where: { $0.date <= day }) ?? trend.first(where: { $0.date >= start }),
              base.date != last.date else { return nil }
        return last.trend - base.trend
    }

    /// Change in trend weight over the week before the latest weigh-in.
    public var weightChangeThisWeek: Double? {
        let trend = weightTrend
        guard let last = trend.last, let base = trend.last(where: { $0.date <= Day.adding(-7, to: last.date) }) else { return nil }
        return last.trend - base.trend
    }
}

// MARK: Spreadsheets

extension AppData {
    /// Same columns as the web app's export.
    public var diaryCSV: String {
        let rows = entries.stablySorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }.map { e in
            let n = e.total
            return [e.date, e.slot.rawValue, Self.quoted(e.name), Self.plain(e.servings), Self.plain(roundHalfUp(n.calories)),
                    Self.plain(round1(n.protein)), Self.plain(round1(n.carbs)), Self.plain(round1(n.fat))]
        }
        return Self.csv([["date", "meal", "name", "servings", "calories", "protein_g", "carbs_g", "fat_g"]] + rows)
    }

    public var weightCSV: String {
        let rows = weighIns.stablySorted { $0.date < $1.date }.map { [$0.date, Self.plain(round1($0.weightKg)), Self.quoted($0.note ?? "")] }
        return Self.csv([["date", "weight_kg", "note"]] + rows)
    }

    private static func csv(_ rows: [[String]]) -> String { rows.map { $0.joined(separator: ",") }.joined(separator: "\n") }
    private static func quoted(_ text: String) -> String { "\"\(text.replacing("\"", with: "\"\""))\"" }
    /// "2", not "2.0", and never with a decimal comma.
    private static func plain(_ n: Double) -> String { n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n) }
}
