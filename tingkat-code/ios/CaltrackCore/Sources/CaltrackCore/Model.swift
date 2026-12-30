import Foundation

// The diary format shared with the web app (version 2). Property names are the JSON keys, times are
// milliseconds since 1970, and an absent value is left out of the file, never written as null.

public struct Nutrients: Codable, Hashable, Sendable {
    public var calories, protein, carbs, fat: Double
    /// Grams of sugar and milligrams of sodium. Nil when nobody published a figure, which isn't the same as 0.
    public var sugar, sodium: Double?
    /// True when some of the food had no figure for it, so the real amount is higher. Never false.
    public var partialSugar, partialSodium: Bool?

    public static let zero = Nutrients(calories: 0, protein: 0, carbs: 0, fat: 0)

    public init(calories: Double, protein: Double, carbs: Double, fat: Double, sugar: Double? = nil, sodium: Double? = nil, partialSugar: Bool? = nil, partialSodium: Bool? = nil) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.sugar = sugar
        self.sodium = sodium
        self.partialSugar = partialSugar
        self.partialSodium = partialSodium
    }
}

/// In the order they appear on Today.
public enum MealSlot: String, Codable, CaseIterable, Sendable {
    case breakfast, lunch, snacks, dinner
}

public struct FoodEntry: Codable, Hashable, Identifiable, Sendable {
    public enum Source: String, Codable, Sendable { case quick, saved, food }
    /// Where the numbers came from.
    public enum Origin: String, Codable, Sendable { case official, calculated, estimated, packaged }

    public var id: String
    public var date: DateKey
    public var slot: MealSlot
    public var name: String
    /// For one serving. The total is this times `servings`.
    public var nutrients: Nutrients
    public var servings: Double
    public var servingLabel: String?
    public var source: Source
    public var savedMealId: String?
    public var barcode: String?
    public var origin: Origin?
    /// When it was logged.
    public var createdAt: Double
    /// When it was eaten, in minutes after midnight on `date`. Only there once someone has set it; `time` fills the gap.
    public var minute: Double?

    public init(
        id: String = newID(), date: DateKey, slot: MealSlot, name: String, nutrients: Nutrients,
        servings: Double = 1, servingLabel: String? = nil, source: Source, savedMealId: String? = nil,
        barcode: String? = nil, origin: Origin? = nil, createdAt: Double = Date.now.milliseconds, minute: Double? = nil
    ) {
        self.id = id
        self.date = date
        self.slot = slot
        self.name = name
        self.nutrients = nutrients
        self.servings = servings
        self.servingLabel = servingLabel
        self.source = source
        self.savedMealId = savedMealId
        self.barcode = barcode
        self.origin = origin
        self.createdAt = createdAt
        self.minute = minute
    }
}

public struct SavedMeal: Codable, Hashable, Identifiable, Sendable {
    /// One dish of a meal saved with several.
    public struct Item: Codable, Hashable, Sendable {
        public var name: String
        /// For one serving.
        public var nutrients: Nutrients
        public var servings: Double
        public var servingLabel: String?
        public var barcode: String?
        public var origin: FoodEntry.Origin?

        public init(name: String, nutrients: Nutrients, servings: Double = 1, servingLabel: String? = nil, barcode: String? = nil, origin: FoodEntry.Origin? = nil) {
            self.name = name
            self.nutrients = nutrients
            self.servings = servings
            self.servingLabel = servingLabel
            self.barcode = barcode
            self.origin = origin
        }

        public var total: Nutrients { nutrients * servings }
    }

    public var id: String
    public var name: String
    /// For the whole meal, dishes included, so the website and older versions can still use it.
    public var nutrients: Nutrients
    public var servingLabel: String?
    public var barcode: String?
    public var useCount: Double
    public var lastUsed: Double?
    public var createdAt: Double
    /// The dishes, if it was saved with several. Logging it adds each of them.
    public var items: [Item]?

    public init(
        id: String = newID(), name: String, nutrients: Nutrients, servingLabel: String? = nil,
        barcode: String? = nil, useCount: Double = 0, lastUsed: Double? = nil,
        createdAt: Double = Date.now.milliseconds, items: [Item]? = nil
    ) {
        self.id = id
        self.name = name
        self.nutrients = nutrients
        self.servingLabel = servingLabel
        self.barcode = barcode
        self.useCount = useCount
        self.lastUsed = lastUsed
        self.createdAt = createdAt
        self.items = items
    }
}

public struct WeighIn: Codable, Hashable, Sendable {
    /// In kilograms. Outside this, it's a slip of the finger, and one slip would bend the trend for weeks.
    public static let believable = 20.0...400.0

    public var date: DateKey
    public var weightKg: Double
    public var note: String?

    public init(date: DateKey, weightKg: Double, note: String? = nil) {
        self.date = date
        self.weightKg = weightKg
        self.note = note
    }
}

/// Kept and backed up, but not shown in this version of the iPhone app.
public struct ExerciseEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var date: DateKey
    public var name: String
    public var calories: Double
    public var minutes: Double?
    public var createdAt: Double?
}

public struct Profile: Codable, Hashable, Sendable {
    public enum Sex: String, Codable, CaseIterable, Sendable { case male, female }
    public enum Activity: String, Codable, CaseIterable, Sendable {
        case sedentary, light, moderate, active
        case veryActive = "very_active"
    }
    public enum Goal: String, Codable, CaseIterable, Sendable { case lose, maintain, gain }

    public var sex: Sex
    public var age: Double
    public var heightCm: Double
    public var activity: Activity
    public var goal: Goal
    /// Always positive. `goal` gives the direction.
    public var ratePerWeekKg: Double
    public var goalWeightKg: Double?

    public init(
        sex: Sex, age: Double, heightCm: Double, activity: Activity, goal: Goal,
        ratePerWeekKg: Double, goalWeightKg: Double? = nil
    ) {
        self.sex = sex
        self.age = age
        self.heightCm = heightCm
        self.activity = activity
        self.goal = goal
        self.ratePerWeekKg = ratePerWeekKg
        self.goalWeightKg = goalWeightKg
    }
}

public struct Goals: Codable, Hashable, Sendable {
    public var calories, protein, carbs, fat, waterMl: Double

    public init(calories: Double, protein: Double, carbs: Double, fat: Double, waterMl: Double = 2500) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.waterMl = waterMl
    }
}

public struct Settings: Codable, Hashable, Sendable {
    public enum WeightUnit: String, Codable, CaseIterable, Sendable { case kg, lb }
    public enum WaterUnit: String, Codable, Sendable { case ml, oz }

    public var weightUnit = WeightUnit.kg
    public var waterUnit = WaterUnit.ml
    public var goals = Goals(calories: 2000, protein: 150, carbs: 200, fat: 67)
    public var profile: Profile?
    /// Steps a day, once it has been changed. `dailySteps` fills the gap. The website ignores it.
    public var stepGoal: Double?

    public init() {}
}

/// Housekeeping that isn't part of the diary.
public struct Meta: Codable, Hashable, Sendable {
    public var lastBackupAt: Double?
    public var backupReminderDismissedAt: Double?
    /// True once the first-run screen is done.
    public var onboarded = false

    public init() {}
}

public struct AppData: Codable, Hashable, Sendable {
    public static let currentVersion = 2

    public private(set) var version = AppData.currentVersion
    public var entries: [FoodEntry] = []
    public var savedMeals: [SavedMeal] = []
    public var weighIns: [WeighIn] = []
    public var exercise: [ExerciseEntry] = []
    /// Millilitres per day. Kept and backed up, but not shown in this version.
    public var water: [DateKey: Double] = [:]
    public var settings = Settings()
    public var meta = Meta()

    public init() {}

    /// The file the web app can open. Keys are sorted, so the same diary always gives the same bytes.
    public func json(pretty: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

public func newID() -> String { UUID().uuidString.lowercased() }
