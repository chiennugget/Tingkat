import Foundation
import Testing
@testable import CaltrackCore

struct MealTimeTests {
    private let zone = TimeZone(identifier: "Asia/Singapore")!
    private func at(_ minute: Double, on day: DateKey = "2026-12-26") -> Date { Day.date(day, minute: minute, in: zone) }

    @Test func aTimeOnADay() {
        #expect(at(1170).timeIntervalSince1970 == 1_798_284_600) // 26 December 2026, 11:30 UTC
        #expect(Day.minute(of: at(1170), in: zone) == 1170)
        #expect(Day.key(for: at(0), in: zone) == "2026-12-26" && Day.key(for: at(1439), in: zone) == "2026-12-26")
    }

    @Test func theTimeSetComesFirstThenWhenItWasLoggedThenTheUsualTime() {
        var e = entry("Laksa", "2026-12-26", .dinner, at: at(1201).milliseconds)
        #expect(e.time(in: zone) == at(1201))
        e.minute = 1080
        #expect(e.time(in: zone) == at(1080))
        // Logged the next day, so when it was logged says nothing about the meal.
        e.minute = nil
        e.createdAt = at(600, on: "2026-12-27").milliseconds
        #expect(e.time(in: zone) == at(1140))
        e.slot = .breakfast
        #expect(e.time(in: zone) == at(510))
    }

    @Test func newestFirstGoesByWhenItWasEaten() {
        let late = at(600, on: "2026-12-27").milliseconds
        var moved = entry("Moved", at: at(1300).milliseconds)
        moved.minute = 60
        let foods = [entry("Kopi", "2026-12-26", .breakfast, at: late), moved, entry("Laksa", "2026-12-26", .dinner, at: late),
                     entry("Teh", "2026-12-26", .dinner, at: late + 1), entry("Rice", at: at(780).milliseconds)]
        #expect(foods.newestFirst(in: zone).map(\.name) == ["Teh", "Laksa", "Rice", "Kopi", "Moved"])
    }

    @Test func theTimeSurvivesSavingAndIsLeftOutWhenUnset() throws {
        var data = AppData()
        data.log(entry("Kopi"))
        #expect(!String(decoding: try data.json(), as: UTF8.self).contains("minute"))
        data.entries[0].minute = 0
        #expect(try AppData(importing: data.json()).entries == data.entries)
    }

    @Test(arguments: ["-1", "1440", "\"7:30\"", "null"]) func anImpossibleTimeIsIgnored(_ value: String) throws {
        let file = #"{"version": 2, "entries": [{"id": "a", "date": "2026-12-26", "slot": "lunch", "name": "Laksa", "minute": \#(value)}]}"#
        let entries = try AppData(importing: Data(file.utf8)).entries
        #expect(entries.count == 1 && entries[0].minute == nil)
    }

    @Test func eatingItAgainIsANewTime() {
        var data = AppData(), e = entry("Laksa")
        e.minute = 700
        data.log(e)
        #expect(e.again(on: "2026-12-27", slot: .lunch).minute == nil)
        #expect(data.copyEntries(from: e.date, to: "2026-12-27").map(\.minute) == [nil])
    }
}
