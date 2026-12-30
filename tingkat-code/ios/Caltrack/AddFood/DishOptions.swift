import CaltrackCore
import SwiftUI

/// The choices for a hawker dish, a kopi or teh, or a plate put together from its parts, before logging it.
struct OrderOptions: View {
    @State private var order: FoodOrder
    @State private var servings = 1.0
    @State private var save = false
    let day: DateKey, slot: MealSlot
    let log: (FoodEntry, _ save: Bool) -> Void

    init(order: FoodOrder, day: DateKey, slot: MealSlot, log: @escaping (FoodEntry, Bool) -> Void) {
        _order = State(initialValue: order)
        (self.day, self.slot, self.log) = (day, slot, log)
    }

    /// Rice alone isn't a plate of cai png.
    private var isEmpty: Bool { if case .built(let built) = order { built.isEmpty } else { false } }

    var body: some View {
        let total = order.nutrients * servings
        Form {
            if case .built(let built) = order {
                Section { NavigationLink(built.builder.isBowl ? "Choose a Whole Bowl" : "Choose a Whole Plate", value: built.builder) } footer: {
                    Text("For when you don’t remember what was \(built.builder.isBowl ? "in" : "on") it.")
                }
            }
            OrderSections(order: $order, servings: $servings)
            NutritionSection(total: total)
            Section { Toggle("Save to My Meals", isOn: $save) }
            if order.isHPB { HPBSource() }
        }
        .navigationTitle(order.title).navigationSubtitle("\(total.calories.whole) kcal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", systemImage: "checkmark", role: .confirm) { log(order.entry(on: day, slot: slot, servings: servings), save) }
                    .tint(.prominent).disabled(isEmpty)
            }
        }
    }
}

extension FoodOrder {
    /// A dish keeps its plain name while its choices change. A drink's choices are its name.
    var title: String {
        switch self { case .dish(let order): order.dish.name; case .drink(let order): order.name; case .built(let order): order.builder.name }
    }
}

/// The choices and servings, as form sections. Used when adding food and when editing it.
struct OrderSections: View {
    @Binding var order: FoodOrder
    @Binding var servings: Double
    var range = 0.25...20.0

    var body: some View {
        switch order {
        case .dish(let dish):
            DishSections(order: Binding { dish } set: { order = .dish($0) }) { servingsRow }
        case .drink(let drink):
            DrinkSection(order: Binding { drink } set: { order = .drink($0) }) { servingsRow }
        case .built(let built):
            BuilderSections(order: Binding { built } set: { order = .built($0) }) { servingsRow }
        }
    }

    private var servingsRow: some View {
        Stepper(value: $servings, in: range, step: 0.25) { LabeledContent("Servings", value: servings.short) }
    }
}

private struct DishSections<Servings: View>: View {
    @Binding var order: HawkerOrder
    @ViewBuilder var servings: Servings

    var body: some View {
        let addOns = (order.dish.addOns ?? []).compactMap { order.list.addOn($0) }
        Section {
            Picker("Portion", selection: $order.portion) { ForEach(order.list.portions) { Text($0.label).tag($0) } }
            if order.dish.oilG > 0 {
                Picker("Oil", selection: $order.oil) { ForEach(order.list.oilLevels) { Text($0.label).tag($0) } }
            }
            servings
        }
        if !addOns.isEmpty {
            Section("Add-Ons") { ForEach(addOns) { row($0) } }
        }
    }

    @ViewBuilder private func row(_ addOn: Hawker.AddOn) -> some View {
        let count = Binding { order.count(of: addOn) } set: { order.setCount($0, of: addOn) }
        if addOn.max == 1 {
            Toggle(addOn.name, isOn: Binding { count.wrappedValue > 0 } set: { count.wrappedValue = $0 ? 1 : 0 })
        } else {
            Stepper(value: count, in: 0...(addOn.max ?? 20)) { LabeledContent(addOn.name, value: "\(count.wrappedValue)") }
        }
    }
}
