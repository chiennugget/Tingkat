import Foundation

public enum ImportError: Error, Equatable, LocalizedError {
    case notJSON, unrecognised, newerVersion

    public var errorDescription: String? {
        switch self {
        case .notJSON: "This file is damaged or isn't a Caltrack backup."
        case .unrecognised: "Unrecognised backup format"
        case .newerVersion: "This backup is from a newer version of the app"
        }
    }
}

extension AppData {
    /// Reads a diary from this phone, a backup file or the cloud, upgrading old versions.
    /// Follows the web app's rules: a damaged row is repaired or skipped and never blocks the rest.
    public init(importing json: Data) throws(ImportError) {
        guard let parsed = try? JSONSerialization.jsonObject(with: json, options: .fragmentsAllowed) else { throw .notJSON }
        guard let file = parsed as? [String: Any], let version = Self.number(file["version"]), version >= 1 else { throw .unrecognised }
        guard version <= Double(Self.currentVersion) else { throw .newerVersion }

        self.init()
        entries = Self.rows(file["entries"], Self.entry)
        savedMeals = Self.rows(file["savedMeals"], Self.savedMeal)
        exercise = Self.rows(file["exercise"], Self.exercise)
        // One weigh-in per day. A repeated day keeps its first place in the list and its last value.
        for weighIn in Self.rows(file["weighIns"], Self.weighIn) {
            if let i = weighIns.firstIndex(where: { $0.date == weighIn.date }) { weighIns[i] = weighIn } else { weighIns.append(weighIn) }
        }
        for (day, amount) in file["water"] as? [String: Any] ?? [:] where Day.isKey(day) {
            let ml = Self.repaired(amount)
            if ml > 0 { water[day] = ml }
        }
        settings = Self.settings(file["settings"] as? [String: Any] ?? [:])
        if version == 1 {
            // Version 2 added `meta`. Anyone with version 1 data was already using the app.
            meta.onboarded = true
        } else if let m = file["meta"] as? [String: Any] {
            meta.onboarded = Self.isTrue(m["onboarded"])
            meta.lastBackupAt = Self.number(m["lastBackupAt"])
            meta.backupReminderDismissedAt = Self.number(m["backupReminderDismissedAt"])
        }
    }

    // MARK: Rows

    private static func rows<T>(_ value: Any?, _ read: ([String: Any]) -> T?) -> [T] {
        (value as? [Any] ?? []).compactMap { ($0 as? [String: Any]).flatMap(read) }
    }

    private static func entry(_ o: [String: Any]) -> FoodEntry? {
        guard let date = day(o["date"]), let slot = choice(o["slot"], MealSlot.self) else { return nil }
        let servings = repaired(o["servings"], or: 1)
        let name = (o["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return FoodEntry(
            id: o["id"] as? String ?? newID(),
            date: date,
            slot: slot,
            name: name.isEmpty ? "Food" : name,
            nutrients: nutrients(o["nutrients"]),
            servings: servings > 0 ? servings : 1,
            servingLabel: o["servingLabel"] as? String,
            source: choice(o["source"], FoodEntry.Source.self) ?? .quick,
            savedMealId: o["savedMealId"] as? String,
            barcode: o["barcode"] as? String,
            origin: choice(o["origin"], FoodEntry.Origin.self),
            createdAt: repaired(o["createdAt"])
        )
    }

    private static func savedMeal(_ o: [String: Any]) -> SavedMeal? {
        guard let name = o["name"] as? String, !name.isEmpty else { return nil }
        return SavedMeal(
            id: o["id"] as? String ?? newID(),
            name: name,
            nutrients: nutrients(o["nutrients"]),
            servingLabel: o["servingLabel"] as? String,
            barcode: o["barcode"] as? String,
            useCount: repaired(o["useCount"]),
            lastUsed: number(o["lastUsed"]),
            createdAt: repaired(o["createdAt"])
        )
    }

    private static func weighIn(_ o: [String: Any]) -> WeighIn? {
        let kg = repaired(o["weightKg"])
        guard let date = day(o["date"]), kg > 0 else { return nil }
        return WeighIn(date: date, weightKg: kg, note: o["note"] as? String)
    }

    private static func exercise(_ o: [String: Any]) -> ExerciseEntry? {
        guard let date = day(o["date"]) else { return nil }
        let name = o["name"] as? String ?? ""
        return ExerciseEntry(
            id: o["id"] as? String ?? newID(),
            date: date,
            name: name.isEmpty ? "Exercise" : name,
            calories: repaired(o["calories"]),
            minutes: number(o["minutes"]),
            createdAt: number(o["createdAt"])
        )
    }

    private static func nutrients(_ value: Any?) -> Nutrients {
        let o = value as? [String: Any] ?? [:]
        return Nutrients(calories: repaired(o["calories"]), protein: repaired(o["protein"]), carbs: repaired(o["carbs"]), fat: repaired(o["fat"]))
    }

    /// Unlike the web app, an unusable setting falls back to its default here instead of being kept.
    private static func settings(_ o: [String: Any]) -> Settings {
        var s = Settings()
        s.weightUnit = choice(o["weightUnit"], Settings.WeightUnit.self) ?? s.weightUnit
        s.waterUnit = choice(o["waterUnit"], Settings.WaterUnit.self) ?? s.waterUnit
        if let g = o["goals"] as? [String: Any] {
            s.goals = Goals(
                calories: number(g["calories"]) ?? s.goals.calories,
                protein: number(g["protein"]) ?? s.goals.protein,
                carbs: number(g["carbs"]) ?? s.goals.carbs,
                fat: number(g["fat"]) ?? s.goals.fat,
                waterMl: number(g["waterMl"]) ?? s.goals.waterMl
            )
        }
        if let p = o["profile"] as? [String: Any],
           let sex = choice(p["sex"], Profile.Sex.self),
           let age = number(p["age"]),
           let height = number(p["heightCm"]),
           let activity = choice(p["activity"], Profile.Activity.self),
           let goal = choice(p["goal"], Profile.Goal.self),
           let rate = number(p["ratePerWeekKg"]) {
            s.profile = Profile(sex: sex, age: age, heightCm: height, activity: activity, goal: goal, ratePerWeekKg: rate, goalWeightKg: number(p["goalWeightKg"]))
        }
        return s
    }

    // MARK: Values

    private static func day(_ value: Any?) -> DateKey? {
        (value as? String).flatMap { Day.isKey($0) ? $0 : nil }
    }

    private static func choice<T: RawRepresentable>(_ value: Any?, _: T.Type) -> T? where T.RawValue == String {
        (value as? String).flatMap(T.init(rawValue:))
    }

    private static func isTrue(_ value: Any?) -> Bool {
        isBool(value) && value as? Bool == true
    }

    /// JSONSerialization hands back true and false as numbers too, so they need telling apart.
    private static func isBool(_ value: Any?) -> Bool {
        value.map { CFGetTypeID($0 as CFTypeRef) == CFBooleanGetTypeID() } ?? false
    }

    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, !isBool(value), n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }

    /// A number, or the number at the start of some text ("120.5kcal"), or the fallback.
    private static func repaired(_ value: Any?, or fallback: Double = 0) -> Double {
        if let n = number(value) { return n }
        guard let text = value as? String,
              let match = text.trimmingCharacters(in: .whitespacesAndNewlines).prefixMatch(of: /[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?/),
              let n = Double(match.output.0), n.isFinite
        else { return fallback }
        return n
    }
}
