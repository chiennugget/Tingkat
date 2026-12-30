import Foundation
import Testing
@testable import CaltrackCore

struct KopitiamTests {
    let day = "2026-12-29"

    /// Calories for a regular cup, as HPB's own pages gave them on 29 December 2026.
    static let cups: [(String, Double)] = [
        ("Kopi", 193), ("Kopi C", 130), ("Kopi O", 78), ("Iced Kopi", 240), ("Iced Kopi C", 160), ("Iced Kopi O", 96),
        ("Kopi C kosong", 93), ("Kopi O kosong", 33), ("Kopi siu dai", 150), ("Kopi C siu dai", 113), ("Kopi O siu dai", 70),
        ("Iced Kopi C kosong", 116), ("Iced Kopi C siu dai", 140), ("Iced Kopi O siu dai", 88), ("Iced Kopi siu dai", 188), ("Iced Kopi O kosong", 40),
        ("Teh", 150), ("Teh C", 125), ("Teh O", 48), ("Iced Teh", 188), ("Iced Teh C", 156), ("Iced Teh O", 60),
        ("Teh siu dai", 98), ("Teh C kosong", 55), ("Teh O kosong", 5), ("Iced Teh C kosong", 68), ("Iced Teh C siu dai", 76),
        ("Iced Teh O siu dai", 52), ("Iced Teh siu dai", 120), ("Teh C siu dai", 63), ("Teh O siu dai", 43), ("Iced Teh O kosong", 8),
    ]

    @Test func everyOrderHasItsOwnDrinkAndHPBsCalories() {
        let regular = DrinkOrder.all.filter { !$0.large }
        #expect(regular.count == 32 && Kopitiam.shared.drinks.count == 32)
        #expect(Set(regular.map(\.drink.id)).count == 32)
        #expect(Set(DrinkOrder.all.map(\.name)).count == 64)
        let calories = Dictionary(uniqueKeysWithValues: regular.map { ($0.drink.name, $0.nutrients.calories) })
        #expect(calories == Dictionary(uniqueKeysWithValues: Self.cups))
        // Our name says the same as HPB's.
        for order in regular {
            var words = Set(order.name.lowercased().replacing("siew", with: "siu").split(separator: " ").map(String.init))
            if words.remove("peng") != nil { words.insert("iced") }
            #expect(words == Set(order.drink.name.lowercased().split(separator: " ").map(String.init)), "\(order.name)")
        }
    }

    @Test func aLargeCupHoldsMoreAndIcedCupsAreBigger() {
        var order = DrinkOrder(.kopi)
        #expect(order.serving == "1 cup (250 ml)" && order.nutrients.isLogged(as: Nutrients(calories: 193, protein: 1.6, carbs: 34.3, fat: 5.5)))
        order.large = true
        #expect(order.serving == "1 cup (300 ml)" && order.nutrients.calories == 231 && order.name == "Kopi (large)")
        order.iced = true
        #expect(order.serving == "1 cup (500 ml)" && order.nutrients.calories == 300 && order.name == "Kopi peng (large)")
    }

    @Test func condensedMilkIsNeverKosong() {
        #expect(!DrinkOrder(.teh).sugars.contains(.none))
        var order = DrinkOrder(.teh, milk: .none, sugar: .none)
        order.milk = .evaporated
        #expect(order.name == "Teh C kosong")
        order.milk = .condensed
        #expect(order.name == "Teh siew dai")
    }

    @Test(arguments: [
        ("kopi", ["Kopi", "Kopi O", "Kopi C"]), ("Teh O", ["Teh O"]), ("teh-o", ["Teh O"]), ("teh c kosong", ["Teh C kosong"]), ("kopi c kosong", ["Kopi C kosong"]),
        ("kopi peng", ["Kopi peng"]), ("kopi o siew dai", ["Kopi O siew dai"]), ("peng kosong c teh", ["Teh C kosong peng"]),
        ("iced kopi", ["Kopi peng"]), ("ice kopi o", ["Kopi O peng"]), ("KOPI SI XIU DAI PENG", ["Kopi C siew dai peng"]), ("siu dai teh", ["Teh siew dai"]),
        ("teh siewdai", ["Teh siew dai"]), ("coffee", ["Kopi", "Kopi O", "Kopi C"]), ("black coffee", ["Kopi O kosong"]), ("tea", ["Teh", "Teh O", "Teh C"]),
        ("kopi kosong", ["Kopi O kosong", "Kopi C kosong"]),
        // Still typing.
        ("kop", ["Kopi", "Kopi O", "Kopi C"]), ("kopi s", ["Kopi", "Kopi O", "Kopi C"]), ("kopi siew", ["Kopi siew dai"]), ("kopi siew d", ["Kopi siew dai"]), ("teh o ko", ["Teh O"]), ("teh pen", ["Teh", "Teh O", "Teh C"]),
        // Not one of these.
        ("teh tarik", []), ("teh halia", []), ("bak kut teh", []), ("milo peng", []), ("milk tea", []), ("coffee bun", []), ("siew mai", []),
        ("kopi siew yoke", []), ("kopi teh", []), ("o", []), ("peng", []), ("", []),
    ]) func readsAnOrder(_ text: String, _ names: [String]) {
        #expect(DrinkOrder.search(text).map(\.name) == names, "\(text)")
    }

    @Test func searchingADrinksNameFindsIt() {
        for order in DrinkOrder.all where !order.large { #expect(DrinkOrder.search(order.name).first == order) }
    }

    @Test func oldDrinksBecomeTodaysWhenLoggedAgain() throws {
        let replaced = Hawker.shared.dishes.filter { Kopitiam.replacement(for: $0) != nil }
        #expect(replaced.count == 7 && replaced.allSatisfy { $0.category == "drinks" })
        let kopi = FoodEntry(HawkerOrder(try #require(Hawker.shared.dish("kopi_c"))), on: day, slot: .lunch)
        #expect(kopi.nutrients.calories == 110)
        #expect(kopi.current.name == "Kopi C" && kopi.current.nutrients.calories == 130 && kopi.current.origin == .calculated)
        // Edited, or today's already: left alone.
        var edited = kopi
        edited.nutrients.calories = 90
        for entry in [edited, FoodEntry(DrinkOrder(.teh), on: day, slot: .lunch)] { #expect(entry.current == entry) }
    }

    // MARK: From a name back to its choices

    @Test func everyDrinkIsReadBack() {
        for order in DrinkOrder.all { #expect(FoodOrder(FoodEntry(order, on: day, slot: .lunch, servings: 2)) == .drink(order)) }
    }

    @Test func everyDishPortionAndOilIsReadBack() {
        for hawker in [Hawker.shared, .current] { for dish in hawker.dishes {
            for portion in hawker.portions {
                for oil in hawker.oilLevels {
                    var order = HawkerOrder(dish)
                    (order.portion, order.oil) = (portion, dish.oilG > 0 ? oil : order.oil)
                    #expect(FoodOrder(FoodEntry(order, on: day, slot: .lunch)) == .dish(order), "\(order.name)")
                }
            }
        } }
    }

    /// A dish that's in both lists comes back with today's add-ons, which only differ in saying their sugar and sodium.
    private func isSame(_ read: FoodOrder?, _ order: HawkerOrder) -> Bool {
        guard case .dish(let read) = read else { return false }
        return read.dish == order.dish && read.portion == order.portion && read.name == order.name && read.nutrients == order.nutrients
    }

    @Test func everyAddOnIsReadBack() {
        for hawker in [Hawker.shared, .current] { for dish in hawker.dishes {
            var all = HawkerOrder(dish)
            all.portion = hawker.portions[0]
            for addOn in (dish.addOns ?? []).compactMap(hawker.addOn) {
                for count in [1, 3] {
                    var one = HawkerOrder(dish)
                    one.setCount(count, of: addOn)
                    #expect(isSame(FoodOrder(FoodEntry(one, on: day, slot: .lunch)), one), "\(one.name)")
                }
                all.setCount(2, of: addOn)
            }
            #expect(isSame(FoodOrder(FoodEntry(all, on: day, slot: .lunch)), all), "\(all.name)")
        } }
    }

    @Test func anythingEditedKeepsItsOwnNumbers() throws {
        let laksa = FoodEntry(HawkerOrder(try #require(Hawker.shared.dish("laksa"))), on: day, slot: .lunch)
        #expect(FoodOrder(laksa) != nil)
        var numbers = laksa, name = laksa, unknown = laksa
        numbers.nutrients.protein += 1
        name.name = "Laksa from Katong"
        unknown.name = "\(laksa.name) (huge)"
        for entry in [numbers, name, unknown, entry("Quick add")] { #expect(FoodOrder(entry) == nil) }
    }

    @Test func changingAnOrderKeepsTheRestOfTheEntry() {
        var old = FoodEntry(DrinkOrder(.kopi), on: day, slot: .breakfast, servings: 2)
        old.minute = 500
        let new = old.changed(to: .drink(DrinkOrder(.teh, iced: true)))
        #expect(new.name == "Teh peng" && new.nutrients.calories == 188 && new.servingLabel == "1 cup (400 ml)")
        #expect(new.id == old.id && new.minute == 500 && new.servings == 2 && new.createdAt == old.createdAt)
    }
}
