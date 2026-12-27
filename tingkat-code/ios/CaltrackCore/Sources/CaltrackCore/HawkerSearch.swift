import Foundation

extension Hawker {
    /// Finds dishes by any words in their name or other names, best first. If nothing matches,
    /// tries initials ("ckt"), missing letters ("chknrice") and typos ("laska").
    public func search(_ text: String, limit: Int = 12) -> [Dish] {
        let query = Self.simplified(text)
        guard !query.isEmpty else { return [] }
        let exact = ranked(limit) { Self.exactScore(query, names: $0) }
        return exact.isEmpty ? ranked(limit) { Self.fuzzyScore(query, names: $0) } : exact
    }

    private func ranked(_ limit: Int, _ score: ([String]) -> Double) -> [Dish] {
        dishes
            .map { (dish: $0, score: score(([$0.name] + ($0.aliases ?? [])).map(Self.simplified))) }
            .filter { $0.score > 0 }
            .stablySorted { $0.score > $1.score }
            .prefix(limit)
            .map(\.dish)
    }

    private static func exactScore(_ query: String, names: [String]) -> Double {
        let words = query.split(separator: " ")
        return names.reduce(0) { best, name in
            guard words.allSatisfy({ name.contains($0) }) else { return best }
            var score = 1.0
            if name == query { score += 5 } else if name.hasPrefix(query) { score += 3 } else if name.contains(query) { score += 2 }
            if name == names[0] { score += 0.5 }
            return max(best, score)
        }
    }

    private static func fuzzyScore(_ query: String, names: [String]) -> Double {
        let letters = Array(query.utf8.filter { $0 != UInt8(ascii: " ") })
        let queryWords = query.split(separator: " ").map { Array($0.utf8) }
        return names.reduce(0) { best, name in
            var best = best
            let words = name.split(separator: " ").map { Array($0.utf8) }
            if letters.count >= 2 && words.map({ $0[0] }).starts(with: letters) { best = max(best, 3) }
            let closeEnough = queryWords.allSatisfy { q in
                q.count >= 3 && words.contains { typos(q, Array($0.prefix(q.count + 1))) <= (q.count >= 6 ? 2 : 1) }
            }
            if closeEnough { best = max(best, 2.5) }
            var matched = 0
            for letter in name.utf8 where matched < letters.count && letter == letters[matched] { matched += 1 }
            if matched == letters.count && letters.count >= 3 { best = max(best, 1 + Double(letters.count) / Double(name.utf8.count)) }
            return best
        }
    }

    /// Lowercase letters, digits and single spaces only. Accents go; anything else becomes a space.
    static func simplified(_ text: String) -> String {
        let kept = text.lowercased().decomposedStringWithCompatibilityMapping.unicodeScalars.map { c in
            ("a"..."z").contains(c) || ("0"..."9").contains(c) ? Character(c) : " "
        }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// Letters to add, remove or change to turn one word into the other. Swapping two neighbours counts as one.
    private static func typos(_ a: [UInt8], _ b: [UInt8]) -> Int {
        if abs(a.count - b.count) > 3 { return 99 }
        var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { d[i][0] = i }
        for j in 0...b.count { d[0][j] = j }
        for i in stride(from: 1, through: a.count, by: 1) {
            for j in stride(from: 1, through: b.count, by: 1) {
                d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] { d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1) }
            }
        }
        return d[a.count][b.count]
    }
}
