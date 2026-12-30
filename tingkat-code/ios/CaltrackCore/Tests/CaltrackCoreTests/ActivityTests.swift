import Foundation
import Testing
@testable import CaltrackCore

struct ActivityTests {
    @Test(arguments: [
        (0, 10_000, StepMood.asleep), (2_999, 10_000, .asleep), (2_999.6, 10_000, .awake), (3_000, 10_000, .awake), (6_999, 10_000, .awake),
        (7_000, 10_000, .nearly), (9_999, 10_000, .nearly), (10_000, 10_000, .reached), (25_000, 10_000, .reached),
        (1_799, 6_000, .asleep), (1_800, 6_000, .awake), (4_199, 6_000, .awake), (4_200, 6_000, .nearly), (6_000, 6_000, .reached),
    ])
    func moodFollowsTheShareOfTheGoal(_ steps: Double, _ goal: Double, _ mood: StepMood) {
        #expect(StepMood(steps: steps, goal: goal) == mood)
    }

    @Test func caloriesComeFromHealthOrElseFromDistanceAndWeight() {
        #expect(ActivityDay(date: "2026-12-29", steps: 5761, distanceKm: 4.16, calories: 535).burned(weightKg: 70) == .recorded(535))
        let day = ActivityDay(date: "2026-12-29", steps: 5000, distanceKm: 4)
        #expect(day.burned(weightKg: 70) == .estimated(140))
        #expect(day.burned(weightKg: nil) == .needsWeight)
        #expect(ActivityDay(date: "2026-12-29", steps: 5000).burned(weightKg: 70) == .missing)
        // Just after midnight there is nothing yet, and that is a real 0.
        let new = ActivityDay(date: "2026-12-29")
        #expect(new.distance == 0 && new.burned(weightKg: nil) == .recorded(0))
    }

    @Test func averageLeavesOutDaysWithoutSteps() {
        #expect([ActivityDay(date: "2026-12-28", steps: 4000), ActivityDay(date: "2026-12-29"), ActivityDay(date: "2026-12-30", steps: 8000)].averageSteps == 6000)
        #expect([ActivityDay(date: "2026-12-29")].averageSteps == nil)
    }

    @Test func aWidgetTellsNothingYetFromNothingToRead() {
        let today = "2026-12-30", before = ["2026-12-29": ActivityDay(date: "2026-12-29", steps: 9000, distanceKm: 6)]
        // Early in the day: a real 0, because Health had steps yesterday.
        let early = ActivityGlance(week: before, weightKg: 70, on: today)
        #expect(early.steps == 0 && early.distanceKm == 0 && early.burned == .recorded(0))
        // Nothing all week, which is also what a refused permission looks like.
        let empty = ActivityGlance(week: [:], weightKg: 70, on: today)
        #expect(empty.steps == nil && empty.distanceKm == nil && empty.burned == .missing)
        // Only calories allowed.
        let calories = ActivityGlance(week: [today: ActivityDay(date: today, calories: 210)], weightKg: nil, on: today)
        #expect(calories.steps == nil && calories.burned == .recorded(210))
    }

    @Test func aWidgetEstimatesLikeTheApp() {
        let today = "2026-12-30", day = ActivityDay(date: today, steps: 5000, distanceKm: 4)
        // Calories yesterday don't make today's missing ones a 0.
        let week = [today: day, "2026-12-29": ActivityDay(date: "2026-12-29", steps: 100, distanceKm: 0.1, calories: 300)]
        #expect(ActivityGlance(week: week, weightKg: 70, on: today).burned == day.burned(weightKg: 70))
        #expect(ActivityGlance(week: week, weightKg: nil, on: today).burned == .needsWeight)
    }

    @Test func aWidgetStartsAgainAtMidnight() throws {
        let today = "2026-12-30", next = "2026-12-31"
        let read = ActivityGlance(week: [today: ActivityDay(date: today, steps: 5000, distanceKm: 4)], weightKg: 70, on: today)
        #expect(read.on(today) == read)
        let new = read.on(next)
        #expect(new.steps == 0 && new.distanceKm == 0 && new.burned == .recorded(0) && new.date == next)
        // What was never readable doesn't turn into a 0.
        let empty = ActivityGlance(week: [:], weightKg: nil, on: today).on(next)
        #expect(empty.steps == nil && empty.burned == .missing)
        #expect(try JSONDecoder().decode(ActivityGlance.self, from: JSONEncoder().encode(read)) == read)
    }

    func workout(_ id: String, _ source: String, _ from: Double, _ to: Double, km: Double? = nil, kcal: Double? = nil) -> Workout {
        Workout(id: id, name: "Run", start: Date(timeIntervalSince1970: from * 60), end: Date(timeIntervalSince1970: to * 60), source: source, distanceKm: km, calories: kcal)
    }

    @Test func aSessionSavedByTwoAppsShowsOnce() {
        // The copy with more figures wins, whichever comes first.
        let hevy = workout("a", "Hevy", 0, 60), strava = workout("b", "Strava", 3, 58, km: 5, kcal: 300)
        #expect([hevy, strava].withoutDuplicates.map(\.id) == ["b"])
        #expect([strava, hevy].withoutDuplicates.map(\.id) == ["b"])
        #expect([workout("a", "Hevy", 0, 50), workout("b", "Strava", 0, 60)].withoutDuplicates.map(\.id) == ["b"])
    }

    @Test func separateSessionsAllShowNewestFirst() {
        // Back to back, a short run inside a gym session, and two from the same app.
        #expect([workout("a", "Hevy", 0, 60), workout("b", "Strava", 60, 90)].withoutDuplicates.map(\.id) == ["b", "a"])
        #expect([workout("a", "Hevy", 0, 60), workout("b", "Strava", 45, 60, km: 2)].withoutDuplicates.map(\.id) == ["b", "a"])
        #expect([workout("a", "Hevy", 0, 60), workout("b", "Hevy", 5, 60)].withoutDuplicates.count == 2)
        #expect([Workout]().withoutDuplicates.isEmpty)
    }

    @Test func weighInsFromHealthNeverReplaceYours() {
        var data = AppData()
        data.weighIns = [WeighIn(date: "2026-12-28", weightKg: 70)]
        let health = [
            WeighIn(date: "2026-12-26", weightKg: 72), WeighIn(date: "2026-12-28", weightKg: 71), WeighIn(date: "2026-12-29", weightKg: 69.5),
            WeighIn(date: "2026-12-29", weightKg: 70.5), WeighIn(date: "2026-12-30", weightKg: 2),
        ]
        let new = data.newWeighIns(from: health, since: "2026-12-27", seen: [])
        #expect(new == [WeighIn(date: "2026-12-29", weightKg: 69.5)])
        // Added, then deleted: it stays deleted.
        #expect(data.newWeighIns(from: health, since: "2026-12-27", seen: Set(health.map(\.date))).isEmpty)
    }

    @Test func stepGoalSurvivesABackupAndOldFilesStillOpen() throws {
        var data = AppData()
        #expect(data.settings.dailySteps == 10_000)
        #expect(try !String(decoding: data.json(), as: UTF8.self).contains("stepGoal"))
        #expect(try AppData(importing: data.json()).settings.stepGoal == nil)
        data.settings.stepGoal = 7500
        #expect(try AppData(importing: data.json()).settings.dailySteps == 7500)
        for bad: Any in [0, -5, "lots", true] {
            let file = try jsonData(["version": 2, "settings": ["stepGoal": bad]])
            #expect(try AppData(importing: file).settings.dailySteps == 10_000)
        }
    }

    @MainActor @Test func undoPutsTheStepGoalBack() {
        let folder = FileManager.default.temporaryDirectory.appending(path: "caltrack-steps-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = DiaryStore(folder: folder)
        store.change("Edit Step Goal", in: .steps) { $0.settings.stepGoal = 8000 }
        store.undo(in: .steps)
        #expect(store.data.settings.stepGoal == nil)
    }
}
