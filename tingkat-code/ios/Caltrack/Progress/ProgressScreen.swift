import CaltrackCore
import SwiftUI

struct ProgressScreen: View {
    enum Range: Int, CaseIterable { case week = 7, month = 30, quarter = 90 }

    var today: DateKey
    @Environment(DiaryStore.self) private var store
    @State private var range = Range.week

    var body: some View {
        let data = store.data, unit = data.settings.weightUnit
        let summary = data.rangeSummary(days: range.rawValue, endingAt: today)
        NavigationStack {
            List {
                WeekSection(week: data.weekBudget(on: today), goal: data.settings.goals.calories)
                Section {
                    CaloriesChart(summary: summary, goal: data.settings.goals.calories, today: today, range: $range)
                    if summary.loggedDays > 0 {
                        LabeledContent("On Target", value: "\(summary.daysOnTarget) of \(summary.loggedDays) logged days")
                    }
                    LabeledContent("Logged in a Row", value: days(data.loggingStreak(on: today)))
                    if let change = summary.weightChangeKg { LabeledContent("Trend Weight", value: unit.change(change)) }
                } header: {
                    Text("Last \(range.rawValue) Days")
                }
                .headerProminence(.increased)
                if summary.loggedDays > 0 {
                    Section {
                        Tiers(amounts: summary.average, goals: data.settings.goals).padding(.vertical, 8)
                    } header: { Text("Average Macros") } footer: { Text("For each logged day, against your daily goals.") }
                        .headerProminence(.increased)
                    Section("Calories by Meal") { ForEach(summary.meals, id: \.slot) { MealShare(meal: $0) } }
                        .headerProminence(.increased)
                }
                MaintenanceSection(today: today)
            }
            .tabTitle("Progress")
            .toolbar { UndoButton(scope: .goals) }
        }
        #if DEBUG
        .task { range = Range(rawValue: UserDefaults.standard.integer(forKey: "range")) ?? range }
        #endif
    }
}

private func days(_ count: Int) -> String { "\(count) \(count == 1 ? "day" : "days")" }

private struct WeekSection: View {
    var week: WeekBudget, goal: Double

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(abs(week.remaining).whole) kcal").font(.largeTitle.bold()).contentTransition(.numericText())
                    Text(week.remaining < 0 ? "Over for the week" : "Remaining until Sunday").font(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                ShareBar(fraction: week.budget > 0 ? week.eaten / week.budget : 0)
            }
            .padding(.vertical, 8)
            LabeledContent("Eaten", value: "\(week.eaten.whole) of \(week.budget.whole) kcal")
            // Only when it's a sensible figure: "eat 3,600 a day" isn't advice.
            if week.daysLeft > 1, week.remaining > 0, week.perDayLeft <= goal {
                LabeledContent("To Stay on Track", value: "\(week.perDayLeft.whole) kcal a day")
            } else {
                LabeledContent("Left in the Week", value: days(week.daysLeft))
            }
        } header: {
            Text("This Week")
        } footer: {
            if week.skippedDays > 0 { Text("\(days(week.skippedDays)) with nothing logged \(week.skippedDays == 1 ? "is" : "are") left out.") }
        }
        .headerProminence(.increased)
    }
}

private struct MealShare: View {
    var meal: RangeSummary.Meal

    var body: some View {
        VStack(spacing: 8) {
            LabeledContent(meal.slot.title) {
                Text("\(Text("\(meal.calories.whole) kcal").foregroundStyle(.primary)) · \((meal.share * 100).whole)%")
            }
            ShareBar(fraction: meal.share)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct MaintenanceSection: View {
    var today: DateKey
    @Environment(DiaryStore.self) private var store

    var body: some View {
        let data = store.data, unit = data.settings.weightUnit
        Section {
            if let estimate = data.maintenanceEstimate(endingAt: today) {
                LabeledContent("Your Maintenance", value: "\(estimate.calories.whole) kcal a day")
                LabeledContent("You Ate", value: "\(estimate.averageIntake.whole) kcal a day")
                LabeledContent("Your Weight Moved", value: "\(unit.change(estimate.kgPerWeek)) a week")
            } else {
                let start = Day.adding(-27, to: today)
                let weighIns = data.weighIns.filter { $0.date >= start && $0.date <= today }.map(\.date)
                LabeledContent("Days Logged", value: "\(data.rangeSummary(days: 28, endingAt: today).loggedDays) of 10")
                LabeledContent("Weigh-Ins", value: "\(weighIns.count) of 3")
                LabeledContent("Days Between Weigh-Ins", value: "\(weighIns.isEmpty ? 0 : Day.between(weighIns.min()!, weighIns.max()!)) of 14")
            }
        } header: {
            Text("Real Maintenance")
        } footer: {
            if data.maintenanceEstimate(endingAt: today) != nil {
                Text("Worked out from the last 4 weeks of food and weigh-ins. That’s usually closer than any formula.")
            } else {
                Text("With this much logged in the last 4 weeks, the app can work out how much you really burn.")
            }
        }
        .headerProminence(.increased)
        suggestion
    }

    @ViewBuilder private var suggestion: some View {
        let data = store.data, unit = data.settings.weightUnit, goal = data.settings.goals.calories
        if let profile = data.settings.profile, profile.goal != .maintain, let estimate = data.maintenanceEstimate(endingAt: today) {
            let better = profile.calorieGoal(maintenance: estimate.calories)
            let rate = Profile.weeklyRate(maintenance: estimate.calories, eating: better)
            if abs(better - goal) >= 50 {
                Section {
                    Button("Change Goal to \(better.whole) kcal") {
                        withAnimation(.state) { store.change("Change Goal", in: .goals) { $0.settings.goals.calories = better } }
                    }
                } footer: {
                    // The suggestion never goes below a safe floor, and then the real rate is slower than the one asked for.
                    if profile.goal == .lose && rate < profile.ratePerWeekKg - 0.05 {
                        Text("Your goal is \(goal.whole) kcal now. \(better.whole) is the lowest the app suggests, so you’d lose about \(unit.text(rate)) a week, not \(unit.text(profile.ratePerWeekKg)).")
                    } else {
                        Text("Your goal is \(goal.whole) kcal now. This one fits \(profile.goal == .lose ? "losing" : "gaining") \(unit.text(profile.ratePerWeekKg)) a week.")
                    }
                }
            }
        }
        if let projection = data.goalProjection(on: today), let goalKg = data.settings.profile?.goalWeightKg {
            Section {
                LabeledContent("Reach \(unit.text(goalKg))", value: projection.date.date.formatted(.dateTime.day().month().year()))
            } footer: {
                let weeks = Int(roundHalfUp(projection.weeks))
                Text("\(weeks) \(weeks == 1 ? "week" : "weeks") away at your current pace of \(unit.text(abs(projection.kgPerWeek))) a week.")
            }
        }
    }
}
