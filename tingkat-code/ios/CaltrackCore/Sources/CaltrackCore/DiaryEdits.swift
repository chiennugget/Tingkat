import Foundation

// Changes to the diary. Use them inside `DiaryStore.edit`.
extension AppData {
    /// Logging a saved meal also counts as using it.
    public mutating func log(_ entry: FoodEntry, now: Double = Date.now.milliseconds) {
        entries.append(entry)
        if let id = entry.savedMealId { countUse(of: id, now: now) }
    }

    /// Logs a saved meal: every dish of it, or one entry if it has none. Either way it was used once.
    public mutating func log(_ meal: SavedMeal, on day: DateKey, slot: MealSlot, now: Double = Date.now.milliseconds) {
        guard let items = meal.items else { return log(FoodEntry(meal, on: day, slot: slot), now: now) }
        entries += items.enumerated().map { offset, item in
            // Not tied to the meal, so eating one of them again doesn't count as the whole meal.
            FoodEntry(
                date: day, slot: slot, name: item.name, nutrients: item.nutrients, servings: item.servings, servingLabel: item.servingLabel,
                source: .food, barcode: item.barcode, origin: item.origin, createdAt: now + Double(offset)
            )
        }
        countUse(of: meal.id, now: now)
    }

    private mutating func countUse(of id: String, now: Double) {
        guard let i = savedMeals.firstIndex(where: { $0.id == id }) else { return }
        savedMeals[i].useCount += 1
        savedMeals[i].lastUsed = now
    }

    /// Replaces the entry that has the same ID.
    public mutating func update(_ entry: FoodEntry) {
        if let i = entries.firstIndex(where: { $0.id == entry.id }) { entries[i] = entry }
    }

    public mutating func deleteEntries(_ ids: Set<String>) {
        entries.removeAll { ids.contains($0.id) }
    }

    /// Copies a whole day, one meal of it, or only the entries in `ids`, and returns the new entries (for Undo).
    /// A dish from an older list gets today's numbers, as everywhere it's logged again.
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
                var copy = original.current
                copy.id = newID()
                copy.date = newDay
                copy.slot = newSlot ?? original.slot
                copy.createdAt = now + Double(offset)
                copy.minute = nil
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

extension MealSlot {
    /// Roughly when this meal is eaten, in minutes after midnight.
    var usualMinute: Double {
        switch self { case .breakfast: 510; case .lunch: 750; case .snacks: 960; case .dinner: 1140 }
    }
}

extension FoodEntry {
    /// When it was eaten: the time someone set, or when it was logged. Food added to another day was logged
    /// at a time that says nothing about the meal, so that gets the meal's usual time.
    public func time(in timeZone: TimeZone = .current) -> Date {
        if let minute { return Day.date(date, minute: minute, in: timeZone) }
        let logged = Date(timeIntervalSince1970: createdAt / 1000)
        return Day.key(for: logged, in: timeZone) == date ? logged : Day.date(date, minute: slot.usualMinute, in: timeZone)
    }
}

extension [FoodEntry] {
    /// The last thing eaten first.
    public func newestFirst(in timeZone: TimeZone = .current) -> [FoodEntry] {
        map { (entry: $0, time: $0.time(in: timeZone)) }
            .stablySorted { ($0.time, $0.entry.createdAt) > ($1.time, $1.entry.createdAt) }
            .map(\.entry)
    }
}
