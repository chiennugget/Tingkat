import Foundation
import Testing
@testable import CaltrackCore

typealias Object = [String: Any]

/// Loads a file of the web app's answers (see `oldversion/src/lib/iosExport.test.ts`).
func fixture(_ name: String) throws -> Object {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? Object)
}

func jsonData(_ value: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed)
}

/// Differences between two JSON values, as readable paths. "*" in `web` accepts any text.
/// `tolerance` allows for the last digit of long calculations, relative to the size of the number.
func differences(_ swift: Any?, _ web: Any?, tolerance: Double = 0, at path: String = "") -> [String] {
    switch (swift, web) {
    case let (a as Object, b as Object):
        return Set(a.keys).union(b.keys).sorted().flatMap { differences(a[$0], b[$0], tolerance: tolerance, at: "\(path).\($0)") }
    case let (a as [Any], b as [Any]):
        if a.count != b.count { return ["\(path): \(a.count) items, web has \(b.count)"] }
        return zip(a, b).enumerated().flatMap { differences($1.0, $1.1, tolerance: tolerance, at: "\(path)[\($0)]") }
    case (is String, "*" as String):
        return []
    case let (a as NSNumber, b as NSNumber) where CFGetTypeID(a) == CFGetTypeID(b):
        let (x, y) = (a.doubleValue, b.doubleValue)
        return abs(x - y) <= tolerance * max(1, abs(y)) ? [] : ["\(path): \(x), web has \(y)"]
    case let (a as String, b as String) where a == b:
        return []
    case (nil, nil), (is NSNull, is NSNull), (nil, is NSNull):
        return []
    default:
        return ["\(path): \(swift ?? "missing"), web has \(web ?? "nothing")"]
    }
}

func entry(_ name: String, _ day: DateKey = "2026-12-26", _ slot: MealSlot = .lunch, kcal: Double = 100, at time: Double = 1) -> FoodEntry {
    FoodEntry(date: day, slot: slot, name: name, nutrients: Nutrients(calories: kcal, protein: 1, carbs: 2, fat: 3), source: .food, createdAt: time)
}
