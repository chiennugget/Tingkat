import Foundation

/// Dishes from the Health Promotion Board's SG FoodID, in `hpb.json`. It's written by `ingest/hpb/build.py`
/// in the calorie-tracker folder, so change it there.
struct HPB: Decodable, Sendable {
    /// What HPB says about something added to a dish, such as a fried egg.
    struct Figures: Decodable, Sendable { var sugar, sodium: Double? }

    /// The day the figures were read from HPB's site, which its notice has to say.
    let accessed: DateKey
    /// Those with an ID from the hawker list take that dish's place.
    let dishes: [Hawker.Dish]
    let addOns: [String: Figures]
    let builders: [Builder]

    static let shared: HPB = {
        // Ships inside the app and is read by every test run, so a failure here can't reach a release.
        let url = Bundle.module.url(forResource: "hpb", withExtension: "json")!
        return try! JSONDecoder().decode(HPB.self, from: Data(contentsOf: url))
    }()
}

extension Hawker {
    /// What the app offers: the hawker list with HPB's dishes in it, and without the kopi and teh that have their own rows.
    /// `shared` stays as the website has it, and still explains what was logged before.
    public static let current: Hawker = {
        let new = Dictionary(uniqueKeysWithValues: HPB.shared.dishes.map { ($0.id, $0) }), old = Set(shared.dishes.map(\.id))
        let kept = shared.dishes.filter { Kopitiam.replacement(for: $0) == nil }.map { new[$0.id] ?? $0 }
        let addOns = shared.addOns.map { addOn in
            var addOn = addOn
            let figures = HPB.shared.addOns[addOn.id]
            (addOn.nutrients.sugar, addOn.nutrients.sodium) = (figures?.sugar, figures?.sodium)
            return addOn
        }
        return Hawker(
            portions: shared.portions, oilLevels: shared.oilLevels, categories: shared.categories, addOns: addOns,
            dishes: kept + HPB.shared.dishes.filter { !old.contains($0.id) }, popular: shared.popular
        )
    }()

    /// A category's dishes from A to Z.
    public func dishes(in category: Category) -> [Dish] {
        dishes.filter { $0.category == category.id }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension HawkerOrder {
    /// The list this order's dish is in, whose add-ons go with it.
    public var list: Hawker { Hawker.current.dish(dish.id) == dish ? .current : .shared }

    /// The same order from today's list. Nil if it's from there already, or an add-on isn't offered any more.
    var renewed: HawkerOrder? {
        guard let today = Hawker.current.dish(dish.id), today != dish else { return nil }
        var new = HawkerOrder(today)
        (new.portion, new.oil) = (portion, today.oilG > 0 ? oil : new.oil)
        for old in addOns {
            guard today.addOns?.contains(old.addOn.id) == true, let addOn = Hawker.current.addOn(old.addOn.id) else { return nil }
            new.setCount(old.count, of: addOn)
        }
        return new
    }
}

/// A plate put together from its parts: cai png or yong tau foo.
public struct Builder: Decodable, Hashable, Identifiable, Sendable {
    /// Something that can go on the plate.
    public struct Part: Decodable, Hashable, Identifiable, Sendable {
        public var id, name: String
        /// How it reads in the plate's name. Nil says nothing, for "No rice".
        public var word: String?
        /// Such as "1 scoop (176g)".
        public var serving: String?
        public var nutrients: Nutrients
        /// Worked out from what it's made of, because HPB doesn't have it.
        public var estimated: Bool?

        enum CodingKeys: String, CodingKey { case id, name, word, serving, nutrients = "n", estimated }
    }

    /// One pick from a few, such as how much rice.
    public struct Choice: Decodable, Hashable, Identifiable, Sendable {
        public var id, title: String
        public var options: [Part]
        /// The one to begin with.
        public var start: String
    }

    /// Any number of each.
    public struct Group: Decodable, Hashable, Identifiable, Sendable {
        public var title: String
        public var parts: [Part]
        public var id: String { title }
    }

    public var id, name, serving: String
    /// Such as "Pick your rice and dishes".
    public var hint: String
    var aliases: [String]
    public var choices: [Choice]
    public var groups: [Group]
    /// Dishes in the hawker list that are whole plates of this, for when the parts are forgotten.
    public var ready: [String]

    var parts: [Part] { groups.flatMap(\.parts) }
    public var isBowl: Bool { serving.hasSuffix("bowl") }
    public var hasEstimates: Bool { parts.contains { $0.estimated == true } }
    public var readyPlates: [Hawker.Dish] { ready.compactMap { Hawker.current.dish($0) } }

    public static var all: [Builder] { HPB.shared.builders }

    /// By name or another name for it, from three letters on.
    public static func search(_ text: String) -> [Builder] {
        let query = Hawker.simplified(text)
        guard query.count >= 3 else { return [] }
        return all.filter { ([$0.name] + $0.aliases).contains { Hawker.simplified($0).hasPrefix(query) } }
    }
}

/// One plate as put together.
public struct BuiltOrder: Hashable, Sendable {
    public let builder: Builder
    private var chosen: [String: String]
    private var counts: [String: Int] = [:]

    public init(_ builder: Builder) {
        self.builder = builder
        chosen = Dictionary(uniqueKeysWithValues: builder.choices.map { ($0.id, $0.start) })
    }

    public subscript(_ choice: Builder.Choice) -> Builder.Part {
        get { choice.options.first { $0.id == chosen[choice.id] } ?? choice.options[0] }
        set { chosen[choice.id] = newValue.id }
    }

    public subscript(_ part: Builder.Part) -> Int {
        get { counts[part.id] ?? 0 }
        set { counts[part.id] = newValue > 0 ? newValue : nil }
    }

    /// How many from one group.
    public func count(in group: Builder.Group) -> Int { group.parts.reduce(0) { $0 + self[$1] } }
    /// Such as "Kailan, 2× cabbage". Nil when there's nothing from the group.
    public func picked(in group: Builder.Group) -> String? {
        let words = group.parts.filter { self[$0] > 0 }.map { self[$0] > 1 ? "\(self[$0])× \($0.word ?? $0.name)" : $0.word ?? $0.name }
        guard let first = words.first?.first else { return nil }
        return first.uppercased() + words.joined(separator: ", ").dropFirst()
    }

    /// Nothing picked yet but the rice or soup.
    public var isEmpty: Bool { counts.isEmpty }
    /// Some of it isn't HPB's.
    public var isEstimated: Bool { all.contains { $0.part.estimated == true } }

    private var all: [(part: Builder.Part, count: Int)] {
        builder.choices.map { (self[$0], 1) } + builder.parts.filter { self[$0] > 0 }.map { ($0, self[$0]) }
    }

    /// For one plate.
    public var nutrients: Nutrients { all.reduce(.zero) { $0 + $1.part.nutrients * Double($1.count) }.rounded }

    /// Everything on it, such as "Cai png (rice, 2× kailan, sweet and sour pork)".
    public var name: String {
        let words = all.compactMap { part, count in part.word.map { count > 1 ? "\(count)× \($0)" : $0 } }
        return words.isEmpty ? builder.name : "\(builder.name) (\(words.joined(separator: ", ")))"
    }

    /// The plate that has this name, or nil if none does.
    public init?(named name: String) {
        guard let builder = Builder.all.first(where: { name.hasPrefix($0.name) }) else { return nil }
        self.init(builder)
        // A choice that isn't mentioned is the one that says nothing.
        for choice in builder.choices { if let quiet = choice.options.first(where: { $0.word == nil }) { self[choice] = quiet } }
        for item in name.dropFirst(builder.name.count).trimmingPrefix(" (").split(separator: ", ") {
            let item = item.hasSuffix(")") ? item.dropLast() : item
            let counted = item.wholeMatch(of: /([0-9]+)× (.+)/)
            let word = String(counted?.2 ?? item), count = counted.flatMap { Int($0.1) } ?? 1
            if let part = builder.parts.first(where: { $0.word == word }) {
                self[part] = count
            } else if let choice = builder.choices.first(where: { $0.options.contains { $0.word == word } }) {
                self[choice] = choice.options.first { $0.word == word }!
            }
        }
        // Putting the name together again shows whether every part was understood.
        guard self.name == name else { return nil }
    }
}
