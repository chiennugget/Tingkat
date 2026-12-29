import CaltrackCore
import SwiftUI

/// How much of a restaurant or packaged food to log.
struct OnlineFoodOptions: View {
    let food: OnlineFood, day: DateKey, slot: MealSlot
    let log: (FoodEntry, _ save: Bool) -> Void
    @State private var measure: OnlineFood.Measure
    @State private var servings = 1.0
    @State private var weight: String
    @State private var save = false

    init(food: OnlineFood, day: DateKey, slot: MealSlot, log: @escaping (FoodEntry, Bool) -> Void) {
        (self.food, self.day, self.slot, self.log) = (food, day, slot, log)
        _measure = State(initialValue: food.measures[0])
        let usual = food.measures.compactMap { if case .weight(_, _, let usual) = $0 { usual } else { nil } }.first
        _weight = State(initialValue: (usual ?? 100).typed)
    }

    var body: some View {
        let amount = if case .servings = measure { servings } else { QuickAddDraft.number(weight) }
        let total = measure.total(for: amount)
        Form {
            Section {
                if food.measures.count > 1 {
                    Picker("Measure In", selection: $measure) { ForEach(food.measures, id: \.self) { Text($0.title) } }
                }
                switch measure {
                case .servings(_, let label):
                    Stepper(value: $servings, in: 0.25...20, step: 0.25) { LabeledContent("Servings", value: servings.short) }
                    if let label { LabeledContent("One Serving", value: label) }
                case .weight(_, let unit, _):
                    NumberRow(label: "Amount", unit: unit.rawValue, text: $weight)
                }
            } footer: {
                if !food.caveats.isEmpty { Text(food.caveats.joined(separator: " ")) }
            }
            NutritionSection(total: total)
            Section { Toggle("Save to My Meals", isOn: $save) }
            Section {
                if food.isOwn {
                    Text("Your Diary")
                } else if food.source == .fatSecret {
                    FatSecretLink()
                } else if let name = food.sourceName {
                    if let url = food.sourceURL { Link(name, destination: url) } else { Text(name) }
                }
            } header: {
                Text("Source")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(food.source == .packaged ? food.name : food.fullName).navigationSubtitle("\(total.calories.whole) kcal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", systemImage: "checkmark", role: .confirm) { log(food.entry(measure, amount: amount, on: day, slot: slot), save) }
                    .tint(.prominent).disabled(amount <= 0)
            }
        }
    }
}

extension OnlineFood.Measure {
    fileprivate var title: String {
        switch self {
        case .servings: "Servings"
        case .weight(_, .g, _): "Grams"
        case .weight(_, .ml, _): "Millilitres"
        }
    }
}

/// FatSecret asks for these words wherever its results show.
struct FatSecretLink: View {
    var body: some View { Link("Powered by fatsecret", destination: URL(string: "https://www.fatsecret.com")!) }
}
