import CaltrackCore
import SwiftUI

struct QuickAdd: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    @Binding var draft: QuickAddDraft
    var slot: MealSlot
    var log: () -> Void

    var body: some View {
        List {
            Section {
                TextField("Name", text: $draft.name, prompt: Text("Name, such as mee goreng at home").foregroundStyle(.mutedInk))
                    .font(.copy).foregroundStyle(.ink).frame(minHeight: 44).compactRow()
                number("Calories", $draft.calories, unit: "kcal", prompt: draft.macroCalories > 0 ? draft.macroCalories.whole : "0")
                number("Protein", $draft.protein, unit: "g")
                number("Carbs", $draft.carbs, unit: "g")
                number("Fat", $draft.fat, unit: "g")
            } footer: {
                hint.listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 0, trailing: 16))
            }
            Section {
                AmountStepper(label: "Servings", text: $draft.servings).compactRow(trailing: 6)
                TextField("Serving size", text: $draft.servingLabel, prompt: Text("Serving size, such as 1 plate").foregroundStyle(.mutedInk))
                    .font(.copy).foregroundStyle(.ink).frame(minHeight: 44).compactRow()
                Toggle(isOn: $draft.saveToMeals) { Text("Save to My meals").font(.copy).foregroundStyle(.ink) }.compactRow()
            }
        }
        .groupedList()
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LogBar(total: draft.entry(on: "", slot: slot).total, button: "Add to \(slot.title.lowercased())", enabled: draft.isValid, action: log)
        }
    }

    @ViewBuilder private var hint: some View {
        if draft.macrosDisagree {
            HStack {
                Text("Your macros add up to \(draft.macroCalories.whole) kcal.").font(.detail).foregroundStyle(.mutedInk)
                Button("Use \(draft.macroCalories.whole)") { draft.calories = draft.macroCalories.amount }.buttonStyle(TextButtonStyle())
            }
        } else if draft.calories.isEmpty && draft.macroCalories > 0 {
            Text("Calories worked out from your macros.").font(.detail).foregroundStyle(.mutedInk)
        }
    }

    private func number(_ label: String, _ text: Binding<String>, unit: String, prompt: String = "0") -> some View {
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            Text(label).font(.copy).foregroundStyle(.ink).accessibilityHidden(true)
            HStack(spacing: 6) {
                TextField(label, text: text, prompt: Text(prompt).foregroundStyle(.mutedInk))
                    .font(.figure).foregroundStyle(.ink)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(large ? .leading : .trailing)
                    .frame(minHeight: 44)
                    .accessibilityLabel("\(label), \(unit == "g" ? "grams" : "kilocalories")")
                Text(unit).font(.detail).foregroundStyle(.mutedInk).accessibilityHidden(true)
            }
        }
        .compactRow()
    }
}
