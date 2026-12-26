import Foundation

// Changes to the diary. Use them inside `DiaryStore.edit`.
extension AppData {
    /// Logging a saved meal also counts as using it.
    public mutating func log(_ entry: FoodEntry, now: Double = Date.now.milliseconds) {
        entries.append(entry)
        if let i = savedMeals.firstIndex(where: { $0.id == entry.savedMealId }) {
            savedMeals[i].useCount += 1
            savedMeals[i].lastUsed = now
        }
    }

    /// Replaces the entry that has the same ID.
    public mutating func update(_ entry: FoodEntry) {
        if let i = entries.firstIndex(where: { $0.id == entry.id }) { entries[i] = entry }
    }

    public mutating func deleteEntries(_ ids: Set<String>) {
        entries.removeAll { ids.contains($0.id) }
    }

    /// Copies a whole day, one meal of it, or only the entries in `ids`, and returns the new entries (for Undo).
    @discardableResult
    public mutating func copyEntries(
        from day: DateKey, slot: MealSlot? = nil, to newDay: DateKey, slot newSlot: MealSlot? = nil,
        only ids: Set<String>? = nil, now: Double = Date.now.milliseconds
    ) -> [FoodEntry] {
        let copies = entries(on: day, slot: slot)
            .filter { ids?.contains($0.id) ?? true }
            .stablySorted { $0.createdAt < $1.createdAt }
            .enumerated()
            .map { offset, original in
                var copy = original
                copy.id = newID()
                copy.date = newDay
                copy.slot = newSlot ?? original.slot
                copy.createdAt = now + Double(offset)
                return copy
            }
        entries += copies
        return copies
    }

    /// Adds a saved meal, or replaces the one with the same ID (also used to undo a delete).
    public mutating func save(_ meal: SavedMeal) {
        if let i = savedMeals.firstIndex(where: { $0.id == meal.id }) { savedMeals[i] = meal } else { savedMeals.append(meal) }
    }

    public mutating func deleteSavedMeal(_ id: String) {
        savedMeals.removeAll { $0.id == id }
    }

    /// One weigh-in per day: logging again replaces that day's.
    public mutating func log(_ weighIn: WeighIn) {
        deleteWeighIn(on: weighIn.date)
        weighIns.append(weighIn)
    }

    public mutating func deleteWeighIn(on day: DateKey) {
        weighIns.removeAll { $0.date == day }
    }

    /// This diary as it should be stored after a restore: set up, and counted as just backed up.
    public func restored(now: Double = Date.now.milliseconds) -> AppData {
        var copy = self
        copy.meta.onboarded = true
        copy.meta.lastBackupAt = copy.meta.lastBackupAt ?? now
        return copy
    }
}
