import Foundation

public struct WeekBudget: Equatable, Sendable {
    /// For the days that count: logged past days, today and the rest of the week.
    public var budget: Double
    public var eaten: Double
    public var remaining: Double
    /// From the given day to Sunday, including both.
    public var daysLeft: Int
    /// What to average on each remaining day, today included, to land on budget.
    public var perDayLeft: Double
    public var skippedDays: Int
}

public struct MaintenanceEstimate: Equatable, Sendable {
    public var calories: Double
    public var averageIntake: Double
    /// Negative when losing.
    public var kgPerWeek: Double
    public var loggedDays: Int
    public var spanDays: Int
}

public struct GoalProjection: Equatable, Sendable {
    public var date: DateKey
    public var weeks: Double
    public var kgPerWeek: Double
    public var remainingKg: Double
}

extension AppData {
    /// The daily goal seen over a Monday-to-Sunday week. Past days with nothing logged are left out,
    /// so forgetting to log doesn't look like not eating.
    public func weekBudget(on date: DateKey) -> WeekBudget {
        let week = Day.week(of: date)
        var budget = 0.0, eaten = 0.0, eatenBefore = 0.0
        var skipped = 0
        for day in week {
            let s = summary(of: day)
            if day < date && !s.logged {
                skipped += 1
                continue
            }
            budget += s.goal
            eaten += s.food.calories
            if day < date { eatenBefore += s.food.calories }
        }
        let daysLeft = week.count { $0 >= date }
        return WeekBudget(
            budget: budget, eaten: eaten, remaining: budget - eaten, daysLeft: daysLeft,
            perDayLeft: max(0, roundHalfUp((budget - eatenBefore) / Double(daysLeft))), skippedDays: skipped
        )
    }

    /// Real maintenance, from what was eaten and how the trend weight moved. Needs 3 weigh-ins
    /// at least 14 days apart and 10 logged days; with less, the noise is bigger than the answer.
    public func maintenanceEstimate(endingAt end: DateKey, days: Int = 28) -> MaintenanceEstimate? {
        let start = Day.adding(-(days - 1), to: end)
        let trend = weightTrend.filter { $0.date >= start && $0.date <= end }
        guard trend.count >= 3 else { return nil }
        let span = Day.between(trend[0].date, trend[trend.count - 1].date)
        let logged = loggedDays(days, endingAt: end)
        guard span >= 14, logged.count >= 10 else { return nil }
        let intake = logged.reduce(0) { $0 + $1.food.calories } / Double(logged.count)
        let kgPerDay = slope(trend)
        return MaintenanceEstimate(
            calories: roundHalfUp((intake - kgPerDay * Profile.kcalPerKg) / 10) * 10,
            averageIntake: roundHalfUp(intake), kgPerWeek: kgPerDay * 7, loggedDays: logged.count, spanDays: span
        )
    }

    /// When the trend weight reaches the goal at the last 4 weeks' pace. Nil without a goal or enough
    /// data, when the trend is flat or going the wrong way, or when it's over 3 years off.
    public func goalProjection(on end: DateKey) -> GoalProjection? {
        guard let goal = settings.profile?.goalWeightKg, goal != 0 else { return nil }
        let series = weightTrend.filter { $0.date <= end }
        let start = Day.adding(-27, to: end)
        let recent = series.filter { $0.date >= start }
        guard let current = series.last, recent.count >= 3, Day.between(recent[0].date, current.date) >= 10 else { return nil }
        let remaining = goal - current.trend
        let kgPerDay = slope(recent)
        guard abs(remaining) >= 0.1, kgPerDay * remaining > 0, abs(kgPerDay * 7) >= 0.05 else { return nil }
        let days = (remaining / kgPerDay).rounded(.up)
        guard days <= 3 * 365 else { return nil }
        return GoalProjection(date: Day.adding(Int(days), to: current.date), weeks: days / 7, kgPerWeek: kgPerDay * 7, remainingKg: remaining)
    }

    /// Best-fit change in trend weight, in kg a day.
    private func slope(_ points: [TrendPoint]) -> Double {
        let xs = points.map { Double(Day.between(points[0].date, $0.date)) }
        let meanX = xs.reduce(0, +) / Double(xs.count)
        let meanY = points.reduce(0) { $0 + $1.trend } / Double(points.count)
        var top = 0.0, bottom = 0.0
        for (x, p) in zip(xs, points) {
            top += (x - meanX) * (p.trend - meanY)
            bottom += (x - meanX) * (x - meanX)
        }
        return bottom == 0 ? 0 : top / bottom
    }
}

// MARK: Faster logging

public struct FoodSuggestion: Equatable, Sendable {
    /// The latest time it was logged.
    public var entry: FoodEntry
    public var slotCount: Int
    public var totalCount: Int
}

public struct PastMeal: Hashable, Identifiable, Sendable {
    public var id: String { "\(date) \(slot.rawValue)" }
    public var date: DateKey
    public var slot: MealSlot
    public var entries: [FoodEntry]
    public var calories: Double

    /// As it would be logged again today.
    public var current: PastMeal {
        var new = self
        new.entries = entries.map(\.current)
        new.calories = new.entries.total.calories
        return new
    }
}

extension FoodEntry {
    /// The same name and calories count as the same food.
    public var foodKey: String {
        "\(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(roundHalfUp(nutrients.calories))"
    }
}

extension AppData {
    /// Different foods you've logged, newest first, with how often each was in `slot`.
    public func recentFoods(for slot: MealSlot, limit: Int = 40) -> [FoodSuggestion] {
        var foods: [FoodSuggestion] = []
        var positions: [String: Int] = [:]
        for entry in entries.stablySorted(by: { $0.createdAt > $1.createdAt }) {
            let inSlot = entry.slot == slot ? 1 : 0
            if let i = positions[entry.foodKey] {
                foods[i].totalCount += 1
                foods[i].slotCount += inSlot
            } else {
                positions[entry.foodKey] = foods.count
                foods.append(FoodSuggestion(entry: entry, slotCount: inSlot, totalCount: 1))
            }
        }
        return Array(foods.prefix(limit))
    }

    /// Foods logged at least twice for this meal, most often first.
    public func usualFoods(for slot: MealSlot, limit: Int = 5) -> [FoodSuggestion] {
        let usual = recentFoods(for: slot, limit: .max)
            .filter { $0.slotCount >= 2 }
            .stablySorted { ($0.slotCount, $0.entry.createdAt) > ($1.slotCount, $1.entry.createdAt) }
        return Array(usual.prefix(limit))
    }

    /// Whole meals of 2 or more items to log again, newest first, leaving out repeats.
    public func recentMeals(before day: DateKey, days: Int = 21, limit: Int = 8) -> [PastMeal] {
        struct Key: Hashable { var date: DateKey, slot: MealSlot }
        let start = Day.adding(-days, to: day)
        let groups = Dictionary(grouping: entries.filter { $0.date >= start && $0.date <= day }) { Key(date: $0.date, slot: $0.slot) }
        var seen: Set<[String]> = []
        var meals: [PastMeal] = []
        // Within a day the web app orders meals by name, last letter first.
        for (key, items) in groups.sorted(by: { ($0.key.date, $0.key.slot.rawValue) > ($1.key.date, $1.key.slot.rawValue) }) where items.count >= 2 {
            guard seen.insert(items.map(\.foodKey).sorted()).inserted else { continue }
            meals.append(PastMeal(date: key.date, slot: key.slot, entries: items.stablySorted { $0.createdAt < $1.createdAt }, calories: items.total.calories))
            if meals.count == limit { break }
        }
        return meals
    }
}
