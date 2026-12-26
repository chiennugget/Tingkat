import CaltrackCore
import SwiftUI

/// Portion, oil, add-ons and quantity for one hawker dish.
struct DishOptions: View {
    @State private var order: HawkerOrder
    @State private var quantity = "1"
    @State private var save = false

    private let dish: Hawker.Dish
    private let addOns: [Hawker.AddOn]
    private let slot: MealSlot
    private let log: (FoodEntry, Bool) -> Void

    init(dish: Hawker.Dish, slot: MealSlot, log: @escaping (FoodEntry, Bool) -> Void) {
        self.dish = dish
        self.slot = slot
        self.log = log
        addOns = (dish.addOns ?? []).compactMap { Hawker.shared.addOn($0) }
        _order = State(initialValue: HawkerOrder(dish))
    }

    var body: some View {
        let servings = QuickAddDraft.number(quantity)
        List {
            Section {
                VStack(alignment: .leading, spacing: 0) {
                    Text(dish.name).font(.sectionTitle).foregroundStyle(.ink)
                    Text("\(dish.nutrients.calories.whole) kcal · \(dish.serving) · typical stall estimate").font(.detail).foregroundStyle(.mutedInk)
                }
                .accessibilityElement(children: .combine)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
            }
            choice("Portion", Hawker.shared.portions, $order.portion, \.label)
            if dish.oilG > 0 { choice("Oil", Hawker.shared.oilLevels, $order.oil, \.label) }
            if !addOns.isEmpty {
                Section {
                    ForEach(addOns) { AddOnRow(addOn: $0, order: $order) }
                } header: { GroupTitle("Add-ons") }
            }
            Section {
                AmountStepper(label: dish.countable == true ? "How many" : "Servings", text: $quantity).compactRow(trailing: 6)
                Toggle(isOn: $save) { Text("Save to My meals").font(.copy).foregroundStyle(.ink) }.compactRow()
            }
        }
        .groupedList()
        .background(ScreenBackground())
        .navigationTitle(dish.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LogBar(total: order.nutrients * servings, button: "Add to \(slot.title.lowercased())", enabled: servings > 0) {
                log(FoodEntry(order, on: "", slot: slot, servings: servings), save)
            }
        }
    }

    private func choice<T: Hashable>(_ title: String, _ options: [T], _ selection: Binding<T>, _ label: @escaping (T) -> String) -> some View {
        Section {
            PillPicker(label: title, options: options, selection: selection, title: label)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color(.card))
        } header: { GroupTitle(title) }
    }
}

private struct AddOnRow: View {
    var addOn: Hawker.AddOn
    @Binding var order: HawkerOrder

    var body: some View {
        let count = order.count(of: addOn)
        let kcal = addOn.nutrients.calories
        let words = VStack(alignment: .leading, spacing: 0) {
            Text(addOn.name).font(.copy).foregroundStyle(.ink)
            Text("\(kcal > 0 ? "+" : kcal < 0 ? "−" : "")\(abs(kcal).whole) kcal").font(.detail).foregroundStyle(.mutedInk)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)

        if addOn.max == 1 {
            // A yes/no change, such as "No chicken skin".
            Toggle(isOn: Binding(get: { count > 0 }, set: { order.setCount($0 ? 1 : 0, of: addOn) })) { words }
                .compactRow()
        } else {
            HStack(spacing: 0) {
                words.accessibilityElement(children: .combine)
                if count > 0 {
                    StepButton(symbol: "minus", label: "Remove \(addOn.name)") { order.setCount(count - 1, of: addOn) }
                    Text("\(count)").font(.figure).foregroundStyle(.ink).frame(minWidth: 20)
                }
                StepButton(symbol: "plus", label: "Add \(addOn.name)") { order.setCount(count + 1, of: addOn) }
            }
            .compactRow(trailing: 6)
        }
    }
}

/// How much of a food eaten before, or of a saved meal.
struct FoodAmount: View {
    var food: FoodEntry
    var slot: MealSlot
    var log: (FoodEntry) -> Void

    @State private var servings = "1"

    var body: some View {
        let amount = QuickAddDraft.number(servings)
        List {
            Section {
                VStack(alignment: .leading, spacing: 0) {
                    Text(food.name).font(.sectionTitle).foregroundStyle(.ink)
                    Text(["\(food.nutrients.calories.whole) kcal", food.servingLabel ?? "1 serving"].joined(separator: " · ")).font(.detail).foregroundStyle(.mutedInk)
                }
                .accessibilityElement(children: .combine)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
            }
            Section {
                AmountStepper(label: "Servings", text: $servings, step: 0.25).compactRow(trailing: 6)
            }
        }
        .groupedList()
        .background(ScreenBackground())
        .navigationTitle(food.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LogBar(total: food.nutrients * amount, button: "Add to \(slot.title.lowercased())", enabled: amount > 0) {
                log(food.again(on: food.date, slot: slot, servings: amount))
            }
        }
    }
}
