import Foundation
import Testing
@testable import CaltrackCore

struct MealItemTests {
    let day = "2026-12-29"

    private var meal: SavedMeal {
        var toast = entry("Kaya toast", kcal: 200.5), kopi = entry("Kopi", kcal: 193)
        (toast.servings, toast.servingLabel, toast.origin) = (2, "1 set", .estimated)
        kopi.barcode = "8888"
        return SavedMeal(name: "Breakfast set", dishes: [toast, kopi], now: 1)
    }

    @Test func theTotalCoversEveryDish() {
        #expect(meal.nutrients == Nutrients(calories: 594, protein: 3, carbs: 6, fat: 9))
        var fewer = meal
        fewer.setItems([fewer.items![1]])
        #expect(fewer.nutrients.calories == 193 && fewer.items?.count == 1)
    }

    @Test func loggingAddsEachDishAndCountsOnce() {
        var data = AppData(), meal = meal
        meal.id = "m"
        data.save(meal)
        data.log(meal, on: day, slot: .breakfast, now: 100)
        #expect(data.entries.map(\.name) == ["Kaya toast", "Kopi"] && data.entries.map(\.servings) == [2, 1])
        #expect(data.entries.map(\.createdAt) == [100, 101] && data.entries.allSatisfy { $0.date == day && $0.slot == .breakfast })
        #expect(data.entries[0].servingLabel == "1 set" && data.entries[0].origin == .estimated && data.entries[1].barcode == "8888")
        #expect(roundHalfUp(data.entries.total.calories) == meal.nutrients.calories)
        #expect(data.savedMeals[0].useCount == 1 && data.savedMeals[0].lastUsed == 100)
        // One dish of it again isn't the whole meal again.
        data.log(data.entries[0].again(on: day, slot: .lunch))
        #expect(data.savedMeals[0].useCount == 1)
    }

    @Test func aMealWithoutDishesLogsAsBefore() {
        var data = AppData()
        let oats = SavedMeal(id: "o", name: "Oats", nutrients: Nutrients(calories: 300, protein: 1, carbs: 1, fat: 1))
        data.save(oats)
        data.log(oats, on: day, slot: .lunch, now: 5)
        #expect(data.entries.count == 1 && data.entries[0].savedMealId == "o" && data.savedMeals[0].useCount == 1)
    }

    @Test @MainActor func undoTakesBackTheWholeMeal() {
        let folder = FileManager.default.temporaryDirectory.appending(path: "caltrack-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = DiaryStore(folder: folder)
        store.edit { $0.save(meal); $0.log(entry("Laksa")) }
        let before = store.data
        store.change("Add Breakfast set", in: .day(day)) { $0.log($0.savedMeals[0], on: day, slot: .breakfast) }
        #expect(store.data.entries.count == 3)
        store.undo(in: .day(day))
        #expect(store.data == before)
    }

    @Test func dishesSurviveSavingAndAreLeftOutWhenThereAreNone() throws {
        var data = AppData()
        data.save(SavedMeal(name: "Oats", nutrients: .zero))
        #expect(!String(decoding: try data.json(), as: UTF8.self).contains("items"))
        data.save(meal)
        #expect(try AppData(importing: data.json()).savedMeals == data.savedMeals)
    }

    @Test func damagedDishesAreRepairedOrSkipped() throws {
        let file = #"{"version": 2, "savedMeals": [{"name": "A", "items": [{"name": "Egg", "servings": 0, "nutrients": {"calories": "70kcal"}}, {"name": ""}, 5]}, {"name": "B", "items": []}, {"name": "C", "items": "no"}]}"#
        let meals = try AppData(importing: Data(file.utf8)).savedMeals
        #expect(meals.map(\.items) == [[.init(name: "Egg", nutrients: Nutrients(calories: 70, protein: 0, carbs: 0, fat: 0))], nil, nil])
    }

    // MARK: Barcodes

    @Test func aPacketIsFoundInTheDiary() throws {
        var draft = QuickAddDraft(name: "Crackers"), data = AppData()
        #expect(data.food(barcode: "4902777") == nil)
        (draft.calories, draft.barcode) = ("120", "0049027772")
        var first = draft.entry(on: "2026-12-01", slot: .snacks), latest = first
        (first.createdAt, latest.id, latest.createdAt, latest.nutrients.calories) = (1, "b", 2, 130)
        data.entries = [latest, first]
        #expect(data.food(barcode: "49027772")?.id == "b" && data.food(barcode: "0 049027772")?.id == "b")
        #expect(data.food(barcode: "") == nil && data.food(barcode: "000") == nil && data.food(barcode: "4902777") == nil)
        // Still known once only the saved meal is left, and after a backup.
        data.logAndSaveMeal(first)
        data.entries = []
        #expect(try AppData(importing: data.json()).food(barcode: "49027772")?.name == "Crackers")
    }

    @Test func aFoodOfYourOwnCanBeWeighedAgain() {
        var packet = entry("Muesli", kcal: 180)
        (packet.servingLabel, packet.barcode) = ("45g", "1234")
        let food = OnlineFood(own: packet)
        #expect(food.measures.count == 2 && food.measures[1].usual == 45 && food.isOwn && food.barcode == "1234")
        #expect(abs(food.measures[1].total(for: 90).calories - 360) < 0.001)
        let again = food.entry(food.measures[0], amount: 1, on: day, slot: .lunch)
        #expect(again.name == "Muesli" && again.nutrients == packet.nutrients && again.barcode == "1234" && again.servingLabel == "45g")
        #expect(OnlineFood(own: entry("Egg")).measures.count == 1)
    }
}
