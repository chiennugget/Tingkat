import CaltrackCore
import SwiftUI

/// Everything that can add food to a day.
struct LogSheet: View {
    @Environment(\.dismiss) private var dismiss

    let store: DiaryStore
    let day: DateKey
    @State var slot: MealSlot
    @Binding var toast: Toast?

    @State private var source = Source.search
    @State private var path: [LogRoute] = []
    // Kept here so a half-typed search or meal survives a look at another tab.
    @State private var query = ""
    @State private var savedQuery = ""
    @State private var draft = QuickAddDraft()

    enum Source: String, CaseIterable {
        case search = "Search", saved = "Saved", quick = "Quick add"
    }

    var body: some View {
        NavigationStack(path: $path) {
            // The background is a separate layer, not a `.background` of the content: SwiftUI crashed once
            // working out where to put it while the tabs were changing.
            ZStack {
                ScreenBackground()
                VStack(spacing: 0) {
                    SourceTabs(selection: $source)
                    switch source {
                    case .search: FoodSearch(store: store, day: day, slot: slot, query: $query, path: $path, log: log, logMeal: logMeal, quickAdd: quickAdd)
                    case .saved: SavedMeals(data: store.data, day: day, slot: slot, query: $savedQuery, path: $path, log: { log($0) }, quickAdd: { source = .quick })
                    case .quick: QuickAdd(draft: $draft, slot: slot, log: logDraft)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { mealMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationDestination(for: LogRoute.self) { route in
                switch route {
                case .browse: HawkerList(path: $path) { log($0) }
                case .dish(let dish): DishOptions(dish: dish, slot: slot, log: logAndGoBack)
                case .food(let entry): FoodAmount(food: entry, slot: slot) { logAndGoBack($0, save: false) }
                }
            }
        }
        .tint(.leaf)
        .toast($toast)
    }

    private var mealMenu: some View {
        Menu {
            Picker("Meal", selection: $slot) {
                ForEach(MealSlot.allCases, id: \.self) { Text($0.title) }
            }
        } label: {
            HStack(spacing: 5) {
                Text("Log \(slot.title.lowercased())").font(.sectionTitle)
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .heavy))
            }
            .foregroundStyle(.ink)
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Meal")
        .accessibilityValue(slot.title)
    }

    // MARK: Logging

    private func log(_ food: FoodEntry) { log(food, save: false) }

    private func log(_ food: FoodEntry, save: Bool) {
        let entry = food.again(on: day, slot: slot, servings: food.servings)
        store.edit { data in
            if save { data.logAndSaveMeal(entry) } else { data.log(entry) }
        }
        confirm("Added \(entry.name)", ids: [entry.id])
    }

    private func logAndGoBack(_ food: FoodEntry, save: Bool) {
        log(food, save: save)
        path = []
    }

    private func logMeal(_ meal: PastMeal) {
        let copies = store.edit { $0.copyEntries(from: meal.date, slot: meal.slot, to: day, slot: slot) }
        confirm("Added \(copies.count) items", ids: Set(copies.map(\.id)))
    }

    private func logDraft() {
        log(draft.entry(on: day, slot: slot), save: draft.saveToMeals)
        draft = QuickAddDraft()
        dismiss()
    }

    private func quickAdd(_ name: String) {
        draft.name = name
        source = .quick
    }

    private func confirm(_ message: String, ids: Set<String>) {
        let left = store.data.summary(of: day).remaining
        toast = Toast(message: "\(message) to \(slot.title.lowercased()) · \(abs(left).whole)\u{A0}kcal\u{A0}\(left < 0 ? "over" : "left")") {
            store.edit { $0.deleteEntries(ids) }
        }
    }
}

enum LogRoute: Hashable {
    case browse
    case dish(Hawker.Dish)
    case food(FoodEntry)
}

private struct SourceTabs: View {
    @Binding var selection: LogSheet.Source

    var body: some View {
        HStack(spacing: 20) {
            ForEach(LogSheet.Source.allCases, id: \.self) { source in
                let selected = source == selection
                Button { selection = source } label: {
                    Text(source.rawValue)
                        .font(.button)
                        .foregroundStyle(selected ? .ink : .mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(minHeight: 44)
                        .overlay(alignment: .bottom) {
                            Capsule().fill(selected ? .leaf : .clear).frame(height: 3).padding(.bottom, 4)
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(source.rawValue) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        // All three have to fit on one line; holding a finger on one shows it enlarged.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Add from")
    }
}

/// The rounded search box at the top of a list.
struct SearchField: View {
    var prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .bold)).foregroundStyle(.mutedInk).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(.mutedInk))
                .font(.copy)
                .foregroundStyle(.ink)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.mutedInk).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Clear")
                .padding(.trailing, -14)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 46)
        .background(.card, in: .rect(cornerRadius: 23))
        .overlay { RoundedRectangle(cornerRadius: 23).strokeBorder(.hairline) }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }
}
