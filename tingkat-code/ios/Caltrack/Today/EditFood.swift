import CaltrackCore
import SwiftUI

struct EditFood: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private let original: FoodEntry
    @State private var entry: FoodEntry
    @State private var fields: NutrientFields

    init(entry: FoodEntry) {
        original = entry
        _entry = State(initialValue: entry)
        _fields = State(initialValue: NutrientFields(entry.nutrients))
    }

    private var edited: FoodEntry {
        var new = entry
        new.nutrients = fields.nutrients
        new.name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if new.name.isEmpty { new.name = original.name }
        return new
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $entry.name)
                    Picker("Meal", selection: $entry.slot) { ForEach(MealSlot.allCases, id: \.self) { Text($0.title) } }
                    Stepper(value: $entry.servings, in: min(0.25, original.servings)...max(20, original.servings), step: 0.25) {
                        LabeledContent("Servings", value: entry.servings.short)
                    }
                } footer: {
                    if let label = entry.servingLabel { Text("One serving is \(label).") }
                }
                Section {
                    NutrientRows($fields)
                } header: {
                    Text("Per Serving")
                } footer: {
                    if entry.servings != 1 { Text("\(edited.total.calories.whole) kcal for \(entry.servings.short) servings.") }
                }
                Section {
                    Button("Delete Food", role: .destructive) {
                        withAnimation(.state) { store.change("Delete \(original.name)", in: .day(original.date)) { $0.deleteEntries([original.id]) } }
                        dismiss()
                    }
                }
            }
            .navigationTitle("Edit Food").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                EditButtons { withAnimation(.state) { store.change("Edit \(original.name)", in: .day(original.date)) { $0.update(edited) } } }
            }
        }
        .interactiveDismissDisabled(edited != original)
    }
}
