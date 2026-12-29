import Foundation

extension FoodEntry {
    /// The same food again: a new entry on another day or meal, with today's numbers if it's from an older list.
    public func again(on day: DateKey, slot: MealSlot, servings: Double = 1, now: Double = Date.now.milliseconds) -> FoodEntry {
        var copy = current
        copy.id = newID()
        copy.date = day
        copy.slot = slot
        copy.servings = servings
        copy.createdAt = now
        copy.minute = nil
        return copy
    }

    public init(_ meal: SavedMeal, on day: DateKey, slot: MealSlot) {
        self.init(
            date: day, slot: slot, name: meal.name, nutrients: meal.nutrients, servingLabel: meal.servingLabel,
            source: .saved, savedMealId: meal.id, barcode: meal.barcode
        )
    }

    public init(_ order: HawkerOrder, on day: DateKey, slot: MealSlot, servings: Double = 1) {
        self = FoodOrder.dish(order).entry(on: day, slot: slot, servings: servings)
    }
}

extension SavedMeal {
    /// Several dishes as one meal, in the order they were eaten.
    public init(name: String, dishes: [FoodEntry], now: Double = Date.now.milliseconds) {
        let items = dishes.map { Item(name: $0.name, nutrients: $0.nutrients, servings: $0.servings, servingLabel: $0.servingLabel, barcode: $0.barcode, origin: $0.origin) }
        self.init(name: name, nutrients: .zero, createdAt: now)
        setItems(items)
    }

    /// Changes the dishes, and the total with them.
    public mutating func setItems(_ new: [Item]) {
        items = new
        nutrients = new.reduce(Nutrients.zero) { $0 + $1.total }.rounded
    }
}

extension AppData {
    /// The last food logged with this barcode, or a saved meal that has it. Scanners and packets disagree
    /// about leading zeros, so those don't matter.
    public func food(barcode: String) -> FoodEntry? {
        func plain(_ code: String) -> Substring { code.filter(\.isNumber).drop { $0 == "0" } }
        let code = plain(barcode)
        guard !code.isEmpty else { return nil }
        if let entry = entries.filter({ $0.barcode.map(plain) == code }).max(by: { $0.createdAt < $1.createdAt }) { return entry }
        return savedMeals.last { $0.barcode.map(plain) == code }.map { FoodEntry($0, on: "", slot: .snacks) }
    }
}

extension AppData {
    /// Logs a food and keeps it in My meals too, reusing a saved meal that already has the name.
    /// Returns the entry as logged.
    @discardableResult
    public mutating func logAndSaveMeal(_ entry: FoodEntry, now: Double = Date.now.milliseconds) -> FoodEntry {
        var entry = entry
        if let existing = savedMeals.first(where: { $0.name.lowercased() == entry.name.lowercased() }) {
            entry.savedMealId = existing.id
        } else {
            let meal = SavedMeal(name: entry.name, nutrients: entry.nutrients, servingLabel: entry.servingLabel, barcode: entry.barcode, createdAt: now)
            save(meal)
            entry.savedMealId = meal.id
        }
        log(entry, now: now)
        return entry
    }
}

public enum SavedMealOrder: String, CaseIterable, Sendable {
    case mostUsed = "Most used", recent = "Recent", name = "A to Z"
}

extension AppData {
    public func savedMeals(matching text: String, by order: SavedMealOrder) -> [SavedMeal] {
        let text = text.trimmingCharacters(in: .whitespaces).lowercased()
        func byName(_ a: SavedMeal, _ b: SavedMeal) -> Bool { a.name.localizedStandardCompare(b.name) == .orderedAscending }
        return savedMeals
            .filter { text.isEmpty || $0.name.lowercased().contains(text) }
            .stablySorted { a, b in
                switch order {
                case .mostUsed: a.useCount == b.useCount ? byName(a, b) : a.useCount > b.useCount
                case .recent: a.lastUsed ?? a.createdAt > b.lastUsed ?? b.createdAt
                case .name: byName(a, b)
                }
            }
    }
}

/// What has been typed into Quick add. Calories can be left out if the macros are filled in.
public struct QuickAddDraft: Equatable, Sendable {
    public var name = "", calories = "", protein = "", carbs = "", fat = ""
    public var servings = "1", servingLabel = ""
    public var saveToMeals = false
    /// From a packet nobody has added online, so scanning it again finds this food.
    public var barcode: String?

    public init(name: String = "") { self.name = name }

    /// Reads "1,5" as 1.5, for phones that type a decimal comma. Anything unreadable or negative is 0.
    public static func number(_ text: String) -> Double {
        guard let n = Double(text.trimmingCharacters(in: .whitespaces).replacing(",", with: ".")), n.isFinite else { return 0 }
        return max(0, n)
    }

    private var macros: Nutrients {
        Nutrients(calories: 0, protein: Self.number(protein), carbs: Self.number(carbs), fat: Self.number(fat))
    }

    public var macroCalories: Double { macros.caloriesFromMacros }
    public var totalCalories: Double { calories.isEmpty ? macroCalories : Self.number(calories) }
    public var isValid: Bool { totalCalories > 0 && Self.number(servings) > 0 }

    /// True when the typed calories are well away from what the macros add up to.
    public var macrosDisagree: Bool {
        let typed = Self.number(calories)
        return !calories.isEmpty && macroCalories > 0 && abs(macroCalories - typed) > max(25, typed * 0.15)
    }

    public func entry(on day: DateKey, slot: MealSlot) -> FoodEntry {
        var nutrients = macros
        nutrients.calories = roundHalfUp(totalCalories)
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = servingLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return FoodEntry(
            date: day, slot: slot, name: name.isEmpty ? "Quick add" : name, nutrients: nutrients,
            servings: Self.number(servings), servingLabel: label.isEmpty ? nil : label, source: .quick, barcode: barcode
        )
    }
}
