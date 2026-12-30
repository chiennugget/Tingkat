import Foundation

extension Nutrients {
    /// A missing sugar or sodium figure stays missing if neither side has one. If only one side does, the sum is partial.
    public static func + (a: Nutrients, b: Nutrients) -> Nutrients {
        func sum(_ key: KeyPath<Nutrients, Double?>, _ partial: KeyPath<Nutrients, Bool?>) -> (Double?, Bool?) {
            if a[keyPath: key] == nil && b[keyPath: key] == nil { return (nil, nil) }
            /// Taking food away, such as chicken skin, can't leave a figure too low.
            func lacks(_ n: Nutrients) -> Bool { n[keyPath: partial] == true || n[keyPath: key] == nil && n.calories > 0 }
            return ((a[keyPath: key] ?? 0) + (b[keyPath: key] ?? 0), lacks(a) || lacks(b) ? true : nil)
        }
        let (sugar, partialSugar) = sum(\.sugar, \.partialSugar), (sodium, partialSodium) = sum(\.sodium, \.partialSodium)
        return Nutrients(
            calories: a.calories + b.calories, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat,
            sugar: sugar, sodium: sodium, partialSugar: partialSugar, partialSodium: partialSodium
        )
    }

    public static func * (n: Nutrients, factor: Double) -> Nutrients {
        Nutrients(
            calories: n.calories * factor, protein: n.protein * factor, carbs: n.carbs * factor, fat: n.fat * factor,
            sugar: n.sugar.map { $0 * factor }, sodium: n.sodium.map { $0 * factor }, partialSugar: n.partialSugar, partialSodium: n.partialSodium
        )
    }

    /// As it's logged: whole calories and milligrams, grams to one decimal place, and never below 0.
    public var rounded: Nutrients {
        Nutrients(
            calories: max(0, roundHalfUp(calories)), protein: max(0, round1(protein)), carbs: max(0, round1(carbs)), fat: max(0, round1(fat)),
            sugar: sugar.map { max(0, round1($0)) }, sodium: sodium.map { max(0, roundHalfUp($0)) },
            partialSugar: partialSugar, partialSodium: partialSodium
        )
    }

    /// True for the same numbers, or for something logged before sugar and sodium were kept that is otherwise the same.
    func isLogged(as n: Nutrients) -> Bool {
        if self == n { return true }
        return n.sugar == nil && n.sodium == nil && n == Nutrients(calories: calories, protein: protein, carbs: carbs, fat: fat)
    }

    /// Calories implied by the macros, for checking a quick add.
    public var caloriesFromMacros: Double {
        roundHalfUp(protein * 4 + carbs * 4 + fat * 9)
    }
}

extension FoodEntry {
    public var total: Nutrients { nutrients * servings }
}

extension Sequence<FoodEntry> {
    public var total: Nutrients { reduce(.zero) { $0 + $1.total } }

    /// Which figures are missing, or only cover part of a food, and for how many. Nil when they're all there.
    public var missingFigures: String? {
        func noSugar(_ entry: FoodEntry) -> Bool { entry.nutrients.sugar == nil || entry.nutrients.partialSugar == true }
        func noSodium(_ entry: FoodEntry) -> Bool { entry.nutrients.sodium == nil || entry.nutrients.partialSodium == true }
        let sugar = count(where: noSugar), sodium = count(where: noSodium)
        let all = count { _ in true }, foods = "\(all) \(all == 1 ? "food" : "foods")"
        switch (sugar, sodium) {
        case (0, 0): return nil
        case (_, 0): return "Full sugar figures are missing for \(sugar) of \(foods)."
        case (0, _): return "Full sodium figures are missing for \(sodium) of \(foods)."
        case _ where allSatisfy { noSugar($0) == noSodium($0) }: return "Full sugar and sodium figures are missing for \(sugar) of \(foods)."
        default: return "Full sugar figures are missing for \(sugar) of \(foods), and sodium for \(sodium)."
        }
    }
}

public struct DaySummary: Equatable, Sendable {
    public var date: DateKey
    public var food: Nutrients
    public var goal: Double
    public var remaining: Double
    public var logged: Bool
}

extension AppData {
    public func entries(on day: DateKey, slot: MealSlot? = nil) -> [FoodEntry] {
        entries.filter { $0.date == day && (slot == nil || $0.slot == slot) }
    }

    public func summary(of day: DateKey) -> DaySummary {
        let eaten = entries(on: day)
        let food = eaten.total
        let goal = settings.goals.calories
        return DaySummary(date: day, food: food, goal: goal, remaining: goal - food.calories, logged: !eaten.isEmpty)
    }

    /// Days in a row with food logged. Today doesn't break it until the day is over.
    public func loggingStreak(on today: DateKey) -> Int {
        let logged = Set(entries.map(\.date))
        var day = logged.contains(today) ? today : Day.adding(-1, to: today)
        var streak = 0
        while logged.contains(day) {
            streak += 1
            day = Day.adding(-1, to: day)
        }
        return streak
    }

    /// Average over the logged days only, or nil if there are none.
    public func averageCalories(days: Int, endingAt end: DateKey) -> Double? {
        let logged = loggedDays(days, endingAt: end)
        return logged.isEmpty ? nil : logged.reduce(0) { $0 + $1.food.calories } / Double(logged.count)
    }

    func loggedDays(_ count: Int, endingAt end: DateKey) -> [DaySummary] {
        Day.last(count, endingAt: end).map(summary(of:)).filter(\.logged)
    }
}

// MARK: Weight

public enum Weight {
    static let kgPerLb = 0.45359237

    /// For display, to one decimal place.
    public static func display(_ kg: Double, in unit: Settings.WeightUnit) -> Double {
        round1(unit == .lb ? kg / kgPerLb : kg)
    }

    public static func kg(from value: Double, in unit: Settings.WeightUnit) -> Double {
        unit == .lb ? value * kgPerLb : value
    }
}

public struct TrendPoint: Equatable, Sendable {
    public var date: DateKey
    public var weight: Double
    public var trend: Double
}

extension AppData {
    /// Weigh-ins with day-to-day water changes smoothed out. A gap of n days counts as n days of
    /// smoothing, so a few weigh-ins move the trend as far as daily ones would.
    public var weightTrend: [TrendPoint] {
        var points: [TrendPoint] = []
        for w in weighIns.stablySorted(by: { $0.date < $1.date }) {
            var trend = w.weightKg
            if let last = points.last {
                let days = max(1, Day.between(last.date, w.date))
                trend = last.trend + (1 - pow(1 - 0.1, Double(days))) * (w.weightKg - last.trend)
            }
            points.append(TrendPoint(date: w.date, weight: w.weightKg, trend: trend))
        }
        return points
    }
}

// MARK: Goals

extension Profile {
    public static let kcalPerKg = 7700.0

    var activityFactor: Double {
        switch activity {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .active: 1.725
        case .veryActive: 1.9
        }
    }

    /// Calories used at rest (Mifflin-St Jeor).
    public func restingCalories(weightKg: Double) -> Double {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * age
        return sex == .male ? base + 5 : base - 161
    }

    public func maintenanceCalories(weightKg: Double) -> Double {
        restingCalories(weightKg: weightKg) * activityFactor
    }

    /// The daily goal that gives this profile's weekly rate, never below 1,500 (male) or 1,200 (female).
    public func calorieGoal(maintenance: Double) -> Double {
        let change = ratePerWeekKg * Self.kcalPerKg / 7
        let raw = switch goal {
        case .lose: maintenance - change
        case .maintain: maintenance
        case .gain: maintenance + change
        }
        return max(sex == .male ? 1500 : 1200, roundHalfUp(raw / 10) * 10)
    }

    /// Protein by body weight, a quarter of calories from fat, and carbs for the rest.
    public func suggestedGoals(weightKg: Double, waterMl: Double = 2500) -> Goals {
        let calories = calorieGoal(maintenance: maintenanceCalories(weightKg: weightKg))
        let protein = roundHalfUp(weightKg * (goal == .lose ? 2.0 : 1.8))
        let fat = roundHalfUp(calories * 0.25 / 9)
        let carbs = max(0, roundHalfUp((calories - protein * 4 - fat * 9) / 4))
        return Goals(calories: calories, protein: protein, carbs: carbs, fat: fat, waterMl: waterMl)
    }

    /// Kilograms a week, always positive, from eating `calories` a day.
    public static func weeklyRate(maintenance: Double, eating calories: Double) -> Double {
        abs(maintenance - calories) * 7 / kcalPerKg
    }
}
