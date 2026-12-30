import Foundation

/// A food found online: a restaurant dish, a packaged food, or a FatSecret item.
/// FatSecret results may only be shown, never kept. What gets logged is the user's own diary entry.
public struct OnlineFood: Hashable, Identifiable, Sendable {
    /// In the order they appear in search.
    public enum Source: String, CaseIterable, Sendable { case restaurant, packaged, fatSecret }
    public enum Unit: String, Sendable { case g, ml }

    public enum Measure: Hashable, Sendable {
        /// Nutrients for one serving, and what a serving is.
        case servings(Nutrients, label: String?)
        /// Nutrients for 100 g or ml, and the amount to start from.
        case weight(Nutrients, Unit, usual: Double)

        public var usual: Double {
            switch self { case .servings: 1; case .weight(_, _, let usual): usual }
        }

        public func total(for amount: Double) -> Nutrients {
            switch self {
            case .servings(let n, _): n * amount
            case .weight(let n, _, _): n * (amount / 100)
            }
        }
    }

    public var id: String
    public var source: Source
    public var name: String
    public var brand: String?
    /// The first is the one to start with.
    public var measures: [Measure]
    public var origin: FoodEntry.Origin?
    /// Found in the user's own diary, not online.
    public var isOwn = false
    /// The market the figures describe, such as "SG" or "JP".
    public var region: String?
    /// Some of protein, carbs and fat weren't published, so they count as 0.
    public var macrosIncomplete = false
    public var note: String?
    public var sourceName: String?
    public var sourceURL: URL?
    public var barcode: String?

    /// The name to log, such as "KFC Zinger". A brand already in the name isn't repeated.
    public var fullName: String {
        guard let brand else { return name }
        if name.lowercased().contains(brand.lowercased()) { return name }
        return source == .packaged ? "\(name) (\(brand))" : "\(brand) \(name)"
    }

    public func entry(_ measure: Measure, amount: Double, on day: DateKey, slot: MealSlot) -> FoodEntry {
        let one: (nutrients: Nutrients, servings: Double, label: String) = switch measure {
        case .servings(let n, let label): (n, amount, label ?? "1 serving")
        case .weight(_, let unit, _): (measure.total(for: amount), 1, "\(plain(amount))\(unit == .g ? "g" : " ml")")
        }
        return FoodEntry(
            date: day, slot: slot, name: fullName, nutrients: one.nutrients, servings: one.servings,
            servingLabel: one.label, source: .food, barcode: barcode, origin: origin
        )
    }
}

extension OnlineFood {
    /// Something logged before, to log again. If it was weighed, the weight can be changed.
    public init(own entry: FoodEntry) {
        self.init(id: "own:\(entry.id)", source: .packaged, name: entry.name, measures: [.servings(entry.nutrients, label: entry.servingLabel)], origin: entry.origin, isOwn: true, barcode: entry.barcode)
        if let weight = entry.servingLabel?.wholeMatch(of: /([0-9.]+) ?(g|ml)/), let amount = Double(weight.1), amount > 0 {
            measures.append(.weight(entry.nutrients * (100 / amount), weight.2 == "g" ? .g : .ml, usual: amount))
        }
    }
}

private func plain(_ n: Double) -> String { n == n.rounded() ? String(Int(n)) : String(n) }

// MARK: Reading what the services send

/// A number that may arrive as text. Anything else counts as missing.
struct LooseNumber: Decodable {
    var value: Double?

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        value = (try? c.decode(Double.self)) ?? (try? c.decode(String.self)).flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if value?.isFinite == false { value = nil }
    }
}

extension String {
    fileprivate var orNil: String? {
        let text = trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

private func rounded(_ kcal: Double, _ p: Double?, _ c: Double?, _ f: Double?, sugar: Double? = nil, sodium: Double? = nil) -> Nutrients {
    Nutrients(
        calories: roundHalfUp(kcal), protein: round1(p ?? 0), carbs: round1(c ?? 0), fat: round1(f ?? 0),
        sugar: sugar.map(round1), sodium: sodium.map(roundHalfUp)
    )
}

/// A row of our own restaurant table.
struct RestaurantRow: Decodable {
    var item_id: String
    var restaurant_name, item_name, variant, basis, confidence, region, notes, source_name, source_url: String?
    var serving_size_g, serving_size_ml, calories_kcal, protein_g, carbs_g, fat_g, sugar_g, sodium_mg: LooseNumber?

    /// Nil without calories, as there'd be nothing to log.
    var food: OnlineFood? {
        guard let kcal = calories_kcal?.value, let name = item_name?.orNil else { return nil }
        let p = protein_g?.value, c = carbs_g?.value, f = fat_g?.value
        let n = rounded(kcal, p, c, f, sugar: sugar_g?.value, sodium: sodium_mg?.value)
        let measure: OnlineFood.Measure = switch basis {
        case "per_100g": .weight(n, .g, usual: serving_size_g?.value ?? 100)
        case "per_100ml": .weight(n, .ml, usual: serving_size_ml?.value ?? 100)
        default: .servings(n, label: variant?.orNil)
        }
        return OnlineFood(
            id: "r:\(item_id)", source: .restaurant, name: name, brand: restaurant_name?.orNil, measures: [measure],
            origin: confidence == "Calculated" ? .calculated : .official, region: region?.orNil,
            macrosIncomplete: p == nil || c == nil || f == nil, note: notes?.orNil,
            sourceName: source_name?.orNil, sourceURL: source_url.flatMap(URL.init)
        )
    }
}

struct FatSecretReply: Decodable {
    struct Food: Decodable {
        var id, name: String
        var brand, url, serving: String?
        var calories_kcal, protein_g, carbs_g, fat_g: LooseNumber?

        var food: OnlineFood? {
            guard let kcal = calories_kcal?.value, let name = name.orNil else { return nil }
            let n = rounded(kcal, protein_g?.value, carbs_g?.value, fat_g?.value)
            let measure: OnlineFood.Measure = switch serving?.lowercased().filter({ !$0.isWhitespace }) {
            case "100g": .weight(n, .g, usual: 100)
            case "100ml": .weight(n, .ml, usual: 100)
            default: .servings(n, label: serving?.orNil)
            }
            return OnlineFood(
                id: "fs:\(id)", source: .fatSecret, name: name, brand: brand?.orNil, measures: [measure],
                origin: .estimated, sourceName: "FatSecret", sourceURL: url.flatMap(URL.init)
            )
        }
    }

    var foods: [Food]?
}

/// A product on Open Food Facts.
struct PackagedProduct: Decodable {
    /// One piece of text from the barcode lookup, a list from the search.
    enum Brands: Decodable {
        case text(String), list([String])

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            self = if let list = try? c.decode([String].self) { .list(list) } else { .text((try? c.decode(String.self)) ?? "") }
        }

        var first: String? {
            let name = switch self {
            case .text(let text): text.split(separator: ",").first.map(String.init)?.orNil
            case .list(let list): list.first?.orNil
            }
            // The search gives brands as tags: "xx:trader-joe-s", "xx:Pacific Foods".
            guard let name, let tag = name.wholeMatch(of: /[a-z]{2}:(.+)/)?.1 else { return name }
            return tag == tag.lowercased() ? tag.replacing("-", with: " ").capitalized : String(tag)
        }
    }

    var code, product_name, serving_size: String?
    var brands: Brands?
    var serving_quantity: LooseNumber?
    var nutriments: [String: LooseNumber]?

    private func nutrients(_ per: String) -> Nutrients? {
        func read(_ key: String) -> Double? { nutriments?["\(key)_\(per)"]?.value }
        guard let kcal = read("energy-kcal") ?? (read("energy-kj") ?? read("energy")).map({ $0 / 4.184 }) else { return nil }
        // Salt is 2.5 times its sodium, and both come in grams.
        let sodium = (read("sodium") ?? read("salt").map { $0 / 2.5 }).map { $0 * 1000 }
        return rounded(kcal, read("proteins"), read("carbohydrates"), read("fat"), sugar: read("sugars"), sodium: sodium)
    }

    func food(code asked: String? = nil) -> OnlineFood? {
        guard let code = (code ?? asked)?.orNil, let name = product_name?.orNil, let per100 = nutrients("100g") else { return nil }
        let grams = serving_quantity?.value.flatMap { $0 > 0 ? $0 : nil }
        // "240.0g" reads better as "240g".
        let label = serving_size?.orNil?.replacing(/(\d)\.0(?=\D|$)/) { $0.1 }
        let serving = nutrients("serving") ?? grams.map {
            let grams = $0
            func part(_ n: Double) -> Double { n * grams / 100 }
            return rounded(part(per100.calories), part(per100.protein), part(per100.carbs), part(per100.fat), sugar: per100.sugar.map(part), sodium: per100.sodium.map(part))
        }
        let weight = OnlineFood.Measure.weight(per100, .g, usual: grams ?? 100)
        return OnlineFood(
            id: "off:\(code)", source: .packaged, name: name, brand: brands?.first,
            measures: serving.map { [.servings($0, label: label), weight] } ?? [weight],
            origin: .packaged, sourceName: "Open Food Facts",
            sourceURL: URL(string: "https://world.openfoodfacts.org/product/\(code)"), barcode: code
        )
    }
}

// MARK: Asking them

/// Searches the three online sources. Nothing is cached, because FatSecret doesn't allow it.
public struct OnlineFoodClient: Sendable {
    public struct Supabase: Sendable {
        public let url: URL, key: String

        /// Nil when the app was built without them, which switches restaurants and FatSecret off.
        public init?(url: String?, key: String?) {
            guard let url = url.flatMap(URL.init), url.scheme == "https", let key, key.hasPrefix("sb_publishable_") || key.hasPrefix("ey") else { return nil }
            (self.url, self.key) = (url, key)
        }
    }

    public struct BadReply: Error { public var status: Int }

    public let supabase: Supabase?
    private let session: URLSession

    /// `agent` is the app's name and version, which Open Food Facts asks for.
    public init(supabase: Supabase?, agent: String, configuration: URLSessionConfiguration = .ephemeral) {
        self.supabase = supabase
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 12
        configuration.httpAdditionalHeaders = ["User-Agent": agent]
        session = URLSession(configuration: configuration)
    }

    public var sources: [OnlineFood.Source] { supabase == nil ? [.packaged] : OnlineFood.Source.allCases }

    public func search(_ source: OnlineFood.Source, for text: String) async throws -> [OnlineFood] {
        switch source {
        case .restaurant:
            let rows: [RestaurantRow] = try await post("rest/v1/rpc/search_restaurant_items", ["q": .text(text), "p_limit": .number(20)])
            return Self.sizesTogether(rows.compactMap(\.food))
        case .fatSecret:
            let reply: FatSecretReply = try await post("functions/v1/fatsecret-search", ["q": .text(text), "max": .number(20)])
            return (reply.foods ?? []).compactMap(\.food)
        case .packaged:
            struct Reply: Decodable { var hits: [PackagedProduct] }
            var url = URL(string: "https://search.openfoodfacts.org/search")!
            url.append(queryItems: [.init(name: "q", value: Self.plainWords(text)), .init(name: "page_size", value: "40"), .init(name: "fields", value: Self.fields)])
            let reply: Reply = try await get(url)
            var seen = Set<String>()
            return reply.hits.compactMap { $0.food() }.filter { seen.insert($0.id).inserted }
        }
    }

    /// Nil when nobody has added the product, or it has no calories.
    public func lookUp(barcode: String) async throws -> OnlineFood? {
        struct Reply: Decodable { var status: Int?; var product: PackagedProduct? }
        var url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode.filter(\.isNumber)).json")!
        url.append(queryItems: [.init(name: "fields", value: Self.fields)])
        do {
            let reply: Reply = try await get(url)
            return reply.status == 1 ? reply.product?.food(code: barcode) : nil
        } catch let error as BadReply where error.status == 404 {
            return nil
        }
    }

    private static let fields = "code,product_name,brands,nutriments,serving_size,serving_quantity"

    /// Puts the sizes of one dish next to each other, smallest first, and its figure per 100 g or ml last,
    /// so the quick + never logs 100 ml of a latte when a Tall is known. Otherwise the order stays.
    static func sizesTogether(_ foods: [OnlineFood]) -> [OnlineFood] {
        var names: [String] = []
        let groups = Dictionary(grouping: foods, by: \.fullName)
        for food in foods where !names.contains(food.fullName) { names.append(food.fullName) }
        func rank(_ food: OnlineFood) -> Double {
            if case .servings(let n, _) = food.measures[0] { n.calories } else { .infinity }
        }
        return names.flatMap { groups[$0]!.sorted { rank($0) < rank($1) } }
    }

    /// The search reads punctuation such as ":" and "(" as commands, so only words are sent.
    static func plainWords(_ text: String) -> String {
        text.split { !($0.isLetter || $0.isNumber || $0 == "'" || $0 == "%") }.joined(separator: " ")
    }

    private enum Value: Encodable {
        case text(String), number(Int)

        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self { case .text(let s): try c.encode(s); case .number(let n): try c.encode(n) }
        }
    }

    private func post<Reply: Decodable>(_ path: String, _ body: [String: Value]) async throws -> Reply {
        guard let supabase else { throw BadReply(status: 0) }
        var request = URLRequest(url: supabase.url.appending(path: path))
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(body)
        for (name, value) in ["apikey": supabase.key, "Authorization": "Bearer \(supabase.key)", "Content-Type": "application/json"] {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return try await send(request)
    }

    private func get<Reply: Decodable>(_ url: URL) async throws -> Reply { try await send(URLRequest(url: url)) }

    private func send<Reply: Decodable>(_ request: URLRequest) async throws -> Reply {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard 200..<300 ~= status else { throw BadReply(status: status) }
        return try JSONDecoder().decode(Reply.self, from: data)
    }
}
