import Foundation
import Testing
@testable import CaltrackCore

struct LoggingTests {
    let day = "2026-12-26"

    @Test func loggingAgainIsANewEntry() {
        var old = entry("Laksa", "2026-12-20", .lunch)
        old.servings = 2
        let new = old.again(on: day, slot: .dinner, now: 9)
        #expect(new.id != old.id)
        #expect(new.date == day && new.slot == .dinner && new.servings == 1 && new.createdAt == 9)
        #expect(new.name == old.name && new.nutrients == old.nutrients)
    }

    @Test func savingWhileLoggingReusesTheSameName() {
        var data = AppData()
        data.logAndSaveMeal(entry("Oats"), now: 1)
        let second = data.logAndSaveMeal(entry("OATS"), now: 2)
        #expect(data.savedMeals.count == 1)
        #expect(data.savedMeals[0].useCount == 2)
        #expect(second.savedMealId == data.savedMeals[0].id)
        #expect(data.entries.allSatisfy { $0.savedMealId == second.savedMealId })
    }

    @Test func savedMealsFilterAndOrder() {
        var data = AppData()
        data.savedMeals = [
            SavedMeal(id: "a", name: "teh", nutrients: .zero, useCount: 1, lastUsed: 5, createdAt: 1),
            SavedMeal(id: "b", name: "Oats", nutrients: .zero, useCount: 3, createdAt: 9),
            SavedMeal(id: "c", name: "Egg", nutrients: .zero, useCount: 1, lastUsed: 7, createdAt: 1),
        ]
        #expect(data.savedMeals(matching: "", by: .mostUsed).map(\.id) == ["b", "c", "a"])
        #expect(data.savedMeals(matching: "", by: .recent).map(\.id) == ["b", "c", "a"])
        #expect(data.savedMeals(matching: "", by: .name).map(\.id) == ["c", "b", "a"])
        #expect(data.savedMeals(matching: " E ", by: .name).map(\.id) == ["c", "a"])
    }

    @Test func quickAdd() {
        var draft = QuickAddDraft(name: "  ")
        #expect(!draft.isValid)
        draft.protein = "10"
        draft.carbs = "20,5"
        #expect(draft.isValid && draft.totalCalories == 122 && !draft.macrosDisagree)
        draft.calories = "300"
        #expect(draft.macrosDisagree)
        let e = draft.entry(on: day, slot: .snacks)
        #expect(e.name == "Quick add" && e.nutrients.calories == 300 && e.nutrients.carbs == 20.5 && e.servingLabel == nil)
        draft.calories = "130"
        #expect(!draft.macrosDisagree)
        draft.servings = "0"
        #expect(!draft.isValid)
        #expect(QuickAddDraft.number("-3") == 0 && QuickAddDraft.number("abc") == 0 && QuickAddDraft.number("1e999") == 0)
    }
}
