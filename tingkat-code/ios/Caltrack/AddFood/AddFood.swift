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
    @State private var suggested: Suggested
    @State private var searching = false
    @State private var online = OnlineSearch()
    /// Search sections showing all they found, by heading.
    @State private var expanded: Set<String> = []
    @State private var path = NavigationPath()
    @State private var draft = QuickAddDraft()
    /// Foods logged since the sheet opened, for their check marks.
    @State private var added: [String] = []
    /// The diary as it was when the sheet opened, so rows don't change places between taps.
    @State private var before: AppData

    init(store: DiaryStore, day: DateKey, slot: MealSlot) {
        self.store = store
        self.day = day
        _slot = State(initialValue: slot)
        _before = State(initialValue: store.data)
        _suggested = State(initialValue: Suggested(store.data, on: day, for: slot))
    }

    /// Worked out when the sheet opens or the meal changes, not every time something on screen does.
    private struct Suggested {
        var usual, recent: [FoodEntry]
        var meals: [PastMeal]

        init(_ data: AppData, on day: DateKey, for slot: MealSlot) {
            // Food from an older list and today's version of it are one food here.
            var seen: Set<String> = []
            func foods(_ found: [FoodSuggestion], _ limit: Int) -> [FoodEntry] {
                var foods: [FoodEntry] = []
                for food in found.map(\.entry.current) where foods.count < limit && seen.insert(food.foodKey).inserted { foods.append(food) }
                return foods
            }
            usual = foods(data.usualFoods(for: slot, limit: .max), 3)
            recent = foods(data.recentFoods(for: slot), 5)
            meals = Array(data.recentMeals(before: day, limit: .max).filter { $0.slot == slot && $0.date != day }.prefix(3).map(\.current))
        }
    }

    var body: some View {
        let today = store.data.summary(of: day)
        let left = roundHalfUp(today.goal) - roundHalfUp(today.food.calories)
        NavigationStack(path: $path) {
            // All three stay loaded, so switching only fades: nothing is rebuilt under the moving highlight.
            ZStack {
                page(.food) { List { food }.listStyle(.insetGrouped) }
                page(.saved) { List { saved }.listStyle(.insetGrouped) }
                page(.quick) { QuickAddForm(draft: $draft) }
            }
            // Kept apart from the pages, so Quick Add can go without a search field and they still aren't rebuilt.
            .background {
                if source != .quick {
                    Color.clear.searchable(text: $query, isPresented: $searching, prompt: source == .saved ? "My Meals" : "Food and Drinks")
                }
            }
            .onSubmit(of: .search) { online.searchNow() }
            .safeAreaBar(edge: .top) {
                Picker("Add From", selection: $source.animation(.state)) { ForEach(Source.allCases, id: \.self) { Text($0.rawValue) } }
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
                if source == .food {
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    ToolbarSpacer(.fixed, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button("Scan Barcode", systemImage: "barcode.viewfinder") { path.append(ScanBarcode.Route()) }
                    }
                }
                if source == .quick {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add", systemImage: "checkmark", role: .confirm, action: logDraft).tint(.prominent).disabled(!draft.isValid)
                    }
                }
            }
            .navigationDestination(for: FoodOrder.self) { order in
                OrderOptions(order: order, day: day, slot: slot) { add($0, save: $1); dismiss() }
            }
            .navigationDestination(for: PastMeal.self) { meal in
                PastMealView(meal: meal) { log(meal); dismiss() }
            }
            .navigationDestination(for: Hawker.Category.self) { category in
                let dishes = Hawker.current.dishes(in: category)
                List {
                    if category.id == "drinks" {
                        Section("Kopi and Teh") { ForEach(Kopitiam.menu, id: \.self) { row(.drink($0)) } }
                        Section("Other Drinks") { ForEach(dishes) { row(.dish(HawkerOrder($0))) } }
                    } else {
                        ForEach(dishes) { row(.dish(HawkerOrder($0))) }
                    }
                }
                .navigationTitle(category.label)
            }
            .navigationDestination(for: Builder.self) { builder in
                List { ForEach(builder.readyPlates) { row(.dish(HawkerOrder($0))) } }
                    .navigationTitle(builder.isBowl ? "Whole Bowls" : "Whole Plates")
            }
            .navigationDestination(for: OnlineFood.self) { food in
                OnlineFoodOptions(food: food, day: day, slot: slot) { add($0, save: $1); dismiss() }
            }
            .navigationDestination(for: ScanBarcode.Route.self) { _ in
                ScanBarcode { store.data.food(barcode: $0) } found: { path.append($0) } quickAdd: { code in
                    draft.barcode = code
                    path = NavigationPath()
                    source = .quick
                }
            }
            .navigationDestination(for: CopyFood.Route.self) { _ in
                CopyFood(day: day) { dismiss() }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: added.count)
        .onChange(of: source) {
            // The page being left stays loaded, so its keyboard has to be put away.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            searching = false
            query = ""
        }
        .onChange(of: query) {
            expanded = []
            if source == .food { online.type(query) }
        }
        .onChange(of: slot) {
            added = []
            suggested = Suggested(before, on: day, for: slot)
        }
        #if DEBUG
        .task {
            let options = UserDefaults.standard
            if let name = options.string(forKey: "source"), let tab = Source(rawValue: name) { source = tab }
            if let text = options.string(forKey: "query") { (searching, query) = (true, text) }
            if options.bool(forKey: "scan") { path.append(ScanBarcode.Route()) }
        }
        #endif
    }

    private func page(_ page: Source, @ViewBuilder content: () -> some View) -> some View {
        // The old page is gone before the new one is readable, so their text never overlaps. Both wait a moment
        // because the search bar changes shape first, and the fade would lose its opening frames to it.
        content().opacity(source == page ? 1 : 0)
            .animation(source == page ? .state.delay(0.12) : .state.speed(2.5).delay(0.04), value: source)
            .allowsHitTesting(source == page).accessibilityHidden(source != page)
    }

    // MARK: Food

    @ViewBuilder private var food: some View {
        if query.isEmpty {
            if !suggested.usual.isEmpty { Section("Usual for \(slot.title)") { ForEach(suggested.usual) { row($0) } } }
            if !suggested.meals.isEmpty { Section("Whole Meals") { ForEach(suggested.meals) { row($0) } } }
            if !suggested.recent.isEmpty { Section("Recent") { ForEach(suggested.recent) { row($0) } } }
            if before.entries.isEmpty {
                Section("Popular") { ForEach(Hawker.shared.popularDishes) { row(FoodOrder.today($0)) } }
            } else {
                Section { NavigationLink("Copy From Another Day", value: CopyFood.Route()) }
            }
            Section("Build Your Own") { ForEach(Builder.all) { row($0) } }
            Section("Hawker Dishes") { ForEach(Hawker.current.categories) { NavigationLink($0.label, value: $0) } }
        } else {
            let drinks = DrinkOrder.search(query), builders = Builder.search(query), found = Hawker.current.search(query, limit: 40)
            if drinks.isEmpty && builders.isEmpty && found.isEmpty && online.foundNothing { nothing(found: "Try another spelling, or add its calories yourself.") }
            if !drinks.isEmpty { Section("Kopi and Teh") { ForEach(drinks, id: \.self) { row(.drink($0)) } } }
            if !builders.isEmpty { Section("Build Your Own") { ForEach(builders) { row($0) } } }
            results("Hawker Dishes", found) { row(.dish(HawkerOrder($0))) }
            if online.isOffline {
                Section("Restaurants and Packaged Food") { FailedRow(offline: true, retry: online.retry) }
            } else {
                ForEach(online.sources, id: \.self) { source in
                    switch online.progress[source] ?? .idle {
                    case .idle, .searching: EmptyView()
                    case .failed(let offline): Section(source.title) { FailedRow(offline: offline, retry: online.retry) }
                    case .found(let foods): results(source.title, foods, credit: source == .fatSecret) { row($0) }
                    }
                }
                if online.isSearching { Section { SearchingRow() } }
            }
        }
    }

    /// The best few matches, with the rest one tap away so the next section stays in reach.
    @ViewBuilder private func results<Food: Identifiable>(
        _ title: String, _ foods: [Food], credit: Bool = false, @ViewBuilder row: @escaping (Food) -> some View
    ) -> some View {
        let few = 6, all = expanded.contains(title) || foods.count <= few + 1
        if !foods.isEmpty {
            Section {
                ForEach(all ? foods : Array(foods.prefix(few))) { row($0) }
                if !all { Button("Show All \(foods.count)") { withAnimation(.state) { _ = expanded.insert(title) } } }
            } header: {
                Text(title)
            } footer: {
                if credit { FatSecretLink().font(.footnote) }
            }
        }
    }

    private func row(_ food: OnlineFood) -> some View {
        // Sizes share a name, so check marks go by ID.
        let logUsual = { log(food.entry(food.measures[0], amount: food.measures[0].usual, on: day, slot: slot), as: food.id) }
        return NavigationLink(value: food) {
            AddRow(name: food.fullName, detail: food.summary, added: added.contains(food.id), add: logUsual)
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .accessibilityAction(named: "Add", logUsual)
    }

    private func row(_ builder: Builder) -> some View {
        NavigationLink(value: FoodOrder.built(BuiltOrder(builder))) {
            VStack(alignment: .leading, spacing: 2) {
                Text(builder.name)
                Text(builder.hint).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ order: FoodOrder) -> some View {
        NavigationLink(value: order) {
            AddRow(name: order.name, detail: "\(order.nutrients.calories.whole) kcal · \(order.serving)", added: added.contains(order.name)) {
                log(order.entry(on: day, slot: slot))
            }
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .accessibilityAction(named: "Add") { log(order.entry(on: day, slot: slot)) }
    }

    private func row(_ meal: PastMeal) -> some View {
        NavigationLink(value: meal) {
            AddRow(name: meal.entries.names, detail: "\(meal.calories.whole) kcal · \(meal.date.name(today: Day.key()))", added: added.contains(meal.id)) { log(meal) }
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .accessibilityAction(named: "Add") { log(meal) }
    }

    @ViewBuilder private func row(_ entry: FoodEntry) -> some View {
        let row = AddRow(name: entry.name, detail: "\(entry.nutrients.calories.whole) kcal · \(entry.servingLabel ?? "1 serving")", added: added.contains(entry.name)) {
            log(entry.again(on: day, slot: slot))
        }
        if let order = FoodOrder(entry) {
            NavigationLink(value: order) { row }.navigationLinkIndicatorVisibility(.hidden)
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
                withAnimation(.state) { source = .quick }
            }
        }
        .listRowBackground(Color.clear)
    }

    // MARK: My Meals

    @ViewBuilder private var saved: some View {
        let meals = store.data.savedMeals(matching: query, by: .mostUsed)
        if store.data.savedMeals.isEmpty {
            ContentUnavailableView("No Saved Meals", systemImage: "takeoutbag.and.cup.and.straw", description: Text("Turn on Save to My Meals when you add food. To keep a whole meal, touch and hold one of its dishes on Today."))
                .listRowBackground(Color.clear)
        } else if meals.isEmpty {
            nothing(found: "None of your saved meals match.")
        }
        ForEach(meals) { meal in
            AddRow(name: meal.name, detail: "\(meal.nutrients.calories.whole) kcal · \(meal.serving)", added: added.contains(meal.id)) {
                store.change("Add \(meal.name)", in: .day(day)) { $0.log(meal, on: day, slot: slot) }
                withAnimation(.state) { added.append(meal.id) }
            }
        }
    }

    // MARK: Logging

    private func log(_ entry: FoodEntry, as key: String? = nil) {
        store.change("Add \(entry.name)", in: .day(day)) { $0.log(entry) }
        withAnimation(.state) { added.append(key ?? entry.name) }
    }

    /// Every dish of it, as one change to undo.
    private func log(_ meal: PastMeal) {
        store.change("Add \(meal.slot.title)", in: .day(day)) { $0.copyEntries(from: meal.date, slot: meal.slot, to: day, slot: slot) }
        withAnimation(.state) { added.append(meal.id) }
    }

    private func add(_ entry: FoodEntry, save: Bool) {
        if save {
            store.change("Add \(entry.name)", in: .day(day)) { _ = $0.logAndSaveMeal(entry) }
        } else {
            log(entry)
        }
    }

    private func logDraft() {
        add(draft.entry(on: day, slot: slot), save: draft.saveToMeals)
        dismiss()
    }
}

extension SavedMeal {
    /// "1 jar" or "3 dishes".
    var serving: String { items.map { $0.count == 1 ? "1 dish" : "\($0.count) dishes" } ?? servingLabel ?? "1 serving" }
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
            if let code = draft.barcode {
                Section {
                    LabeledContent("Barcode", value: code)
                    Button("Remove Barcode", role: .destructive) { withAnimation(.state) { draft.barcode = nil } }
                } footer: {
                    Text("Scan this packet again to find what you enter here.")
                }
            }
            Section { Toggle("Save to My Meals", isOn: $draft.saveToMeals) }
        }
    }
}
