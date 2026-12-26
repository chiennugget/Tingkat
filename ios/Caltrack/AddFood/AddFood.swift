import CaltrackCore
import SwiftUI

struct AddFood: View {
    enum Source: String, CaseIterable { case food = "Food", saved = "My Meals", quick = "Quick Add" }

    @Environment(\.dismiss) private var dismiss
    let store: DiaryStore
    let day: DateKey
    @State private var slot: MealSlot
    @State private var source = Source.food
    @State private var query = ""
    @State private var draft = QuickAddDraft()
    /// Names logged since the sheet opened, for their check marks.
    @State private var added: [String] = []
    /// The diary as it was when the sheet opened, so rows don't change places between taps.
    @State private var before: AppData

    init(store: DiaryStore, day: DateKey, slot: MealSlot) {
        self.store = store
        self.day = day
        _slot = State(initialValue: slot)
        _before = State(initialValue: store.data)
    }

    var body: some View {
        let left = store.data.summary(of: day).remaining
        NavigationStack {
            Group {
                if source == .quick { QuickAddForm(draft: $draft) } else {
                    List { if source == .food { food } else { saved } }
                        .searchable(text: $query, prompt: source == .food ? "Dishes and Drinks" : "My Meals")
                }
            }
            .safeAreaBar(edge: .top) {
                Picker("Add From", selection: $source) { ForEach(Source.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).padding(.horizontal).padding(.bottom, 8)
            }
            .navigationTitle("Add to \(slot.title)")
            .navigationSubtitle("\(abs(left).whole) kcal \(left < 0 ? "over" : "left")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarTitleMenu {
                Picker("Meal", selection: $slot) { ForEach(MealSlot.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol) } }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark", role: .close) { dismiss() } }
                if source == .quick {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add", systemImage: "checkmark", role: .confirm, action: logDraft).tint(.prominent).disabled(!draft.isValid)
                    }
                }
            }
            .navigationDestination(for: Hawker.Dish.self) { dish in
                DishOptions(dish: dish, day: day, slot: slot) { log($0); dismiss() }
            }
            .navigationDestination(for: Hawker.Category.self) { category in
                List(Hawker.shared.dishes.filter { $0.category == category.id }) { row($0) }.navigationTitle(category.label)
            }
            .navigationDestination(for: CopyFood.Route.self) { _ in
                CopyFood(day: day) { dismiss() }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: added.count)
        .onChange(of: source) { query = "" }
        .onChange(of: slot) { added = [] }
        #if DEBUG
        .task { if let name = UserDefaults.standard.string(forKey: "source"), let tab = Source(rawValue: name) { source = tab } }
        #endif
    }

    // MARK: Food

    @ViewBuilder private var food: some View {
        if query.isEmpty {
            let usual = before.usualFoods(for: slot, limit: 3).map(\.entry)
            let recent = before.recentFoods(for: slot).map(\.entry).filter { food in !usual.contains { $0.foodKey == food.foodKey } }.prefix(5)
            if !usual.isEmpty { Section("Usual for \(slot.title)") { ForEach(usual) { row($0) } } }
            if !recent.isEmpty { Section("Recent") { ForEach(Array(recent)) { row($0) } } }
            if before.entries.isEmpty {
                Section("Popular") { ForEach(Hawker.shared.popularDishes) { row($0) } }
            } else {
                Section { NavigationLink("Copy From Another Day", value: CopyFood.Route()) }
            }
            Section("Hawker Dishes") { ForEach(Hawker.shared.categories) { NavigationLink($0.label, value: $0) } }
        } else {
            let found = Hawker.shared.search(query)
            if found.isEmpty { nothing(found: "Try another spelling, or add its calories yourself.") }
            ForEach(found) { row($0) }
        }
    }

    private func row(_ dish: Hawker.Dish) -> some View {
        NavigationLink(value: dish) {
            AddRow(name: dish.name, detail: "\(dish.nutrients.calories.whole) kcal · \(dish.serving)", added: added.contains(dish.name)) {
                log(FoodEntry(HawkerOrder(dish), on: day, slot: slot))
            }
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .accessibilityAction(named: "Add") { log(FoodEntry(HawkerOrder(dish), on: day, slot: slot)) }
    }

    @ViewBuilder private func row(_ entry: FoodEntry) -> some View {
        let row = AddRow(name: entry.name, detail: "\(entry.nutrients.calories.whole) kcal · \(entry.servingLabel ?? "1 serving")", added: added.contains(entry.name)) {
            log(entry.again(on: day, slot: slot))
        }
        if let dish = Hawker.shared.dishes.first(where: { $0.name == entry.name }) {
            NavigationLink(value: dish) { row }.navigationLinkIndicatorVisibility(.hidden)
                .accessibilityAction(named: "Add") { log(entry.again(on: day, slot: slot)) }
        } else {
            row
        }
    }

    private func nothing(found advice: String) -> some View {
        ContentUnavailableView {
            Label("No Results", systemImage: "magnifyingglass")
        } description: {
            Text(advice)
        } actions: {
            Button("Quick Add “\(query)”") {
                draft.name = query
                source = .quick
            }
        }
        .listRowBackground(Color.clear)
    }

    // MARK: My Meals

    @ViewBuilder private var saved: some View {
        let meals = store.data.savedMeals(matching: query, by: .mostUsed)
        if store.data.savedMeals.isEmpty {
            ContentUnavailableView("No Saved Meals", systemImage: "takeoutbag.and.cup.and.straw", description: Text("Turn on Save to My Meals in Quick Add to keep something you eat often."))
                .listRowBackground(Color.clear)
        } else if meals.isEmpty {
            nothing(found: "None of your saved meals match.")
        }
        ForEach(meals) { meal in
            AddRow(name: meal.name, detail: "\(meal.nutrients.calories.whole) kcal · \(meal.servingLabel ?? "1 serving")", added: added.contains(meal.name)) {
                log(FoodEntry(meal, on: day, slot: slot))
            }
        }
    }

    // MARK: Logging

    private func log(_ entry: FoodEntry) {
        store.change("Add \(entry.name)", in: .day(day)) { $0.log(entry) }
        withAnimation(.state) { added.append(entry.name) }
    }

    private func logDraft() {
        let entry = draft.entry(on: day, slot: slot)
        if draft.saveToMeals {
            store.change("Add \(entry.name)", in: .day(day)) { _ = $0.logAndSaveMeal(entry) }
        } else {
            log(entry)
        }
        dismiss()
    }
}

/// Tapping the row opens its options, and + logs one serving.
struct AddRow: View {
    var name: String, detail: String, added: Bool
    var add: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(added ? "Add Another \(name)" : "Add \(name)", systemImage: added ? "checkmark.circle.fill" : "plus.circle", action: add)
                .labelStyle(.iconOnly).font(.title2).buttonStyle(.borderless).contentTransition(.symbolEffect(.replace))
                .frame(minWidth: 44, minHeight: 44)
        }
    }
}

struct QuickAddForm: View {
    @Binding var draft: QuickAddDraft

    var body: some View {
        Form {
            Section { TextField("Name (Optional)", text: $draft.name) }
            Section {
                NutrientRows(
                    calories: $draft.calories, protein: $draft.protein, carbs: $draft.carbs, fat: $draft.fat,
                    caloriesPrompt: draft.macroCalories.whole
                )
            } footer: {
                if draft.macrosDisagree {
                    Text("Protein, carbs and fat add up to \(draft.macroCalories.whole) kcal, not \(draft.totalCalories.whole).")
                } else {
                    Text("Leave calories blank to work them out from protein, carbs and fat.")
                }
            }
            Section { Toggle("Save to My Meals", isOn: $draft.saveToMeals) }
        }
    }
}
