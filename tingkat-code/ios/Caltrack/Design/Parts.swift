import CaltrackCore
import Charts
import SwiftUI

/// Appears after a change and takes back the latest one made on this screen.
struct UndoButton: ToolbarContent {
    @Environment(DiaryStore.self) private var store
    var scope: DiaryChange.Scope

    var body: some ToolbarContent {
        if let name = store.undoName(in: scope) {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Undo", systemImage: "arrow.uturn.backward") { withAnimation(.state) { store.undo(in: scope) } }
                    .accessibilityLabel("Undo \(name)")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
    }
}

extension View {
    /// The round + above the tab bar, with room to scroll the last row clear of it.
    func floatingAdd(_ label: String, action: @escaping () -> Void) -> some View {
        contentMargins(.bottom, 88, for: .scrollContent)
            .overlay(alignment: .bottomTrailing) {
                Button(action: action) {
                    // A fixed size, like the tab bar's own symbols.
                    Image(systemName: "plus").font(.system(size: 24, weight: .semibold)).frame(width: 44, height: 44)
                }
                .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.prominent)
                .accessibilityLabel(label)
                .padding(.trailing, 20).padding(.bottom, 12)
            }
    }

    /// Large title level with the toolbar buttons, as on every tab.
    func tabTitle(_ title: String) -> some View {
        navigationTitle(title).toolbarTitleDisplayMode(.inlineLarge).contentMargins(.top, 8, for: .scrollContent)
    }
}

/// Cancel and Save for a sheet that edits something.
struct EditButtons: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    var canSave = true
    var save: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save", systemImage: "checkmark", role: .confirm) { save(); dismiss() }.tint(.prominent).disabled(!canSave)
        }
    }
}

/// A labelled number field in a form. The whole row is the target.
struct NumberRow: View {
    var label: String, unit: String
    @Binding var text: String
    var prompt = "0"
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: unit == "g" ? 0 : 4) {
                TextField(label, text: $text, prompt: Text(prompt))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($focused)
                Text(unit).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .foregroundStyle(.primary)
        }
        .contentShape(.rect)
        .onTapGesture { focused = true }
    }
}

/// What has been typed over a food's numbers. Fields left alone keep their exact value.
struct NutrientFields: Equatable {
    private let original: Nutrients
    var calories, protein, carbs, fat: String

    init(_ n: Nutrients = .zero) {
        original = n
        func text(_ value: Double) -> String { value == 0 ? "" : value.typed }
        (calories, protein, carbs, fat) = (text(n.calories), text(n.protein), text(n.carbs), text(n.fat))
    }

    var nutrients: Nutrients {
        let start = NutrientFields(original)
        func read(_ now: String, _ was: String, _ value: Double) -> Double { now == was ? value : QuickAddDraft.number(now) }
        return Nutrients(
            calories: read(calories, start.calories, original.calories), protein: read(protein, start.protein, original.protein),
            carbs: read(carbs, start.carbs, original.carbs), fat: read(fat, start.fat, original.fat)
        )
    }
}

struct NutrientRows: View {
    @Binding var calories: String
    @Binding var protein: String
    @Binding var carbs: String
    @Binding var fat: String
    var caloriesPrompt = "0"

    var body: some View {
        NumberRow(label: "Calories", unit: "kcal", text: $calories, prompt: caloriesPrompt)
        NumberRow(label: "Protein", unit: "g", text: $protein)
        NumberRow(label: "Carbs", unit: "g", text: $carbs)
        NumberRow(label: "Fat", unit: "g", text: $fat)
    }
}

extension NutrientRows {
    init(_ fields: Binding<NutrientFields>) {
        self.init(calories: fields.calories, protein: fields.protein, carbs: fields.carbs, fat: fields.fat)
    }
}

struct NutritionSection: View {
    var total: Nutrients

    var body: some View {
        Section("Nutrition") {
            LabeledContent("Calories", value: "\(total.calories.whole) kcal")
            LabeledContent("Protein", value: "\(total.protein.whole)g")
            LabeledContent("Carbs", value: "\(total.carbs.whole)g")
            LabeledContent("Fat", value: "\(total.fat.whole)g")
        }
        .monospacedDigit()
    }
}

extension ChartContent {
    /// Names a goal line, covering any grid line behind the word.
    func goalLabel() -> some ChartContent {
        annotation(position: .top, alignment: .leading, spacing: 0) {
            Text("Goal").font(.caption).foregroundStyle(.secondary).padding(.trailing, 4).background(Color(.secondarySystemGroupedBackground))
        }
    }
}

/// A thin bar for a share of something, such as a week's budget.
struct ShareBar: View {
    var fraction: Double

    var body: some View {
        Capsule().fill(Color(.systemFill)).frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    if fraction > 0 { Capsule().fill(.tint).frame(width: max(6, space.size.width * min(fraction, 1))) }
                }
            }
            .accessibilityHidden(true)
    }
}
