import CaltrackCore
import SwiftUI

/// A whole meal from another day, to log again or keep.
struct PastMealView: View {
    let meal: PastMeal
    let add: () -> Void
    @Environment(DiaryStore.self) private var store
    @State private var saving: [FoodEntry]?
    @State private var saved = false

    var body: some View {
        List {
            Section("Dishes") {
                ForEach(meal.entries) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.name)
                        Text(detail(entry)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            NutritionSection(total: meal.entries.total)
            Section {
                Button(saved ? "Saved to My Meals" : "Save as Meal") { saving = meal.entries }.disabled(saved)
            }
        }
        .navigationTitle(meal.slot.title).navigationSubtitle("\(meal.date.name(today: Day.key())) · \(meal.calories.whole) kcal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", systemImage: "checkmark", role: .confirm, action: add).tint(.prominent)
            }
        }
        .saveAsMeal($saving) { new in
            store.change("Save \(new.name)", in: .savedMeals) { $0.save(new) }
            withAnimation(.state) { saved = true }
        }
    }

    private func detail(_ entry: FoodEntry) -> String {
        let serving = entry.servings == 1 ? entry.servingLabel ?? "1 serving" : "\(entry.servings.short) servings"
        return "\(entry.total.calories.whole) kcal · \(serving)"
    }
}

extension [FoodEntry] {
    /// "Kaya toast set, Kopi C"
    var names: String { map(\.name).joined(separator: ", ") }
}

extension View {
    /// Asks for a name when `dishes` is set, then hands back the meal to keep. Left empty, the dishes are the name.
    func saveAsMeal(_ dishes: Binding<[FoodEntry]?>, save: @escaping (SavedMeal) -> Void) -> some View {
        modifier(SaveAsMeal(dishes: dishes, save: save))
    }
}

private struct SaveAsMeal: ViewModifier {
    @Binding var dishes: [FoodEntry]?
    let save: (SavedMeal) -> Void
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .alert("Save as Meal", isPresented: Binding { dishes != nil } set: { if !$0 { dishes = nil } }, presenting: dishes) { dishes in
                TextField(dishes.names, text: $name)
                Button("Save") { save(SavedMeal(name: trimmed.isEmpty ? dishes.names : trimmed, dishes: dishes)) }
                Button("Cancel", role: .cancel) {}
            } message: { dishes in
                Text("\(dishes.count) dishes, \(dishes.total.calories.whole) kcal. Give it a short name, or keep the dishes as its name.")
            }
            .onChange(of: dishes) { if dishes != nil { name = "" } }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}
