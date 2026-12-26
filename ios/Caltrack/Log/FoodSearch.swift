import CaltrackCore
import SwiftUI

/// Search, and before anything is typed: the usual foods for this meal, whole meals, recent foods and hawker food.
struct FoodSearch: View {
    let store: DiaryStore
    let day: DateKey
    let slot: MealSlot
    @Binding var query: String
    @Binding var path: [LogRoute]
    var log: (FoodEntry) -> Void
    var logMeal: (PastMeal) -> Void
    var quickAdd: (String) -> Void

    @State private var suggestions: Suggestions?

    /// Taken when the sheet opens or the meal changes, so rows don't jump about as foods are logged.
    private struct Suggestions {
        var usual: [FoodSuggestion]
        var meals: [PastMeal]
        var recent: [FoodSuggestion]

        init(_ data: AppData, day: DateKey, slot: MealSlot) {
            let usual = data.usualFoods(for: slot)
            let usualIDs = Set(usual.map(\.entry.id))
            self.usual = usual
            meals = data.recentMeals(before: day).filter { $0.slot == slot }
            recent = Array(data.recentFoods(for: slot).filter { !usualIDs.contains($0.entry.id) }.prefix(8))
        }
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespaces)
        VStack(spacing: 0) {
            SearchField(prompt: "Search foods", text: $query)
            List {
                if term.isEmpty { start } else { results(term) }
            }
            .groupedList()
            .scrollDismissesKeyboard(.immediately)
        }
        .onChange(of: slot, initial: true) { suggestions = Suggestions(store.data, day: day, slot: slot) }
    }

    @ViewBuilder private var start: some View {
        if let suggestions {
            if !suggestions.usual.isEmpty {
                Section {
                    ForEach(suggestions.usual, id: \.entry.id) { food($0.entry, note: "\($0.slotCount) times") }
                } header: { GroupTitle("Your usual \(slot.title.lowercased())") }
            }
            if !suggestions.meals.isEmpty {
                Section {
                    ForEach(suggestions.meals, id: \.date) { meal in
                        PickRow(name: meal.entries.map(\.name).joined(separator: " + "), detail: "\(meal.calories.whole) kcal · \(Day.name(meal.date, today: day))") { logMeal(meal) }
                    }
                } header: { GroupTitle("Whole meals") }
            }
            if !suggestions.recent.isEmpty {
                Section {
                    ForEach(suggestions.recent, id: \.entry.id) { food($0.entry) }
                } header: { GroupTitle("Recent") }
            } else if suggestions.usual.isEmpty {
                Section {
                    ForEach(Hawker.shared.popularDishes) { DishRow(dish: $0, path: $path, log: log) }
                } header: { GroupTitle("Popular hawker dishes") }
            }
            Section {
                NavigationLink(value: LogRoute.browse) {
                    Text("Browse hawker food").font(.itemName).foregroundStyle(.ink).frame(minHeight: 44)
                }
                .compactRow()
            }
        }
    }

    @ViewBuilder private func results(_ term: String) -> some View {
        let dishes = Hawker.shared.search(term)
        if dishes.isEmpty {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No hawker dish matches “\(term)”.").font(.copy).foregroundStyle(.ink)
                    Button("Quick add it instead") { quickAdd(term) }.buttonStyle(TextButtonStyle())
                }
                .padding(.vertical, 6)
                .compactRow()
            }
        } else {
            Section {
                ForEach(dishes) { DishRow(dish: $0, path: $path, log: log) }
            } header: { GroupTitle("Hawker") }
        }
    }

    private func food(_ entry: FoodEntry, note: String? = nil) -> some View {
        let detail = ["\(entry.nutrients.calories.whole) kcal", entry.servingLabel, note].compactMap { $0 }.joined(separator: " · ")
        return PickRow(name: entry.name, detail: detail, open: { path.append(.food(entry)) }) {
            log(entry.again(on: day, slot: slot))
        }
    }
}

struct DishRow: View {
    var dish: Hawker.Dish
    @Binding var path: [LogRoute]
    var log: (FoodEntry) -> Void

    var body: some View {
        PickRow(name: dish.name, detail: "\(dish.nutrients.calories.whole) kcal · \(dish.serving)", open: { path.append(.dish(dish)) }) {
            // The sheet sets the day and meal.
            log(FoodEntry(HawkerOrder(dish), on: "", slot: .lunch))
        }
    }
}

/// All the dishes by group.
struct HawkerList: View {
    @Binding var path: [LogRoute]
    var log: (FoodEntry) -> Void

    var body: some View {
        List {
            ForEach(Hawker.shared.categories) { category in
                Section {
                    ForEach(Hawker.shared.dishes.filter { $0.category == category.id }) { DishRow(dish: $0, path: $path, log: log) }
                } header: { GroupTitle(category.label) }
            }
        }
        .groupedList()
        .background(ScreenBackground())
        .navigationTitle("Hawker food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Hawker food").font(.sectionTitle).foregroundStyle(.ink) } }
    }
}

extension Day {
    /// "yesterday", "Thursday" within the last week, then "18 Dec".
    static func name(_ day: DateKey, today: DateKey) -> String {
        let ago = between(day, today)
        if ago == 0 { return "today" }
        if ago == 1 { return "yesterday" }
        guard let date = try? Date(day, strategy: .iso8601.year().month().day()) else { return day }
        var style = ago < 7 ? Date.FormatStyle().weekday(.wide) : Date.FormatStyle().day().month(.abbreviated)
        style.timeZone = .gmt // The strategy above reads the day as GMT.
        return date.formatted(style)
    }
}
