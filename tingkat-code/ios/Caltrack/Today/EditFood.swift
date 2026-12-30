import CaltrackCore
import SwiftUI

struct EditFood: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private let original: FoodEntry
    @State private var entry: FoodEntry
    @State private var fields: NutrientFields
    /// The choices behind a dish or drink from the lists. Nil for anything else, and once its numbers are typed over.
    @State private var order: FoodOrder?

    init(entry: FoodEntry) {
        original = entry
        _entry = State(initialValue: entry)
        _fields = State(initialValue: NutrientFields(entry.nutrients))
        _order = State(initialValue: FoodOrder(entry))
    }

    private var edited: FoodEntry {
        if let order { return order == FoodOrder(original) ? entry : entry.changed(to: order) }
        var new = entry
        new.nutrients = fields.nutrients
        new.name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if new.name.isEmpty { new.name = original.name }
        return new
    }

    var body: some View {
        NavigationStack {
            Form {
                if let order {
                    Section { mealRows }
                    OrderSections(order: Binding { order } set: { self.order = $0 }, servings: $entry.servings, range: servingRange)
                    NutritionSection(total: edited.total)
                    Section { Button("Edit Name and Numbers", action: typeOver) }
                } else {
                    Section {
                        TextField("Name", text: $entry.name)
                        mealRows
                        Stepper(value: $entry.servings, in: servingRange, step: 0.25) { LabeledContent("Servings", value: entry.servings.short) }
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
                }
                Section {
                    Button("Delete Food", role: .destructive) {
                        withAnimation(.state) { store.change("Delete \(original.name)", in: .day(original.date)) { $0.deleteEntries([original.id]) } }
                        dismiss()
                    }
                }
            }
            .navigationTitle(order?.title ?? "Edit Food").navigationSubtitle(order == nil ? "" : "\(edited.total.calories.whole) kcal").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                EditButtons { withAnimation(.state) { store.change("Edit \(original.name)", in: .day(original.date)) { $0.update(edited) } } }
            }
        }
        .interactiveDismissDisabled(edited != original)
    }

    private var servingRange: ClosedRange<Double> { min(0.25, original.servings)...max(20, original.servings) }

    @ViewBuilder private var mealRows: some View {
        Picker("Meal", selection: $entry.slot) { ForEach(MealSlot.allCases, id: \.self) { Text($0.title) } }
        DatePicker("Time", selection: Binding { entry.time() } set: { entry.minute = Day.minute(of: $0) }, displayedComponents: .hourAndMinute)
    }

    /// Swaps the choices for plain fields, starting from what was chosen.
    private func typeOver() {
        entry = edited
        fields = NutrientFields(entry.nutrients)
        withAnimation(.state) { order = nil }
    }
}
