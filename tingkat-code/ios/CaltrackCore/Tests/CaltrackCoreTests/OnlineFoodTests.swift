import Foundation
import Testing
@testable import CaltrackCore

struct OnlineFoodTests {
    /// Reads each made-up row and compares it with how the website reads it.
    func check<Row: Decodable>(_ section: String, as: Row.Type, _ read: (Row) -> OnlineFood?, _ answer: (OnlineFood) -> Object) throws {
        let cases = try #require(try fixture("online")[section] as? [Object])
        #expect(!cases.isEmpty)
        for (n, item) in cases.enumerated() {
            let food = read(try JSONDecoder().decode(Row.self, from: jsonData(item["raw"]!)))
            #expect(differences(food.map(answer) ?? NSNull(), item["food"]) == [], "\(section) \(n)")
        }
    }

    func json(_ n: Nutrients) -> Object { ["calories": n.calories, "protein": n.protein, "carbs": n.carbs, "fat": n.fat] }

    func menuItem(_ food: OnlineFood) -> Object {
        var answer: Object = ["name": food.fullName, "origin": food.origin?.rawValue ?? "", "incomplete": food.macrosIncomplete, "usual": food.measures[0].usual]
        switch food.measures[0] {
        case .servings(let n, let label): (answer["basis"], answer["nutrients"], answer["label"]) = ("per_serving", json(n), label ?? "1 serving")
        case .weight(let n, let unit, _): (answer["basis"], answer["nutrients"]) = ("per_100\(unit.rawValue)", json(n))
        }
        return answer
    }

    @Test func restaurantRowsReadLikeTheWebsite() throws { try check("restaurants", as: RestaurantRow.self, \.food, menuItem) }
    @Test func fatSecretRowsReadLikeTheWebsite() throws { try check("fatSecret", as: FatSecretReply.Food.self, \.food, menuItem) }

    @Test func packagedFoodReadsLikeTheWebsite() throws {
        try check("packaged", as: PackagedProduct.self, { $0.food() }) { food in
            guard case .weight(let per100, .g, let grams)? = food.measures.last else { return [:] }
            var answer: Object = ["name": food.fullName, "per100": json(per100), "grams": grams, "label": "1 serving", "perServing": NSNull()]
            if case .servings(let n, let label) = food.measures[0] { (answer["perServing"], answer["label"]) = (json(n), label ?? "1 serving") }
            return answer
        }
    }

    func product(_ text: String) throws -> OnlineFood? { try JSONDecoder().decode(PackagedProduct.self, from: Data(text.utf8)).food() }

    @Test func searchTagsBecomeNames() throws {
        func brand(_ tag: String) throws -> String? { try product(#"{"code":"1","product_name":"Milk","brands":["\#(tag)"],"nutriments":{"energy-kcal_100g":50}}"#)?.brand }
        #expect(try brand("xx:trader-joe-s") == "Trader Joe S")
        #expect(try brand("xx:Pacific Foods") == "Pacific Foods")
        #expect(try brand("Oatly") == "Oatly")
        let sized = try product(#"{"code":"1","product_name":"Milk","serving_size":"240.0g","serving_quantity":240.0,"nutriments":{"energy-kcal_100g":50}}"#)
        #expect(sized?.measures[0] == .servings(Nutrients(calories: 120, protein: 0, carbs: 0, fat: 0), label: "240g"))
    }

    @Test func amountsBecomeDiaryEntries() throws {
        let food = try #require(try product(#"{"code":"955","product_name":"Noodles","serving_size":"80 g","serving_quantity":80,"nutriments":{"energy-kcal_100g":450,"proteins_100g":9}}"#))
        let two = food.entry(food.measures[0], amount: 2, on: "2026-12-26", slot: .lunch)
        #expect(two.servings == 2 && two.servingLabel == "80 g" && two.total.calories == 720)
        #expect(two.barcode == "955" && two.origin == .packaged)
        let grams = food.entry(food.measures[1], amount: 37.5, on: "2026-12-26", slot: .lunch)
        #expect(grams.servings == 1 && grams.servingLabel == "37.5g" && grams.nutrients.calories == 168.75)
    }

    @Test func sizesOfADishStayTogether() {
        func food(_ name: String, _ kcal: Double, per100: Bool = false) -> OnlineFood {
            let n = Nutrients(calories: kcal, protein: 0, carbs: 0, fat: 0)
            return OnlineFood(id: "\(name)\(kcal)", source: .restaurant, name: name, measures: [per100 ? .weight(n, .ml, usual: 100) : .servings(n, label: nil)], origin: .official)
        }
        let sorted = OnlineFoodClient.sizesTogether([food("Latte", 61, per100: true), food("Mocha", 300), food("Latte", 289), food("Latte", 216)])
        #expect(sorted.map(\.id) == ["Latte216.0", "Latte289.0", "Latte61.0", "Mocha300.0"])
    }

    @Test func searchSendsOnlyWords() {
        #expect(OnlineFoodClient.plainWords("milo (3-in-1) brand:nestle*") == "milo 3 in 1 brand nestle")
        #expect(OnlineFoodClient.plainWords("鸡饭 100% café") == "鸡饭 100% café")
    }

    @Test func missingSettingsSwitchRestaurantsOff() {
        #expect(OnlineFoodClient.Supabase(url: "${VITE_SUPABASE_URL}", key: "${VITE_SUPABASE_ANON_KEY}") == nil)
        #expect(OnlineFoodClient(supabase: nil, agent: "Test").sources == [.packaged])
    }
}
