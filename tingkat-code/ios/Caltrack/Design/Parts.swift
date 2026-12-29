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
    /// The round + above the tab bar. Rows fade out before they reach it, and the last one scrolls clear.
    func floatingAdd(_ label: String, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
            Button(action: action) {
                // A fixed size, like the tab bar's own symbols.
                Image(systemName: "plus").font(.system(size: 24, weight: .semibold)).frame(width: 44, height: 44)
            }
            .buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(.prominent)
            .accessibilityLabel(label)
            .padding(.trailing, 20).padding(.top, 24).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .background {
                // Apple's own edge effects leave the figures readable beside the +, or draw a line across the list.
                VStack(spacing: 0) {
                    LinearGradient(colors: [page.opacity(0), page], startPoint: .top, endPoint: .bottom).frame(height: 24)
                    page
                }
                .ignoresSafeArea()
                // So a drag that starts here still scrolls the list.
                .allowsHitTesting(false)
            }
        }
    }

    private var page: Color { Color(.systemGroupedBackground) }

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
            HStack(spacing: unit.hasSuffix("g") ? 0 : 4) {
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

/// What has been typed over a food's numbers. Fields left alone keep their exact value. Sugar and sodium can be blank, which isn't 0.
struct NutrientFields: Equatable {
    private let original: Nutrients
    var calories, protein, carbs, fat, sugar, sodium: String

    init(_ n: Nutrients = .zero) {
        original = n
        func text(_ value: Double) -> String { value == 0 ? "" : value.typed }
        (calories, protein, carbs, fat) = (text(n.calories), text(n.protein), text(n.carbs), text(n.fat))
        (sugar, sodium) = (n.sugar?.typed ?? "", n.sodium?.typed ?? "")
    }

    var nutrients: Nutrients {
        let start = NutrientFields(original)
        func read(_ now: String, _ was: String, _ value: Double) -> Double { now == was ? value : QuickAddDraft.number(now) }
        func read(_ now: String, _ was: String, _ value: Double?) -> Double? {
            now == was ? value : now.trimmingCharacters(in: .whitespaces).isEmpty ? nil : QuickAddDraft.number(now)
        }
        return Nutrients(
            calories: read(calories, start.calories, original.calories), protein: read(protein, start.protein, original.protein),
            carbs: read(carbs, start.carbs, original.carbs), fat: read(fat, start.fat, original.fat),
            sugar: read(sugar, start.sugar, original.sugar), sodium: read(sodium, start.sodium, original.sodium),
            // One typed by hand is the whole of it.
            partialSugar: sugar == start.sugar ? original.partialSugar : nil, partialSodium: sodium == start.sodium ? original.partialSodium : nil
        )
    }
}

struct NutrientRows: View {
    @Binding var calories: String
    @Binding var protein: String
    @Binding var carbs: String
    @Binding var fat: String
    var sugar, sodium: Binding<String>?
    var caloriesPrompt = "0"

    var body: some View {
        NumberRow(label: "Calories", unit: "kcal", text: $calories, prompt: caloriesPrompt)
        NumberRow(label: "Protein", unit: "g", text: $protein)
        NumberRow(label: "Carbs", unit: "g", text: $carbs)
        NumberRow(label: "Fat", unit: "g", text: $fat)
        if let sugar { NumberRow(label: "Sugar", unit: "g", text: sugar, prompt: "No data ") }
        if let sodium { NumberRow(label: "Sodium", unit: "mg", text: sodium, prompt: "No data ") }
    }
}

extension NutrientRows {
    init(_ fields: Binding<NutrientFields>) {
        self.init(calories: fields.calories, protein: fields.protein, carbs: fields.carbs, fat: fields.fat, sugar: fields.sugar, sodium: fields.sodium)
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
            SugarAndSodium(total: total)
        }
        .monospacedDigit()
    }
}

/// Two rows that say so when there's no figure, or only part of one.
struct SugarAndSodium: View {
    var total: Nutrients

    var body: some View {
        LabeledContent("Sugar", value: text(total.sugar, "g", partial: total.partialSugar))
        LabeledContent("Sodium", value: text(total.sodium, "mg", partial: total.partialSodium))
    }

    private func text(_ value: Double?, _ unit: String, partial: Bool?) -> String {
        value.map { "\(partial == true ? "At least " : "")\($0.whole)\(unit)" } ?? "No data"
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
