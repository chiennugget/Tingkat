import CaltrackCore
import SwiftUI

struct WeightView: View {
    var today: DateKey
    @Environment(DiaryStore.self) private var store
    @State private var editing: WeighInSheet.Target?
    @State private var settingGoal = false
    @State private var logged = 0

    var body: some View {
        let data = store.data, unit = data.settings.weightUnit, trend = data.weightTrend
        NavigationStack {
            List {
                if let latest = trend.last {
                    Section { WeightChart(trend: trend, goalKg: data.settings.profile?.goalWeightKg, unit: unit, today: today) } footer: {
                        Text("Dots are weigh-ins. The line is your trend, which evens out daily water changes.")
                    }
                    Section {
                        LabeledContent("Last Weigh-In", value: unit.text(latest.weight))
                        if let change = data.weightChangeThisWeek { LabeledContent("This Week", value: unit.change(change)) }
                    }
                    .monospacedDigit()
                    goal(trendKg: latest.trend, unit: unit)
                    history(unit: unit)
                } else {
                    ContentUnavailableView("No Weigh-Ins", systemImage: "scalemass", description: Text("Tap + to add your weight. First thing in the morning gives the steadiest numbers."))
                        .listRowBackground(Color.clear)
                }
            }
            .tabTitle("Weight")
            .toolbar { UndoButton(scope: .weight) }
            .floatingAdd("Add Weight") { editing = .new }
            .sheet(item: $editing) { target in WeighInSheet(target: target, today: today, data: data) { logged += 1 } }
            .sheet(isPresented: $settingGoal) {
                if let profile = data.settings.profile { GoalWeightSheet(profile: profile, unit: unit) }
                else { NavigationStack { GoalCalculator(data: data).toolbar { ToolbarItem(placement: .cancellationAction) { CloseButton() } } } }
            }
            .navigationDestination(for: AllWeighIns.self) { _ in
                List { ForEach(newestFirst) { row($0, unit: unit) } }
                    .navigationTitle("Weigh-Ins").navigationBarTitleDisplayMode(.inline)
                    .toolbar { UndoButton(scope: .weight) }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: logged)
        #if DEBUG
        .task { if UserDefaults.standard.bool(forKey: "weigh") { editing = .new } }
        #endif
    }

    private struct AllWeighIns: Hashable {}

    private var newestFirst: [WeighIn] { store.data.weighIns.sorted { $0.date > $1.date } }

    @ViewBuilder private func goal(trendKg: Double, unit: Settings.WeightUnit) -> some View {
        let goalKg = store.data.settings.profile?.goalWeightKg
        Section {
            Button { settingGoal = true } label: {
                LabeledContent("Goal Weight") { Text(goalKg.map(unit.text) ?? "Set").foregroundStyle(.tint) }.contentShape(.rect)
            }
            .foregroundStyle(.primary)
            if let goalKg {
                LabeledContent("To Go", value: unit.text(abs(goalKg - trendKg)))
                if let projection = store.data.goalProjection(on: today) {
                    LabeledContent("Expected", value: projection.date.date.formatted(.dateTime.day().month().year()))
                }
            }
        } footer: {
            if let goalKg, abs(goalKg - trendKg) >= 0.1, store.data.goalProjection(on: today) == nil {
                Text("A date shows here once your trend over the last 4 weeks is heading for your goal.")
            }
        }
        .monospacedDigit()
    }

    @ViewBuilder private func history(unit: Settings.WeightUnit) -> some View {
        let all = newestFirst
        Section("History") {
            ForEach(all.prefix(7)) { row($0, unit: unit) }
            if all.count > 7 { NavigationLink("All \(all.count) Weigh-Ins", value: AllWeighIns()) }
        }
        .headerProminence(.increased)
    }

    private func row(_ weighIn: WeighIn, unit: Settings.WeightUnit) -> some View {
        Button { editing = .existing(weighIn) } label: {
            LabeledContent {
                Text(unit.text(weighIn.weightKg)).foregroundStyle(.primary).monospacedDigit()
            } label: {
                Text(weighIn.date.name(today: today))
                if let note = weighIn.note, !note.isEmpty { Text(note) }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) {
                withAnimation(.state) { store.change("Delete Weigh-In", in: .weight) { $0.deleteWeighIn(on: weighIn.date) } }
            }
            Button("Edit", systemImage: "pencil") { editing = .existing(weighIn) }.tint(.gray)
        }
    }
}

extension WeighIn: @retroactive Identifiable {
    /// There is one weigh-in a day.
    public var id: DateKey { date }
}

struct CloseButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("Close", systemImage: "xmark", role: .close) { dismiss() } }
}
