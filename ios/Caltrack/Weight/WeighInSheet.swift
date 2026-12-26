import CaltrackCore
import SwiftUI

struct WeighInSheet: View {
    enum Target: Identifiable {
        case new, existing(WeighIn)
        var id: String { if case .existing(let weighIn) = self { weighIn.date } else { "new" } }
    }

    private let original: WeighIn?
    private let today: DateKey
    private let unit: Settings.WeightUnit
    private let lastKg: Double?
    private let logged: () -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var weight: String
    @State private var day: DateKey
    @State private var note: String
    @FocusState private var focused: Bool

    init(target: Target, today: DateKey, data: AppData, logged: @escaping () -> Void) {
        if case .existing(let weighIn) = target { original = weighIn } else { original = nil }
        self.today = today
        self.logged = logged
        unit = data.settings.weightUnit
        lastKg = data.weighIns.max { $0.date < $1.date }?.weightKg
        _weight = State(initialValue: original.map { [unit] in Weight.display($0.weightKg, in: unit).typed } ?? "")
        _day = State(initialValue: original?.date ?? today)
        _note = State(initialValue: original?.note ?? "")
    }

    private var kg: Double {
        // An untouched weight keeps its exact value, which pounds would round.
        if let original, weight == Weight.display(original.weightKg, in: unit).typed { return original.weightKg }
        return Weight.kg(from: QuickAddDraft.number(weight), in: unit)
    }

    var body: some View {
        let replaced = store.data.weighIns.first { $0.date == day && day != original?.date }
        let ok = WeighIn.believable.contains(kg)
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Weight") {
                        HStack(spacing: 4) {
                            TextField("Weight", text: $weight, prompt: Text(lastKg.map { Weight.display($0, in: unit).typed } ?? "0"))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($focused)
                            Text(unit.rawValue).foregroundStyle(.secondary).accessibilityHidden(true)
                        }
                        .foregroundStyle(.primary)
                    }
                    DatePicker("Date", selection: Binding { day.date } set: { day = Day.key(for: $0) }, in: ...today.date, displayedComponents: .date)
                    TextField("Note (Optional)", text: $note)
                } footer: {
                    if !weight.isEmpty && !ok {
                        Text("Enter a weight between \(unit.text(WeighIn.believable.lowerBound)) and \(unit.text(WeighIn.believable.upperBound)).")
                    } else if let replaced {
                        Text("Replaces the \(unit.text(replaced.weightKg)) logged that day.")
                    }
                }
                if let original {
                    Section {
                        Button("Delete Weigh-In", role: .destructive) {
                            withAnimation(.state) { store.change("Delete Weigh-In", in: .weight) { $0.deleteWeighIn(on: original.date) } }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(original == nil ? "Add Weight" : "Edit Weigh-In").navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButtons(canSave: ok, save: save) }
        }
        .onAppear { focused = original == nil }
    }

    private func save() {
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let weighIn = WeighIn(date: day, weightKg: kg, note: note.isEmpty ? nil : note)
        withAnimation(.state) {
            store.change(original == nil ? "Add Weight" : "Edit Weigh-In", in: .weight) {
                if let original { $0.deleteWeighIn(on: original.date) }
                $0.log(weighIn)
            }
        }
        logged()
    }
}

struct GoalWeightSheet: View {
    let profile: Profile, unit: Settings.WeightUnit
    @Environment(DiaryStore.self) private var store
    @State private var weight: String

    init(profile: Profile, unit: Settings.WeightUnit) {
        self.profile = profile
        self.unit = unit
        _weight = State(initialValue: profile.goalWeightKg.map { Weight.display($0, in: unit).typed } ?? "")
    }

    var body: some View {
        let kg = Weight.kg(from: QuickAddDraft.number(weight), in: unit)
        NavigationStack {
            Form {
                Section { NumberRow(label: "Goal Weight", unit: unit.rawValue, text: $weight) } footer: {
                    Text("Leave it blank for no goal. This doesn’t change your daily calories; the Goal Calculator in Settings does.")
                }
            }
            .navigationTitle("Goal Weight").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                EditButtons(canSave: weight.isEmpty || WeighIn.believable.contains(kg)) {
                    withAnimation(.state) { store.change("Edit Goal Weight", in: .weight) { $0.settings.profile?.goalWeightKg = weight.isEmpty ? nil : kg } }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
