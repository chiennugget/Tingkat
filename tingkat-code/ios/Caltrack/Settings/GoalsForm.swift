import CaltrackCore
import SwiftUI

/// Daily goals, from Settings or as the last step of setting up.
struct GoalsForm: View {
    let isFirstRun: Bool
    private let original: Goals
    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var calories: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fat: String

    init(goals: Goals, isFirstRun: Bool) {
        original = goals
        self.isFirstRun = isFirstRun
        _calories = State(initialValue: goals.calories.typed)
        _protein = State(initialValue: goals.protein.typed)
        _carbs = State(initialValue: goals.carbs.typed)
        _fat = State(initialValue: goals.fat.typed)
    }

    private var typed: Goals {
        let number = QuickAddDraft.number
        return Goals(calories: roundHalfUp(number(calories)), protein: number(protein), carbs: number(carbs), fat: number(fat), waterMl: original.waterMl)
    }

    var body: some View {
        let macros = Nutrients(calories: 0, protein: typed.protein, carbs: typed.carbs, fat: typed.fat).caloriesFromMacros
        Form {
            Section {
                NutrientRows(calories: $calories, protein: $protein, carbs: $carbs, fat: $fat)
            } footer: {
                if abs(macros - typed.calories) > 50 { Text("Protein, carbs and fat add up to \(macros.whole) kcal, not \(typed.calories.whole).") }
            }
            if abs(macros - typed.calories) > 50, macros > 0 {
                Section { Button("Use \(macros.whole) kcal") { calories = macros.typed } }
            }
            if isFirstRun {
                Section {
                    NavigationLink("Goal Calculator") { GoalCalculator(data: store.data) }
                } footer: {
                    Text("Works out goals from your height, weight and activity. You can change them later in Settings.")
                }
            }
        }
        .navigationTitle("Daily Goals").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(isFirstRun ? "Done" : "Save", systemImage: "checkmark", role: .confirm, action: save)
                    .tint(.prominent).disabled(typed.calories <= 0 || (!isFirstRun && typed == original))
            }
        }
    }

    private func save() {
        if isFirstRun {
            store.edit { $0.settings.goals = typed; $0.meta.onboarded = true }
        } else {
            store.change("Edit Daily Goals", in: .goals) { $0.settings.goals = typed }
            dismiss()
        }
    }
}
