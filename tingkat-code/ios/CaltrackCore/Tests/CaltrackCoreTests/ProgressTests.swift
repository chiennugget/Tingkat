import Foundation
import Testing
@testable import CaltrackCore

struct ProgressTests {
    func food(_ day: DateKey, _ slot: MealSlot, _ kcal: Double, servings: Double = 1) -> FoodEntry {
        FoodEntry(date: day, slot: slot, name: "Food", nutrients: Nutrients(calories: kcal, protein: 10, carbs: 20, fat: 5), servings: servings, source: .quick)
    }

    @Test func averagesLeaveOutDaysWithNothingLogged() {
        var data = AppData()
        data.settings.goals.calories = 1000
        data.entries = [
            food("2026-12-26", .lunch, 600), food("2026-12-26", .dinner, 200, servings: 2),
            food("2026-12-24", .lunch, 1200), food("2026-12-19", .lunch, 9000),
        ]
        let s = data.rangeSummary(days: 7, endingAt: "2026-12-26")
        #expect(s.days.count == 7 && s.days.first?.date == "2026-12-20")
        #expect(s.loggedDays == 2)
        #expect(s.average == Nutrients(calories: 1100, protein: 20, carbs: 40, fat: 10))
        // Exactly on the goal counts as on target.
        #expect(s.daysOnTarget == 1)
        #expect(s.meals.map(\.calories) == [0, 900, 0, 200])
        #expect(abs(s.meals.reduce(0) { $0 + $1.share } - 1) < 1e-12)
        #expect(s.days == Day.last(7, endingAt: "2026-12-26").map(data.summary(of:)))
    }

    @Test func anEmptyRangeIsAllZeros() {
        let s = AppData().rangeSummary(days: 30, endingAt: "2026-12-26")
        #expect(s.loggedDays == 0 && s.average == .zero && s.weightChangeKg == nil)
        #expect(s.meals.allSatisfy { $0.share == 0 })
    }

    @Test func weightChangeStartsFromTheTrendBeforeTheRange() throws {
        var data = AppData()
        data.weighIns = [WeighIn(date: "2026-12-26", weightKg: 70)]
        #expect(data.rangeSummary(days: 7, endingAt: "2026-12-26").weightChangeKg == nil)
        #expect(data.weightChangeThisWeek == nil)
        data.weighIns += [WeighIn(date: "2026-12-10", weightKg: 72), WeighIn(date: "2026-12-22", weightKg: 71)]
        let trend = data.weightTrend
        #expect(data.rangeSummary(days: 7, endingAt: "2026-12-26").weightChangeKg == trend[2].trend - trend[0].trend)
        #expect(data.weightChangeThisWeek == trend[2].trend - trend[0].trend)
        // Nothing that old, so it starts from the first weigh-in in the range.
        #expect(data.rangeSummary(days: 90, endingAt: "2026-12-26").weightChangeKg == trend[2].trend - trend[0].trend)
    }

    @Test func spreadsheetsMatchTheWebAppsLayout() {
        var data = AppData()
        data.entries = [
            FoodEntry(date: "2026-12-26", slot: .dinner, name: "Mum's \"special\", large", nutrients: Nutrients(calories: 333, protein: 10.25, carbs: 20, fat: 5), servings: 1.5, source: .quick, createdAt: 2),
            FoodEntry(date: "2026-12-26", slot: .lunch, name: "Kopi", nutrients: Nutrients(calories: 60, protein: 1, carbs: 11, fat: 1.5), source: .quick, createdAt: 1),
        ]
        data.weighIns = [WeighIn(date: "2026-12-26", weightKg: 70.04, note: "after holiday"), WeighIn(date: "2026-12-20", weightKg: 71.5)]
        #expect(data.diaryCSV == """
        date,meal,name,servings,calories,protein_g,carbs_g,fat_g
        2026-12-26,lunch,"Kopi",1,60,1,11,1.5
        2026-12-26,dinner,"Mum's ""special"", large",1.5,500,15.4,30,7.5
        """)
        #expect(data.weightCSV == "date,weight_kg,note\n2026-12-20,71.5,\"\"\n2026-12-26,70,\"after holiday\"")
    }

    @Test(arguments: ["Asia/Singapore", "America/New_York", "Pacific/Apia"])
    func daysSurviveTheTripThroughADate(_ zone: String) throws {
        let zone = try #require(TimeZone(identifier: zone))
        for key in ["2026-12-26", "2026-03-08", "2024-02-29", "2027-01-01"] {
            #expect(Day.key(for: Day.date(key, in: zone), in: zone) == key)
        }
    }
}

@MainActor
struct UndoTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "caltrack-undo-\(UUID())")

    @Test func undoPutsBackOnlyWhatItsOwnChangeTouched() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let s = DiaryStore(folder: folder), day = DiaryChange.Scope.day("2026-12-26")
        let laksa = entry("Laksa"), kopi = entry("Kopi")
        s.change("Add Laksa", in: day) { $0.log(laksa) }
        s.change("Delete Laksa", in: day) { $0.deleteEntries([laksa.id]) }
        s.change("Add Weight", in: .weight) { $0.log(WeighIn(date: "2026-12-26", weightKg: 70)) }
        s.edit { $0.log(kopi) }
        #expect(s.undoName(in: day) == "Delete Laksa" && s.undoName(in: .goals) == nil)

        s.undo(in: day)
        #expect(Set(s.data.entries.map(\.id)) == [laksa.id, kopi.id])
        #expect(s.data.weighIns.count == 1)
        s.undo(in: day)
        #expect(s.data.entries.map(\.id) == [kopi.id])
        #expect(s.undoName(in: day) == nil && s.undoName(in: .weight) == "Add Weight")
        s.undo(in: day)
        #expect(DiaryStore(folder: folder).data == s.data)
    }

    @Test func undoingAnEditKeepsLaterEditsToOtherFood() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let s = DiaryStore(folder: folder)
        var a = entry("A"), b = entry("B")
        s.edit { $0.entries = [a, b] }
        a.servings = 2
        s.change("Edit", in: .day(a.date)) { $0.update(a) }
        b.servings = 3
        s.edit { $0.update(b) }
        s.undo(in: .day(a.date))
        #expect(s.data.entries.map(\.servings) == [1, 3])
    }

    @Test func undoingAnImportBringsTheOldDiaryBack() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let s = DiaryStore(folder: folder)
        s.edit { $0.log(entry("Laksa")); $0.meta.onboarded = true; $0.water = ["2026-12-26": 500] }
        let before = s.data
        var imported = AppData()
        imported.settings.weightUnit = .lb
        imported.log(entry("Kopi"))
        s.change("Import", in: .diary) { $0 = imported }
        s.undo(in: .diary)
        #expect(s.data == before)
    }

    @Test func deletingEverythingLeavesNoCopyOnThePhone() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let s = DiaryStore(folder: folder)
        s.change("Add", in: .weight) { $0.log(entry("Laksa")) }
        s.edit { $0.log(entry("Kopi")) }
        #expect(s.deleteEverything())
        #expect(s.data == AppData() && s.undoName(in: .weight) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        #expect(DiaryStore(folder: folder).data == AppData())
    }
}
