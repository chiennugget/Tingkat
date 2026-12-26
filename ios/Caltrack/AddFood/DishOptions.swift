import CaltrackCore
import SwiftUI

struct DishOptions: View {
    @State private var order: HawkerOrder
    @State private var servings = 1.0
    let day: DateKey, slot: MealSlot
    let log: (FoodEntry) -> Void

    init(dish: Hawker.Dish, day: DateKey, slot: MealSlot, log: @escaping (FoodEntry) -> Void) {
        _order = State(initialValue: HawkerOrder(dish))
        self.day = day
        self.slot = slot
        self.log = log
    }

    var body: some View {
        let addOns = (order.dish.addOns ?? []).compactMap { Hawker.shared.addOn($0) }
        let total = order.nutrients * servings
        Form {
            Section {
                Picker("Portion", selection: $order.portion) { ForEach(Hawker.shared.portions) { Text($0.label).tag($0) } }
                if order.dish.oilG > 0 {
                    Picker("Oil", selection: $order.oil) { ForEach(Hawker.shared.oilLevels) { Text($0.label).tag($0) } }
                }
                Stepper(value: $servings, in: 0.25...20, step: 0.25) { LabeledContent("Servings", value: servings.short) }
            }
            if !addOns.isEmpty {
                Section("Add-Ons") { ForEach(addOns) { row($0) } }
            }
            NutritionSection(total: total)
        }
        .navigationTitle(order.dish.name).navigationSubtitle("\(total.calories.whole) kcal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", systemImage: "checkmark", role: .confirm) { log(FoodEntry(order, on: day, slot: slot, servings: servings)) }
                    .tint(.prominent)
            }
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
