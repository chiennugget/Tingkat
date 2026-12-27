import Foundation
import Testing
@testable import CaltrackCore

/// Each test replays the web app's inputs and must get the web app's answers.
struct WebParityTests {
    let hawker = Hawker.shared

    func order(_ dish: String, _ portion: String, _ oil: String) throws -> HawkerOrder {
        var order = HawkerOrder(try #require(hawker.dish(dish)))
        order.portion = try #require(hawker.portions.first { $0.id == portion })
        order.oil = try #require(hawker.oilLevels.first { $0.id == oil })
        return order
    }

    func check(_ order: HawkerOrder, _ answer: [Any]) throws {
        let n = order.nutrients
        #expect(order.name == answer[5] as? String)
        #expect([n.calories, n.protein, n.carbs, n.fat] == answer[4] as? [Double], "\(order.name)")
        let addOns = try #require(answer[3] as? [[Any]])
        #expect(order.addOns.map(\.addOn.id) == addOns.map { $0[0] as? String })
        #expect(order.addOns.map(\.count) == addOns.map { $0[1] as? Int })
    }

    @Test func everyDishAtEveryPortionAndOil() throws {
        let orders = try #require(try fixture("dishes")["orders"] as? [[Any]])
        #expect(orders.count == hawker.dishes.count * 12)
        for answer in orders {
            try check(order(answer[0] as! String, answer[1] as! String, answer[2] as! String), answer)
        }
    }

    @Test func addOns() throws {
        let steps = try #require(try fixture("dishes")["steps"] as? [Object])
        #expect(steps.count > 300)
        for step in steps {
            let answer = step["answer"] as! [Any]
            var order = try order(answer[0] as! String, answer[1] as! String, answer[2] as! String)
            for tap in step["taps"] as! [[Any]] {
                order.setCount(tap[1] as! Int, of: try #require(hawker.addOn(tap[0] as! String)))
            }
            try check(order, answer)
        }
    }

    @Test func search() throws {
        let searches = try #require(try fixture("search")["searches"] as? [[Any]])
        #expect(searches.count > 500)
        for s in searches {
            let query = s[0] as! String
            #expect(hawker.search(query).map(\.id) == s[1] as? [String], "searching \(query)")
        }
    }

    @Test func imports() throws {
        for test in try #require(try fixture("imports")["imports"] as? [Object]) {
            let name = test["name"] as! String
            let raw = Data((test["raw"] as! String).utf8)
            if let message = test["error"] as? String {
                let error = #expect(throws: ImportError.self, "\(name)") { try AppData(importing: raw) }
                if message == "not JSON" { #expect(error == .notJSON) } else { #expect(error?.errorDescription == message) }
            } else {
                // Comparing what Swift would write proves the web app can read it back, key by key.
                let written = try JSONSerialization.jsonObject(with: AppData(importing: raw).json())
                #expect(differences(written, test["data"]) == [], "\(name)")
            }
        }
    }

    @Test func diaries() throws {
        let diaries = try #require(try fixture("diaries")["diaries"] as? [Object])
        var estimates = 0, projections = 0
        for (i, diary) in diaries.enumerated() {
            let raw = try #require(diary["data"] as? Object)
            let answers = try #require(diary["answers"] as? Object)
            let data = try AppData(importing: jsonData(raw))
            #expect(differences(try JSONSerialization.jsonObject(with: data.json()), raw) == [])

            for day in answers["days"] as! [Object] {
                let date = day["date"] as! String
                let s = data.summary(of: date), week = data.weekBudget(on: date)
                let tdee = data.maintenanceEstimate(endingAt: date), projection = data.goalProjection(on: date)
                estimates += tdee == nil ? 0 : 1
                projections += projection == nil ? 0 : 1
                let mine: Object = [
                    "date": s.date, "goal": s.goal, "remaining": s.remaining, "logged": s.logged,
                    "food": try JSONSerialization.jsonObject(with: JSONEncoder().encode(s.food)),
                    // Not shown on the iPhone, so not calculated either.
                    "exercise": day["exercise"]!, "water": day["water"]!,
                    "streak": data.loggingStreak(on: date),
                    "average7": data.averageCalories(days: 7, endingAt: date) as Any? ?? NSNull(),
                    "average30": data.averageCalories(days: 30, endingAt: date) as Any? ?? NSNull(),
                    "week": [
                        "budget": week.budget, "eaten": week.eaten, "remaining": week.remaining, "daysLeft": week.daysLeft,
                        "perDayLeft": week.perDayLeft, "skippedDays": week.skippedDays,
                    ] as Object,
                    "tdee": tdee.map { [
                        "tdee": $0.calories, "avgIntake": $0.averageIntake, "kgPerWeek": $0.kgPerWeek,
                        "loggedDays": $0.loggedDays, "spanDays": $0.spanDays,
                    ] as Object } as Any? ?? NSNull(),
                    "projection": projection.map { [
                        "date": $0.date, "weeks": $0.weeks, "kgPerWeek": $0.kgPerWeek, "remainingKg": $0.remainingKg,
                    ] as Object } as Any? ?? NSNull(),
                ]
                #expect(differences(mine, day, tolerance: 1e-9) == [], "diary \(i), \(date)")
            }

            let trend: [Object] = data.weightTrend.map { ["date": $0.date, "weight": $0.weight, "trend": $0.trend] }
            #expect(differences(trend, answers["trend"], tolerance: 1e-9) == [], "diary \(i)")

            for slot in answers["slots"] as! [Object] {
                let meal = MealSlot(rawValue: slot["slot"] as! String)!
                let list = { (foods: [FoodSuggestion]) -> [[Any]] in foods.map { [$0.entry.id, $0.slotCount, $0.totalCount, $0.entry.createdAt] } }
                #expect(differences(list(data.recentFoods(for: meal)), slot["recent"]) == [], "diary \(i), recent \(meal)")
                #expect(differences(list(data.usualFoods(for: meal)), slot["usual"]) == [], "diary \(i), usual \(meal)")
            }

            let meals: [Object] = data.recentMeals(before: "2026-12-26").map {
                ["date": $0.date, "slot": $0.slot.rawValue, "entries": $0.entries.map(\.id), "calories": $0.calories]
            }
            #expect(differences(meals, answers["meals"], tolerance: 1e-9) == [], "diary \(i)")
            #expect(data.size == answers["size"] as? Int)
            #expect(data.backupSummary == answers["summary"] as? String)
        }
        // Guards against the made-up diaries never having enough data to test these.
        #expect(estimates > 2 && projections > 2)
    }

    @Test func goals() throws {
        for test in try #require(try fixture("rules")["goals"] as? [Object]) {
            let profile = try JSONDecoder().decode(Profile.self, from: jsonData(test["profile"]!))
            let kg = test["weightKg"] as! Double
            let maintenance = profile.maintenanceCalories(weightKg: kg)
            let mine: Object = [
                "profile": test["profile"]!, "weightKg": kg, "tdee": maintenance,
                "bmr": profile.restingCalories(weightKg: kg),
                "goals": try JSONSerialization.jsonObject(with: JSONEncoder().encode(profile.suggestedGoals(weightKg: kg))),
                "adaptive": profile.calorieGoal(maintenance: maintenance),
                "weeklyRate": Profile.weeklyRate(maintenance: maintenance, eating: 1800),
            ]
            #expect(differences(mine, test, tolerance: 1e-12) == [])
        }
    }

    @Test func roundingMacrosAndDates() throws {
        let rules = try fixture("rules")
        for r in rules["rounding"] as! [[Double]] {
            #expect(round1(r[0]) == r[1], "\(r[0])")
            #expect(roundHalfUp(r[0]) == r[2], "\(r[0])")
        }
        for m in rules["macros"] as! [[Double]] {
            #expect(Nutrients(calories: 0, protein: m[0], carbs: m[1], fat: m[2]).caloriesFromMacros == m[3])
        }
        for d in rules["dates"] as! [[Any]] {
            let day = Day.adding(d[1] as! Int, to: d[0] as! String)
            #expect(day == d[2] as? String)
            #expect(Day.week(of: day)[0] == d[3] as? String)
        }
    }

    @Test func backupRules() throws {
        let rules = try fixture("rules")
        for u in rules["uploads"] as! [[Any]] {
            var data = AppData()
            data.meta.onboarded = u[0] as! Bool
            data.weighIns = Day.last(u[1] as! Int, endingAt: "2026-12-26").map { WeighIn(date: $0, weightKg: 70) }
            #expect(BackupRules.blockingUpload(of: data, cloudSize: u[2] as? Int)?.rawValue == u[3] as? String, "\(u)")
        }
        for p in rules["prune"] as! [Object] {
            #expect(BackupRules.backupsToDelete(p["days"] as! [String], today: "2026-12-26") == p["remove"] as? [String])
        }
        for r in rules["retries"] as! [[Int]] {
            #expect(BackupRules.retryDelay(afterFailures: r[0]) == .milliseconds(r[1]))
        }
    }
}
