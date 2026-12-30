import Foundation
import Testing
@testable import CaltrackCore

struct HPBTests {
    let day = "2026-12-29"

    // MARK: The list

    /// What HPB's own pages gave for one serving on 29 December 2026: calories, sugar in grams and sodium in milligrams.
    static let shown: [(id: String, calories: Double, sugar: Double?, sodium: Double?)] = [
        ("chicken_rice_steamed", 475, 0, 1227), ("char_kway_teow", 974, 11.3, 2107), ("laksa", 417, 0.6, 3086), ("nasi_lemak_basic", 632, 7.9, 1383),
        ("mee_goreng", 828, 7, 3050), ("roti_prata_plain", 246, 2.8, 405), ("economy_rice", 854, 7, 2125), ("chendol", 343, 19.7, 216),
        // HPB has no sugar figure for one and no sodium figure for the other.
        ("F05100126", 432, nil, 998), ("milo_peng", 288, 34.6, nil),
    ]

    @Test func servingsHaveHPBsFigures() throws {
        for food in Self.shown {
            let n = try #require(Hawker.current.dish(food.id)).nutrients
            #expect(n.calories == food.calories && n.sugar == food.sugar && n.sodium == food.sodium, "\(food.id)")
        }
    }

    @Test func everyDishIsUsable() {
        let list = Hawker.current
        #expect(list.dishes.count > 220)
        #expect(Set(list.dishes.map(\.id)).count == list.dishes.count)
        #expect(Set(list.dishes.map { $0.name.lowercased() }).count == list.dishes.count)
        let shown = Set(list.categories.map(\.id)).union(["cai_png"])
        for dish in list.dishes {
            #expect(shown.contains(dish.category) && !dish.name.isEmpty && !dish.serving.isEmpty, "\(dish.id)")
            #expect(dish.oilG <= dish.nutrients.fat, "Less oil can't take away more fat than \(dish.name) has")
            for id in dish.addOns ?? [] { #expect(list.addOn(id) != nil, "\(dish.id): \(id)") }
            // A slip in copying shows up as calories that the rest doesn't explain. Fibre explains some, as in red bean soup.
            let n = dish.nutrients
            #expect(abs(n.caloriesFromMacros - n.calories) <= max(40, n.calories * 0.25), "\(dish.name)")
        }
    }

    @Test func theWebsitesListIsUntouched() {
        #expect(Hawker.shared.dishes.count == 97 && Hawker.shared.dishes.allSatisfy { $0.hpb == nil && $0.nutrients.sodium == nil })
        #expect(Hawker.shared.dish("char_kway_teow")?.nutrients.calories == 744)
    }

    @Test func aCategoryRunsFromAToZWithoutOldDrinks() throws {
        for category in Hawker.current.categories {
            let names = Hawker.current.dishes(in: category).map(\.name)
            #expect(names.count > 10 && names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        }
        #expect(Hawker.current.dish("kopi") == nil)
    }

    @Test(arguments: [
        ("chicken rice", "Chicken rice (steamed)"), ("ckt", "Char kway teow"), ("char kway teow", "Char kway teow"), ("laksa", "Laksa"), ("cai png", "Economy rice (1 meat, 2 veg)"),
        ("mutton biryani", "Mutton briyani"), ("bak chor mee", "Bak chor mee (dry)"), ("cheng tng", "Cheng tng"), ("xiao long bao", "Xiao long bao"), ("mee hoon kueh", "Mee hoon kueh (soup)"),
        ("lei cha", "Thunder tea rice"), ("hokkien mee", "Fried Hokkien prawn mee"), ("yuan yang", "Yuan yang (hot)"),
    ]) func findsADish(_ text: String, _ name: String) { #expect(Hawker.current.search(text).first?.name == name, "\(text)") }

    // MARK: Diaries from before

    @Test func whatIsInTheDiaryStaysAndLoggingItAgainUsesTodaysFigures() throws {
        var order = HawkerOrder(try #require(Hawker.shared.dish("char_kway_teow")))
        order.portion = try #require(Hawker.shared.portions.first { $0.id == "large" })
        order.setCount(1, of: try #require(Hawker.shared.addOn("egg_fried")))
        let old = FoodEntry(order, on: day, slot: .lunch)
        #expect(old.nutrients.calories == roundHalfUp(744 * 1.3 + 90) && FoodOrder(old) == .dish(order))
        let new = old.current
        #expect(new.name == old.name && new.id == old.id && new.nutrients.calories == roundHalfUp(974 * 1.3 + 90) && new.origin == .calculated)
        #expect(new.nutrients.sodium ?? 0 > 2107 * 1.3 && new.current == new)
        // The same whether it's logged again alone, with its meal or with its day. The old entry stays.
        #expect(old.again(on: "2026-12-30", slot: .dinner).nutrients == new.nutrients)
        var data = AppData()
        data.log(old)
        #expect(data.copyEntries(from: day, to: "2026-12-30").map(\.nutrients) == [new.nutrients])
        #expect(data.entries(on: day) == [old])
        #expect(PastMeal(date: day, slot: .lunch, entries: [old], calories: old.nutrients.calories).current.calories == new.nutrients.calories)
        // Typed over by hand: left alone.
        var edited = old
        edited.nutrients.calories = 700
        #expect(edited.current == edited)
    }

    @Test func everyOldDishBecomesTodays() throws {
        for dish in Hawker.shared.dishes {
            let old = FoodEntry(HawkerOrder(dish), on: day, slot: .lunch)
            let new = old.current
            #expect(FoodOrder(new) == FoodOrder.today(dish), "\(dish.id)")
            #expect(new.current == new, "\(dish.id)")
        }
    }

    // MARK: Sugar and sodium

    @Test func aMissingFigureIsNeverZero() {
        let known = Nutrients(calories: 100, protein: 1, carbs: 1, fat: 1, sugar: 5, sodium: 200), unknown = Nutrients(calories: 100, protein: 1, carbs: 1, fat: 1)
        #expect((known + known).sugar == 10 && (known + known).partialSugar == nil)
        #expect((known + unknown).sodium == 200 && (known + unknown).partialSodium == true)
        // Kopi has a sugar figure but none for sodium, so the day's sugar is still whole.
        let kopi = Nutrients(calories: 100, protein: 1, carbs: 1, fat: 1, sugar: 5)
        #expect((known + kopi).sugar == 10 && (known + kopi).partialSugar == nil && (known + kopi).partialSodium == true)
        #expect((unknown + unknown).sugar == nil && (unknown + unknown).partialSugar == nil)
        #expect((.zero + known).partialSugar == nil && (unknown * 2).sodium == nil)
        let half = FoodEntry(date: day, slot: .lunch, name: "x", nutrients: known, source: .quick), none = FoodEntry(date: day, slot: .lunch, name: "y", nutrients: unknown, source: .quick)
        let kopiC = FoodEntry(date: day, slot: .lunch, name: "z", nutrients: kopi, source: .quick)
        #expect([half, none].total.sugar == 5 && [half].missingFigures == nil)
        #expect([half, none].missingFigures == "Full sugar and sodium figures are missing for 1 of 2 foods.")
        #expect([half, kopiC].missingFigures == "Full sodium figures are missing for 1 of 2 foods.")
        #expect([half, none, kopiC].missingFigures == "Full sugar figures are missing for 1 of 3 foods, and sodium for 2.")
    }

    @Test func anOldDiaryFileOpensWithoutThem() throws {
        let old = Nutrients(calories: 100, protein: 1, carbs: 2, fat: 3)
        let read = try JSONDecoder().decode(Nutrients.self, from: Data(#"{"calories":100,"protein":1,"carbs":2,"fat":3}"#.utf8))
        #expect(read == old && read.sugar == nil)
        // And saving one that has none writes nothing new, so the website sees the file it knows.
        let saved = String(decoding: try JSONEncoder().encode(old), as: UTF8.self)
        #expect(!saved.contains("sugar") && !saved.contains("sodium") && !saved.contains("partial"))
        let full = Nutrients(calories: 1, protein: 1, carbs: 1, fat: 1, sugar: 0, sodium: 3, partialSodium: true)
        #expect(try JSONDecoder().decode(Nutrients.self, from: JSONEncoder().encode(full)) == full)
    }

    // MARK: Builders

    private var caiPng: Builder { get throws { try #require(Builder.all.first { $0.id == "cai_png" }) } }
    private var yongTauFoo: Builder { get throws { try #require(Builder.all.first { $0.id == "yong_tau_foo" }) } }

    private func plate(_ builder: Builder, _ parts: [String]) throws -> BuiltOrder {
        var order = BuiltOrder(builder)
        for name in parts { order[try #require(builder.parts.first { $0.name == name }, "\(name)")] += 1 }
        return order
    }

    @Test func namesNeverClash() {
        for builder in Builder.all {
            let words = (builder.choices.flatMap(\.options) + builder.parts).compactMap(\.word)
            #expect(Set(words).count == words.count && words.allSatisfy { !$0.contains(", ") && !$0.hasSuffix(")") })
            for choice in builder.choices {
                #expect(choice.options.count { $0.word == nil } <= 1 && choice.options.contains { $0.id == choice.start })
            }
            #expect(Set(builder.parts.map(\.id)).count == builder.parts.count)
            #expect(builder.readyPlates.count == builder.ready.count && builder.ready.count > 4)
        }
    }

    @Test func aPlateAddsUpAndIsReadBack() throws {
        let builder = try caiPng
        var order = try plate(builder, ["Sweet and sour pork", "Kailan", "Kailan"])
        #expect(!order.isEmpty && BuiltOrder(builder).isEmpty)
        #expect(order.name == "Cai png (rice, 2× kailan, sweet and sour pork)")
        let parts = [builder.choices[0].options.first { $0.word == "rice" }!] + builder.parts.filter { order[$0] > 0 }
        #expect(order.nutrients.calories == roundHalfUp(parts.reduce(0) { $0 + $1.nutrients.calories * ($1.name == "Kailan" ? 2 : 1) }))
        for option in builder.choices[0].options {
            order[builder.choices[0]] = option
            let entry = FoodOrder.built(order).entry(on: day, slot: .lunch)
            #expect(FoodOrder(entry) == .built(order), "\(order.name)")
        }
        #expect(order.count(in: builder.groups[0]) == 2 && order.picked(in: builder.groups[0]) == "2× kailan" && order.picked(in: builder.groups[2]) == nil)
    }

    @Test func everyPartIsReadBack() throws {
        for builder in Builder.all {
            for part in builder.parts {
                var order = BuiltOrder(builder)
                order[part] = 1
                #expect(FoodOrder(FoodOrder.built(order).entry(on: day, slot: .dinner)) == .built(order), "\(order.name)")
                #expect(part.nutrients.calories >= 0 && part.serving != nil)
            }
        }
    }

    /// HPB's own plates are averages of many scoops, so ordinary ones should land near them.
    @Test func ordinaryPlatesAreNearHPBs() throws {
        let builder = try caiPng
        func average(_ group: Int, _ names: [String]) throws -> Double {
            let parts = try names.map { name in try #require(builder.groups[group].parts.first { $0.name == name }) }
            return parts.reduce(0) { $0 + $1.nutrients.calories } / Double(parts.count)
        }
        let rice = builder.choices[0].options.first { $0.word == "rice" }!.nutrients.calories
        let vegetable = try average(0, builder.groups[0].parts.map(\.name)), meat = try average(1, ["Stir-fried chicken", "Pork with spring onion", "Curry chicken", "Beef with onions"])
        for (id, calories) in [("economy_rice", rice + 2 * vegetable + meat), ("F05100032", rice + vegetable + meat), ("F05100047", rice + 3 * vegetable)] {
            let hpb = try #require(Hawker.current.dish(id)).nutrients.calories
            #expect(abs(calories - hpb) < hpb * 0.15, "\(id): \(calories) against \(hpb)")
        }
    }

    @Test func aBowlOfYongTauFooSaysWhatIsEstimated() throws {
        let builder = try yongTauFoo
        #expect(builder.hasEstimates && builder.choices.count == 2)
        let order = try plate(builder, [builder.parts[0].name])
        #expect(FoodOrder.built(order).isHPB && FoodOrder.built(order).entry(on: day, slot: .lunch).nutrients.sodium ?? 0 > 0)
    }

    @Test(arguments: [("cai", "cai_png"), ("economy r", "cai_png"), ("mixed rice", "cai_png"), ("ytf", "yong_tau_foo"), ("yong tau", "yong_tau_foo")])
    func findsABuilder(_ text: String, _ id: String) { #expect(Builder.search(text).map(\.id) == [id]) }

    @Test func aBuilderStaysOutOfOtherSearches() {
        for text in ["", "c", "ca", "chicken rice", "tofu"] { #expect(Builder.search(text).isEmpty) }
    }
}
