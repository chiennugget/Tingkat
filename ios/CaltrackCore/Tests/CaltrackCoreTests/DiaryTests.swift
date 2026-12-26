import Foundation
import Testing
@testable import CaltrackCore

struct DiaryEditTests {
    @Test func loggingASavedMealCountsAsUsingIt() {
        var data = AppData()
        let meal = SavedMeal(id: "m", name: "Kopi", nutrients: .zero)
        data.save(meal)
        var e = entry("Kopi")
        e.savedMealId = "m"
        data.log(e, now: 9)
        data.log(entry("Laksa"), now: 10)
        #expect(data.savedMeals[0].useCount == 1)
        #expect(data.savedMeals[0].lastUsed == 9)
        #expect(data.entries.count == 2)
    }

    @Test func updateAndDelete() {
        var data = AppData()
        var a = entry("A"), b = entry("B")
        a.id = "a"
        b.id = "b"
        data.log(a)
        data.log(b)
        a.servings = 2
        data.update(a)
        #expect(data.entries.map(\.servings) == [2, 1])
        data.deleteEntries(["a"])
        #expect(data.entries == [b])
    }

    @Test func copyingAMealKeepsItsOrderAndLeavesTheOriginal() {
        var data = AppData()
        data.log(entry("Second", at: 2))
        data.log(entry("First", at: 1))
        data.log(entry("Dinner", "2026-12-26", .dinner))
        let copies = data.copyEntries(from: "2026-12-26", slot: .lunch, to: "2026-12-27", slot: .dinner, now: 100)
        #expect(copies.map(\.name) == ["First", "Second"])
        #expect(copies.map(\.createdAt) == [100, 101])
        #expect(copies.allSatisfy { $0.date == "2026-12-27" && $0.slot == .dinner })
        #expect(Set(data.entries.map(\.id)).count == 5)
        #expect(data.copyEntries(from: "2020-01-01", to: "2026-12-27").isEmpty)
    }

    @Test func copyingChosenDishesLeavesTheRest() {
        var data = AppData()
        let laksa = entry("Laksa"), kopi = entry("Kopi")
        data.log(laksa)
        data.log(kopi)
        #expect(data.copyEntries(from: laksa.date, to: "2026-12-27", only: [kopi.id]).map(\.name) == ["Kopi"])
        #expect(data.entries(on: "2026-12-27").count == 1)
    }

    @Test func oneWeighInPerDay() {
        var data = AppData()
        data.log(WeighIn(date: "2026-12-26", weightKg: 70))
        data.log(WeighIn(date: "2026-12-26", weightKg: 71))
        #expect(data.weighIns == [WeighIn(date: "2026-12-26", weightKg: 71)])
    }

    @Test func undoingASavedMealDelete() {
        var data = AppData()
        let meal = SavedMeal(name: "Teh", nutrients: .zero)
        data.save(meal)
        data.deleteSavedMeal(meal.id)
        #expect(data.savedMeals.isEmpty)
        data.save(meal)
        data.save(meal)
        #expect(data.savedMeals == [meal])
    }

    @Test func restoringCountsAsSetUpAndBackedUp() {
        var data = AppData()
        #expect(data.restored(now: 5).meta.onboarded)
        #expect(data.restored(now: 5).meta.lastBackupAt == 5)
        data.meta.lastBackupAt = 3
        #expect(data.restored(now: 5).meta.lastBackupAt == 3)
        #expect(data.hasSameDiary(as: data.restored()))
        data.log(entry("Laksa"))
        #expect(!data.hasSameDiary(as: AppData()))
    }

    @Test func daysFollowThePhonesTimeZone() throws {
        let moment = Date(timeIntervalSince1970: 1_798_214_400) // 25 December 2026, 16:00 UTC
        #expect(Day.key(for: moment, in: try #require(TimeZone(identifier: "UTC"))) == "2026-12-25")
        #expect(Day.key(for: moment, in: try #require(TimeZone(identifier: "Asia/Singapore"))) == "2026-12-26")
    }

    @Test func sameFoodWhateverTheSpacingAndCapitals() {
        #expect(entry(" LAKSA ", kcal: 589.4).foodKey == entry("Laksa", kcal: 589).foodKey)
        #expect(entry("Laksa", kcal: 700).foodKey != entry("Laksa", kcal: 589).foodKey)
    }

    @Test func absurdNumbersInABackupDontCrash() throws {
        let raw = #"{"version":2,"entries":[{"date":"2026-12-26","slot":"lunch","name":"A","nutrients":{"calories":1e300},"servings":1e200},{"date":"0000-00-00","slot":"lunch","name":"B"}],"weighIns":[{"date":"0000-00-00","weightKg":1e300},{"date":"9999-99-99","weightKg":1},{"date":"2026-12-26","weightKg":70}]}"#
        let data = try AppData(importing: Data(raw.utf8))
        #expect(data.recentFoods(for: .lunch).count == 2)
        #expect(data.recentMeals(before: "2026-12-26").isEmpty)
        #expect(data.weightTrend.count == 3)
        #expect(data.loggingStreak(on: "2026-12-26") == 1)
        _ = (data.weekBudget(on: "2026-12-26"), data.maintenanceEstimate(endingAt: "2026-12-26"), data.goalProjection(on: "2026-12-26"), data.backupSummary)
    }

    @Test func weightUnits() {
        #expect(Weight.display(70, in: .kg) == 70)
        #expect(Weight.display(70, in: .lb) == 154.3)
        #expect(Weight.display(Weight.kg(from: 154.3, in: .lb), in: .lb) == 154.3)
    }
}

@MainActor
final class DiaryStoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "caltrack-\(UUID())")
    var file: URL { folder.appending(path: "diary.json") }
    var previous: URL { folder.appending(path: "diary-previous.json") }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func store() -> DiaryStore { DiaryStore(folder: folder) }

    func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @Test func aNewPhoneStartsEmpty() {
        let s = store()
        #expect(s.data == AppData())
        #expect(s.problem == nil)
    }

    @Test func everyChangeIsOnDiskAtOnce() {
        let s = store()
        for name in ["Kopi", "Laksa", "Teh"] {
            s.edit { $0.log(entry(name)) }
            #expect(store().data == s.data)
        }
        #expect(!s.saveFailed)
    }

    @Test(arguments: ["", "{\"version\": 2, \"entr", "[]", "hello"])
    func aDamagedFileIsNeverOverwritten(_ text: String) throws {
        let first = store()
        first.edit { $0.log(entry("Kopi")) }
        first.edit { $0.log(entry("Laksa")) }
        try write(text, to: file)

        let s = store()
        #expect(s.problem?.reason == .damaged)
        #expect(s.problem?.lastGoodCopy?.entries.map(\.name) == ["Kopi"])
        s.edit { $0.log(entry("Teh")) }
        #expect(s.saveFailed)
        #expect(try String(contentsOf: file, encoding: .utf8) == text)
        // Still asking after the app is closed and reopened.
        #expect(store().problem != nil)

        #expect(s.resolveProblem(with: try #require(s.problem?.lastGoodCopy)))
        #expect(s.problem == nil && !s.saveFailed)
        #expect(store().data.entries.map(\.name) == ["Kopi"])
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("diary-unreadable") }
        #expect(kept.count == 1)
        #expect(try String(contentsOf: folder.appending(path: kept[0]), encoding: .utf8) == text)
    }

    @Test func aFileFromANewerVersionIsLeftAlone() throws {
        try write("{\"version\": 3}", to: file)
        let s = store()
        #expect(s.problem == .init(reason: .newerVersion, lastGoodCopy: nil))
        s.edit { $0.log(entry("Teh")) }
        #expect(try String(contentsOf: file, encoding: .utf8) == "{\"version\": 3}")
    }

    @Test func aMissingFileFallsBackToTheLastGoodCopy() throws {
        let s = store()
        s.edit { $0.log(entry("Kopi")) }
        s.edit { $0.log(entry("Laksa")) }
        try FileManager.default.removeItem(at: file)
        #expect(store().data.entries.map(\.name) == ["Kopi"])

        try FileManager.default.removeItem(at: file.deletingLastPathComponent())
        try write("junk", to: previous)
        #expect(store().problem?.reason == .damaged)
    }

    @Test func aFailedSaveIsReportedAndCanBeRetried() throws {
        // A file where the folder should be makes every write fail.
        try Data().write(to: folder)
        let s = store()
        s.edit { $0.log(entry("Kopi")) }
        #expect(s.saveFailed)
        #expect(s.data.entries.count == 1)
        try FileManager.default.removeItem(at: folder)
        s.retrySave()
        #expect(!s.saveFailed)
        #expect(store().data == s.data)
    }

    @Test func aBigDiarySavesQuickly() {
        let s = store()
        var big = AppData()
        big.entries = (0..<10_000).map { entry("Char kway teow (large, extra oily)", Day.adding(-$0 / 10, to: "2026-12-26"), at: Double($0)) }
        s.edit { $0 = big }
        let time = ContinuousClock().measure { s.edit { $0.log(entry("Kopi")) } }
        #expect(time < .seconds(1), "took \(time)")
        print("Saving 10,000 entries took \(time)")
        #expect(store().data == s.data)
    }
}
