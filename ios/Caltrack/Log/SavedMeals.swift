import CaltrackCore
import SwiftUI

struct SavedMeals: View {
    var data: AppData
    var day: DateKey
    var slot: MealSlot
    @Binding var query: String
    @Binding var path: [LogRoute]
    var log: (FoodEntry) -> Void
    var quickAdd: () -> Void

    @AppStorage("savedMealOrder") private var order = SavedMealOrder.mostUsed

    var body: some View {
        if data.savedMeals.isEmpty {
            VStack(spacing: 8) {
                Text("No saved meals yet").font(.sectionTitle).foregroundStyle(.ink)
                Text("Turn on “Save to My meals” when you add a food, and it will be here next time.")
                    .font(.copy).foregroundStyle(.mutedInk).multilineTextAlignment(.center)
                Button("Quick add a meal", action: quickAdd).buttonStyle(MainButtonStyle()).padding(.top, 8)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            let meals = data.savedMeals(matching: query, by: order)
            VStack(spacing: 0) {
                SearchField(prompt: "Search my meals", text: $query)
                List {
                    Section {
                        ForEach(meals) { meal in
                            let entry = FoodEntry(meal, on: day, slot: slot)
                            PickRow(name: meal.name, detail: ["\(meal.nutrients.calories.whole) kcal", meal.servingLabel].compactMap { $0 }.joined(separator: " · "), open: { path.append(.food(entry)) }) { log(entry) }
                        }
                        if meals.isEmpty {
                            Text("No saved meal matches “\(query)”.").font(.copy).foregroundStyle(.ink).compactRow()
                        }
                    } header: {
                        HStack {
                            GroupTitle("My meals")
                            Spacer()
                            Menu {
                                Picker("Sort", selection: $order) {
                                    ForEach(SavedMealOrder.allCases, id: \.self) { Text($0.rawValue) }
                                }
                            } label: {
                                Label(order.rawValue, systemImage: "arrow.up.arrow.down")
                                    .font(.detail).foregroundStyle(.leaf).textCase(nil)
                                    .frame(minHeight: 44).contentShape(.rect)
                            }
                            .padding(.vertical, -12)
                            .accessibilityLabel("Sort")
                            .accessibilityValue(order.rawValue)
                        }
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 6, trailing: 16))
                    }
                }
                .groupedList()
                .scrollDismissesKeyboard(.immediately)
            }
        }
    }
}
