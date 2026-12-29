import Foundation

// Steps and workouts read from Apple Health. They are only shown: never saved in the diary or its backups.

/// How the tingkat on Activity feels about today's steps. It reacts only to steps, never to food.
public enum StepMood: String, CaseIterable, Sendable {
    case asleep, awake, nearly, reached

    public init(steps: Double, goal: Double) {
        // From the count as shown, so the face never disagrees with the number.
        let steps = roundHalfUp(steps)
        self = goal > 0 && steps >= goal ? .reached : steps >= goal * 0.7 ? .nearly : steps >= goal * 0.3 ? .awake : .asleep
    }
}

/// One day's totals. An absent figure is one Health has nothing for, which isn't the same as 0.
public struct ActivityDay: Equatable, Sendable {
    public enum Burned: Equatable, Sendable { case recorded(Double), estimated(Double), needsWeight, missing }

    public var date: DateKey
    public var steps, distanceKm, calories: Double?

    public init(date: DateKey, steps: Double? = nil, distanceKm: Double? = nil, calories: Double? = nil) {
        self.date = date
        self.steps = steps
        self.distanceKm = distanceKm
        self.calories = calories
    }

    /// Health leaves the distance out until the day's first steps.
    public var distance: Double? { distanceKm ?? ((steps ?? 0) == 0 ? 0 : nil) }

    /// Health's own figure, or one worked out from the distance: walking takes about 0.5 kcal
    /// for each kilogram and kilometre, on top of what the body burns at rest.
    public func burned(weightKg: Double?) -> Burned {
        if let calories { return .recorded(calories) }
        guard let distance else { return .missing }
        if distance == 0 { return .recorded(0) }
        guard let weightKg else { return .needsWeight }
        return .estimated(distance * weightKg * 0.5)
    }
}

/// Today's figures as a widget shows them. A widget can't see the diary, and can't read Health while the phone is locked.
public struct ActivityGlance: Codable, Equatable, Sendable {
    public var date: DateKey
    public var steps, distanceKm: Double?
    /// Health's own calories, never an estimate.
    public var calories: Double?
    /// The latest weight in Health, for working out calories when it has none.
    public var weightKg: Double?

    /// From the last week's totals. A figure missing today is 0 if Health had one on another day, because the day has just
    /// begun. With none all week, there's nothing to read or the app isn't allowed to, so it stays missing.
    public init(week: [DateKey: ActivityDay], weightKg: Double?, on today: DateKey) {
        func figure(_ key: KeyPath<ActivityDay, Double?>) -> Double? {
            week[today]?[keyPath: key] ?? (week.values.contains { $0[keyPath: key] != nil } ? 0 : nil)
        }
        date = today
        steps = figure(\.steps)
        distanceKm = figure(\.distanceKm)
        // 0 would hide an estimate that the distance can give.
        calories = week[today]?.calories ?? ((week[today]?.distanceKm ?? 0) == 0 ? figure(\.calories) : nil)
        self.weightKg = weightKg
    }

    /// The same figures later on: unchanged that day, and starting from 0 on the next.
    public func on(_ day: DateKey) -> ActivityGlance {
        guard day != date else { return self }
        var new = self
        new.date = day
        new.steps = steps.map { _ in 0 }
        new.distanceKm = distanceKm.map { _ in 0 }
        new.calories = burned == .missing ? nil : 0
        return new
    }

    public var burned: ActivityDay.Burned {
        if calories == nil && distanceKm == nil { return .missing }
        return ActivityDay(date: date, steps: steps, distanceKm: distanceKm, calories: calories).burned(weightKg: weightKg)
    }
}

extension [ActivityDay] {
    /// Over the days Health has steps for, or nil if there are none.
    public var averageSteps: Double? {
        let counted = compactMap(\.steps)
        return counted.isEmpty ? nil : counted.reduce(0, +) / Double(counted.count)
    }
}

public struct Workout: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var start, end: Date
    /// The app that saved it.
    public var source: String
    public var distanceKm, calories: Double?

    public init(id: String, name: String, start: Date, end: Date, source: String, distanceKm: Double? = nil, calories: Double? = nil) {
        self.id = id
        self.name = name
        self.start = start
        self.end = end
        self.source = source
        self.distanceKm = distanceKm
        self.calories = calories
    }

    fileprivate var figures: Int { (distanceKm == nil ? 0 : 1) + (calories == nil ? 0 : 1) }

    /// Saved by two apps, with at least half of the longer one in common. A short run inside a long gym session stays.
    fileprivate func isSameSession(as other: Workout) -> Bool {
        guard source != other.source else { return false }
        let shared = min(end, other.end).timeIntervalSince(max(start, other.start))
        return shared > 0 && shared >= max(end.timeIntervalSince(start), other.end.timeIntervalSince(other.start)) / 2
    }
}

extension [Workout] {
    /// Newest first, with a session that two apps saved shown once: the copy with more figures, or else the longer one.
    public var withoutDuplicates: [Workout] {
        let best = stablySorted { ($0.figures, $0.end.timeIntervalSince($0.start)) > ($1.figures, $1.end.timeIntervalSince($1.start)) }
        return best.reduce(into: []) { kept, workout in
            if !kept.contains(where: workout.isSameSession) { kept.append(workout) }
        }
        .stablySorted { $0.start > $1.start }
    }
}

extension Settings {
    public static let usualStepGoal = 10_000.0
    public static let stepGoals = 500.0...100_000

    public var dailySteps: Double { stepGoal ?? Self.usualStepGoal }
}

extension AppData {
    /// The weigh-ins from Health worth adding: the first of each day, from the day it was connected, and never over one
    /// already logged. `seen` holds the days looked at before, so one that was deleted doesn't come back.
    public func newWeighIns(from health: [WeighIn], since start: DateKey, seen: Set<DateKey>) -> [WeighIn] {
        var taken = seen.union(weighIns.map(\.date))
        return health.filter { $0.date >= start && WeighIn.believable.contains($0.weightKg) && taken.insert($0.date).inserted }
    }
}
