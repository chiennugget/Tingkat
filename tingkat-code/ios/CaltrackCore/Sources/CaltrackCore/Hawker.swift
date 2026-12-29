import Foundation

/// The hawker list. `hawker.json` is written by the web app's `iosExport.test.ts`, so never edit it by hand.
public struct Hawker: Decodable, Sendable {
    public struct Portion: Decodable, Hashable, Identifiable, Sendable {
        public var id, label: String
        public var factor: Double
    }

    public struct OilLevel: Decodable, Hashable, Identifiable, Sendable {
        public var id, label: String
        /// Share of the dish's oil added or taken away.
        public var delta: Double
    }

    public struct Category: Decodable, Hashable, Identifiable, Sendable {
        public var id, label: String
    }

    public struct AddOn: Decodable, Hashable, Identifiable, Sendable {
        public var id, name: String
        public var nutrients: Nutrients
        /// 1 means a yes/no change such as "No chicken skin". Nil means no limit.
        public var max: Int?
        /// Can't be on at the same time, such as extra rice and less rice.
        public var excludes: [String]?

        enum CodingKeys: String, CodingKey { case id, name, nutrients = "n", max, excludes }

        /// How it reads in an order's name, such as "extra rice".
        var label: String { name.replacing(/\s*\(.*\)$/, with: "").lowercased() }
    }

    public struct Dish: Decodable, Hashable, Identifiable, Sendable {
        public var id, name: String
        public var aliases: [String]?
        public var category, serving: String
        public var nutrients: Nutrients
        /// Grams of cooking oil in a normal plate. 0 means the oil choice doesn't apply.
        public var oilG: Double
        public var addOns: [String]?
        /// Usually counted, such as prata, dim sum and drinks.
        public var countable: Bool?
        /// The Health Promotion Board's ID, when the numbers are theirs. The hawker list has none.
        public var hpb: String?

        enum CodingKeys: String, CodingKey { case id, name, aliases, category, serving, nutrients = "n", oilG, addOns, countable, hpb }
    }

    public let portions: [Portion]
    public let oilLevels: [OilLevel]
    public let categories: [Category]
    public let addOns: [AddOn]
    public let dishes: [Dish]
    let popular: [String]

    public static let shared: Hawker = {
        // Ships inside the app and is read by every test run, so a failure here can't reach a release.
        let url = Bundle.module.url(forResource: "hawker", withExtension: "json")!
        return try! JSONDecoder().decode(Hawker.self, from: Data(contentsOf: url))
    }()

    public var popularDishes: [Dish] { popular.compactMap { dish($0) } }
    public func dish(_ id: String) -> Dish? { dishes.first { $0.id == id } }
    public func addOn(_ id: String) -> AddOn? { addOns.first { $0.id == id } }
}

/// One plate as ordered: a dish with its portion, oil and add-ons.
public struct HawkerOrder: Hashable, Sendable {
    public struct AddOnCount: Hashable, Sendable {
        public let addOn: Hawker.AddOn
        public fileprivate(set) var count: Int
    }

    public let dish: Hawker.Dish
    public var portion: Hawker.Portion
    public var oil: Hawker.OilLevel
    /// In the order they were added, which is the order they appear in the name.
    public private(set) var addOns: [AddOnCount] = []

    public init(_ dish: Hawker.Dish, list: Hawker = .shared) {
        self.dish = dish
        portion = list.portions.first { $0.factor == 1 }!
        oil = list.oilLevels.first { $0.delta == 0 }!
    }

    public func count(of addOn: Hawker.AddOn) -> Int {
        addOns.first { $0.addOn.id == addOn.id }?.count ?? 0
    }

    /// Yes/no changes stop at 1, and adding one removes anything it can't go with.
    public mutating func setCount(_ count: Int, of addOn: Hawker.AddOn) {
        let count = min(max(count, 0), addOn.max ?? .max)
        guard count > 0 else { return addOns.removeAll { $0.addOn.id == addOn.id } }
        if let i = addOns.firstIndex(where: { $0.addOn.id == addOn.id }) {
            addOns[i].count = count
        } else {
            addOns.append(AddOnCount(addOn: addOn, count: count))
        }
        addOns.removeAll { addOn.excludes?.contains($0.addOn.id) ?? false }
    }

    /// For one plate.
    public var nutrients: Nutrients {
        let extraFat = dish.oilG * oil.delta * portion.factor
        var n = dish.nutrients * portion.factor
        n.calories += extraFat * 9
        n.fat += extraFat
        for a in addOns { n = n + a.addOn.nutrients * Double(a.count) }
        // An egg's sodium alone says nothing about a dish that has no figure.
        if dish.nutrients.sugar == nil { (n.sugar, n.partialSugar) = (nil, nil) }
        if dish.nutrients.sodium == nil { (n.sodium, n.partialSodium) = (nil, nil) }
        return n.rounded
    }

    /// Includes the choices, such as "Char kway teow (large, extra oily, + cockles)".
    public var name: String {
        var parts: [String] = []
        if portion.factor != 1 { parts.append(portion.label.lowercased()) }
        if oil.delta != 0 && dish.oilG > 0 { parts.append(oil.label.lowercased()) }
        for a in addOns {
            parts.append(a.addOn.max == 1 ? a.addOn.label : (a.count > 1 ? "\(a.count)× " : "+ ") + a.addOn.label)
        }
        return parts.isEmpty ? dish.name : "\(dish.name) (\(parts.joined(separator: ", ")))"
    }

    /// The order that has this name, or nil if none does.
    public init?(named name: String, list: Hawker = .shared) {
        for dish in list.dishes where name.hasPrefix(dish.name) {
            var order = HawkerOrder(dish, list: list)
            for part in name.dropFirst(dish.name.count).trimmingPrefix(" (").split(separator: ", ") {
                order.choose(part.hasSuffix(")") ? part.dropLast() : part, from: list)
            }
            // Putting the name together again shows whether every part was understood.
            if order.name == name { self = order; return }
        }
        return nil
    }

    /// Makes the choice written as `part` in a name, such as "large" or "2× fried egg".
    private mutating func choose(_ part: Substring, from list: Hawker) {
        if let portion = list.portions.first(where: { $0.label.lowercased() == part }) { return self.portion = portion }
        if let oil = list.oilLevels.first(where: { $0.label.lowercased() == part }) { return self.oil = oil }
        let counted = part.wholeMatch(of: /(?:\+|([0-9]+)×) (.+)/)
        let label = counted?.2 ?? part, count = counted?.1.flatMap { Int($0) } ?? 1
        guard let addOn = (dish.addOns ?? []).compactMap(list.addOn).first(where: { $0.label == label }) else { return }
        setCount(count, of: addOn)
    }
}
