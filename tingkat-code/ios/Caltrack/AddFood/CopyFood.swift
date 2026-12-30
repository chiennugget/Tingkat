import CaltrackCore
import SwiftUI

/// Picks dishes from another day to log on this one.
struct CopyFood: View {
    struct Route: Hashable {}

    let day: DateKey
    let done: () -> Void
    @Environment(DiaryStore.self) private var store
    @State private var source: DateKey
    @State private var skipped: Set<String> = []

    init(day: DateKey, done: @escaping () -> Void) {
        self.day = day
        self.done = done
        _source = State(initialValue: Day.adding(-1, to: day))
    }

    var body: some View {
        let entries = store.data.entries(on: source).map(\.current)
        let chosen = Set(entries.map(\.id)).subtracting(skipped)
        List {
            Section {
                DatePicker("Copy From", selection: Binding { source.date } set: { source = Day.key(for: $0) }, in: ...Date.now, displayedComponents: .date)
            } footer: {
                if !entries.isEmpty { Text("Each dish goes to the same meal it was in.") }
            }
            ForEach(MealSlot.allCases, id: \.self) { slot in
                let meal = entries.filter { $0.slot == slot }.sorted { $0.createdAt < $1.createdAt }
                if !meal.isEmpty { Section(slot.title) { ForEach(meal) { row($0, chosen: chosen.contains($0.id)) } } }
            }
            if entries.isEmpty {
                ContentUnavailableView("No Food That Day", systemImage: "fork.knife", description: Text("Choose another day to copy from."))
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Copy Food").navigationBarTitleDisplayMode(.inline)
        .navigationSubtitle(chosen.isEmpty ? "" : "\(chosen.count) \(chosen.count == 1 ? "dish" : "dishes") selected")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Copy", systemImage: "checkmark", role: .confirm) {
                    store.change("Copy", in: .day(day)) { $0.copyEntries(from: source, to: day, only: chosen) }
                    done()
                }
                .tint(.prominent).disabled(chosen.isEmpty)
            }
        }
        .onChange(of: source) { skipped = [] }
    }

    private func row(_ entry: FoodEntry, chosen: Bool) -> some View {
        Button { if chosen { skipped.insert(entry.id) } else { skipped.remove(entry.id) } } label: {
            HStack(spacing: 12) {
                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary)).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                    Text("\(entry.total.calories.whole) kcal").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
