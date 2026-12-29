import CaltrackCore
import SwiftUI

struct MyMeals: View {
    @Environment(DiaryStore.self) private var store
    @State private var editing: SavedMeal?

    var body: some View {
        let meals = store.data.savedMeals(matching: "", by: .name)
        List {
            ForEach(meals) { meal in
                Button { editing = meal } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meal.name)
                            Text(detail(meal)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text("\(meal.nutrients.calories.whole) kcal").monospacedDigit().fixedSize()
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(.primary)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        withAnimation(.state) { store.change("Delete \(meal.name)", in: .savedMeals) { $0.deleteSavedMeal(meal.id) } }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if meals.isEmpty {
                ContentUnavailableView("No Saved Meals", systemImage: "takeoutbag.and.cup.and.straw", description: Text("Save what you eat often, then add it in one tap."))
            }
        }
        .navigationTitle("My Meals").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            UndoButton(scope: .savedMeals)
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Meal", systemImage: "plus") { editing = SavedMeal(name: "", nutrients: .zero) }
            }
        }
        .sheet(item: $editing) { MealEditor(meal: $0) }
    }

    private func detail(_ meal: SavedMeal) -> String {
        let macros = meal.items == nil ? "\(meal.nutrients.protein.whole)g protein" : meal.serving
        return meal.useCount == 0 ? macros : "\(macros) · logged \(meal.useCount == 1 ? "once" : "\(meal.useCount.whole) times")"
    }
}

private struct MealEditor: View {
    @Environment(DiaryStore.self) private var store
    private let original: SavedMeal
    @State private var meal: SavedMeal
    @State private var fields: NutrientFields

    init(meal: SavedMeal) {
        original = meal
        _meal = State(initialValue: meal)
        _fields = State(initialValue: NutrientFields(meal.nutrients))
    }

    private var edited: SavedMeal {
        var new = meal
        new.name = meal.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if new.items == nil { new.nutrients = fields.nutrients }
        return new
    }

    var body: some View {
        let isNew = original.name.isEmpty
        NavigationStack {
            Form {
                Section { TextField("Name", text: $meal.name) }
                if let items = meal.items {
                    Section {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            LabeledContent(item.name, value: "\(item.total.calories.whole) kcal")
                        }
                        .onDelete { gone in
                            var left = items
                            left.remove(atOffsets: gone)
                            meal.setItems(left)
                        }
                        // The last dish stays: deleting the whole meal is done from the list.
                        .deleteDisabled(items.count == 1)
                    } header: {
                        Text("Dishes")
                    } footer: {
                        if items.count > 1 { Text("Swipe left on a dish to take it out.") }
                    }
                    NutritionSection(total: meal.nutrients)
                } else {
                    Section("Per Serving") { NutrientRows($fields) }
                }
            }
            .navigationTitle(isNew ? "New Meal" : "Edit Meal").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                EditButtons(canSave: !edited.name.isEmpty && edited.nutrients.calories > 0) {
                    let edited = edited
                    withAnimation(.state) { store.change("\(isNew ? "Add" : "Edit") \(edited.name)", in: .savedMeals) { $0.save(edited) } }
                }
            }
        }
        .interactiveDismissDisabled(edited != original)
    }
}
