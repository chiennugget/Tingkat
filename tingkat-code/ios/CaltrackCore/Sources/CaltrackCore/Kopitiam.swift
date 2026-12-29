import Foundation

/// Kopi and teh from the Health Promotion Board's SG FoodID, in `kopitiam.json`: every way of ordering them,
/// except kosong with condensed milk, which doesn't exist.
public struct Kopitiam: Decodable, Sendable {
    public struct Drink: Decodable, Hashable, Sendable {
        public var id: String
        /// HPB's own name for it, such as "Iced Kopi C siu dai".
        public var name: String
        var base: DrinkOrder.Base, milk: DrinkOrder.Milk, sugar: DrinkOrder.Sugar, iced: Bool
        /// A regular cup and a large one. Iced cups are bigger.
        public var ml, largeMl: Double
        /// For 100 ml.
        public var nutrients: Nutrients

        enum CodingKeys: String, CodingKey { case id, name, base, milk, sugar, iced, ml, largeMl, nutrients = "n" }
    }

    /// The day the figures were read from HPB's site, which its notice has to say.
    public let accessed: DateKey
    public let drinks: [Drink]

    public static let shared: Kopitiam = {
        // Ships inside the app and is read by every test run, so a failure here can't reach a release.
        let url = Bundle.module.url(forResource: "kopitiam", withExtension: "json")!
        return try! JSONDecoder().decode(Kopitiam.self, from: Data(contentsOf: url))
    }()

    public static let link = URL(string: "https://pphtpc.hpb.gov.sg/web/sgfoodid")!

    /// The plainest orders, for browsing.
    public static let menu: [DrinkOrder] = DrinkOrder.Base.allCases.flatMap { base in
        [DrinkOrder.Milk.condensed, .none, .evaporated].map { DrinkOrder(base, milk: $0) }
    }

    /// Hawker dishes these drinks stand in for. The hawker list itself is shared with the website, so they stay in it.
    private static let replaced: [String: DrinkOrder] = [
        "kopi": DrinkOrder(.kopi), "kopi_siew_dai": DrinkOrder(.kopi, sugar: .less), "kopi_c": DrinkOrder(.kopi, milk: .evaporated),
        "kopi_o": DrinkOrder(.kopi, milk: .none), "kopi_o_kosong": DrinkOrder(.kopi, milk: .none, sugar: .none),
        "teh": DrinkOrder(.teh), "teh_c": DrinkOrder(.teh, milk: .evaporated),
    ]

    public static func replacement(for dish: Hawker.Dish) -> DrinkOrder? { replaced[dish.id] }
}

/// One cup as ordered.
public struct DrinkOrder: Hashable, Sendable {
    public enum Base: String, Decodable, CaseIterable, Sendable { case kopi, teh }
    public enum Milk: String, Decodable, CaseIterable, Sendable { case condensed, evaporated, none }
    public enum Sugar: String, Decodable, CaseIterable, Sendable { case normal, less, none }

    public var base: Base
    /// Condensed milk is sweet by itself, so choosing it turns kosong into siew dai.
    public var milk: Milk { didSet { if !sugars.contains(sugar) { sugar = .less } } }
    public var sugar: Sugar
    public var iced: Bool
    public var large: Bool

    init(_ base: Base, milk: Milk = .condensed, sugar: Sugar = .normal, iced: Bool = false, large: Bool = false) {
        (self.base, self.milk, self.sugar, self.iced, self.large) = (base, milk, sugar, iced, large)
    }

    /// The sugar levels that go with the milk.
    public var sugars: [Sugar] { milk == .condensed ? [.normal, .less] : Sugar.allCases }

    public var drink: Kopitiam.Drink {
        // The tests check that every order that can be made is in the list.
        Kopitiam.shared.drinks.first { $0.base == base && $0.milk == milk && $0.sugar == sugar && $0.iced == iced }!
    }

    public func ml(large: Bool) -> Double { large ? drink.largeMl : drink.ml }

    /// For one cup.
    public var nutrients: Nutrients {
        (drink.nutrients * (ml(large: large) / 100)).rounded
    }

    /// As it's ordered, such as "Kopi C siew dai peng (large)".
    public var name: String {
        var words = [base.rawValue.capitalized]
        switch milk { case .condensed: break; case .evaporated: words.append("C"); case .none: words.append("O") }
        switch sugar { case .normal: break; case .less: words.append("siew dai"); case .none: words.append("kosong") }
        if iced { words.append("peng") }
        if large { words.append("(large)") }
        return words.joined(separator: " ")
    }

    public var serving: String { "1 cup (\(Int(ml(large: large))) ml)" }

    /// Every cup that can be ordered.
    public static let all: [DrinkOrder] = Base.allCases.flatMap { base in
        Milk.allCases.flatMap { milk in
            DrinkOrder(base, milk: milk).sugars.flatMap { sugar in
                [false, true].flatMap { iced in [false, true].map { DrinkOrder(base, milk: milk, sugar: sugar, iced: iced, large: $0) } }
            }
        }
    }

    // MARK: Search

    /// Reads an order in any word order, such as "peng kopi c siu dai". Empty if it holds any other word, so "teh tarik"
    /// is left to the hawker list. A last word still being typed doesn't count. "Kopi kosong" could be O or C, so it gives both,
    /// and "kopi" alone gives the O and C after the plain one.
    public static func search(_ text: String) -> [DrinkOrder] {
        let words = Hawker.simplified(text).split(separator: " ").map(String.init)
        var base: Base?, milk: Milk?, sugar: Sugar?, iced = false
        var i = 0
        while i < words.count {
            let word = words[i], isLast = i == words.count - 1
            i += 1
            switch word {
            case "kopi", "coffee": if base == .teh { return [] } else { base = .kopi }
            case "teh", "tea": if base == .kopi { return [] } else { base = .teh }
            case "o": milk = Milk.none
            case "black": (milk, sugar) = (Milk.none, sugar ?? Sugar.none)
            case "c", "si": milk = .evaporated
            case "siew", "siu", "xiu":
                guard isLast || "dai".hasPrefix(words[i]) else { return [] }
                sugar = .less
                i += 1
            case "siewdai", "siudai", "xiudai": sugar = .less
            case "kosong": sugar = Sugar.none
            case "peng", "ice", "iced": iced = true
            case "kop" where isLast && base == nil: base = .kopi
            default:
                guard isLast, base != nil, ["siew", "xiu", "kosong", "peng", "iced"].contains(where: { $0.hasPrefix(word) }) else { return [] }
            }
        }
        guard let base else { return [] }
        let milks: [Milk] = if let milk { [milk] } else if sugar == Sugar.none { [.none, .evaporated] } else if sugar == nil && !iced { [.condensed, .none, .evaporated] } else { [.condensed] }
        return milks.map { DrinkOrder(base, milk: $0, sugar: sugar ?? .normal, iced: iced) }
    }
}

/// The choices behind something in the diary, so they can be changed later.
public enum FoodOrder: Hashable, Sendable {
    case dish(HawkerOrder), drink(DrinkOrder), built(BuiltOrder)

    /// Read back from the entry's name. Nil unless that gives exactly the same name and numbers, so an entry
    /// somebody has edited is never changed behind their back. One from an older list gets that list's choices.
    public init?(_ entry: FoodEntry) {
        if let drink = DrinkOrder.all.first(where: { $0.name == entry.name && $0.nutrients.isLogged(as: entry.nutrients) }) {
            self = .drink(drink)
        } else if let dish = [Hawker.current, .shared].lazy.compactMap({ HawkerOrder(named: entry.name, list: $0) }).first(where: { $0.nutrients.isLogged(as: entry.nutrients) }) {
            self = .dish(dish)
        } else if let built = BuiltOrder(named: entry.name), built.nutrients.isLogged(as: entry.nutrients) {
            self = .built(built)
        } else {
            return nil
        }
    }

    public var name: String { switch self { case .dish(let o): o.name; case .drink(let o): o.name; case .built(let o): o.name } }
    public var nutrients: Nutrients { switch self { case .dish(let o): o.nutrients; case .drink(let o): o.nutrients; case .built(let o): o.nutrients } }
    public var serving: String { switch self { case .dish(let o): o.dish.serving; case .drink(let o): o.serving; case .built(let o): o.builder.serving } }

    /// Whether the Health Promotion Board has to be credited.
    public var isHPB: Bool { switch self { case .dish(let o): o.dish.hpb != nil; case .drink, .built: true } }

    var origin: FoodEntry.Origin {
        switch self {
        case .dish(let order): order.dish.hpb == nil ? .estimated : .calculated
        case .drink: .calculated
        case .built(let order): order.isEstimated ? .estimated : .calculated
        }
    }

    public func entry(on day: DateKey, slot: MealSlot, servings: Double = 1) -> FoodEntry {
        FoodEntry(date: day, slot: slot, name: name, nutrients: nutrients, servings: servings, servingLabel: serving, source: .food, origin: origin)
    }

    /// A hawker dish as it's offered now: a kopi or teh, or with HPB's figures if there are any.
    public static func today(_ dish: Hawker.Dish) -> FoodOrder {
        Kopitiam.replacement(for: dish).map(drink) ?? .dish(HawkerOrder(Hawker.current.dish(dish.id) ?? dish))
    }

    /// Today's version of a dish or drink from the old hawker list, with the same choices.
    fileprivate var renewed: FoodOrder? {
        guard case .dish(let order) = self else { return nil }
        if order == HawkerOrder(order.dish), let drink = Kopitiam.replacement(for: order.dish) { return .drink(drink) }
        return order.renewed.map(FoodOrder.dish)
    }
}

extension FoodEntry {
    public init(_ order: DrinkOrder, on day: DateKey, slot: MealSlot, servings: Double = 1) {
        self = FoodOrder.drink(order).entry(on: day, slot: slot, servings: servings)
    }

    /// The same entry with other choices.
    public func changed(to order: FoodOrder) -> FoodEntry {
        var new = self
        (new.name, new.nutrients, new.servingLabel, new.origin) = (order.name, order.nutrients, order.serving, order.origin)
        return new
    }

    /// Food logged from an older list with today's numbers, for logging again. What's in the diary stays.
    public var current: FoodEntry { FoodOrder(self)?.renewed.map(changed) ?? self }
}
