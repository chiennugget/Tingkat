import CaltrackCore
import SwiftUI

struct TodayView: View {
    var today: DateKey
    @Environment(DiaryStore.self) private var store
    @Environment(Cloud.self) private var cloud: Cloud?
    @Environment(\.dynamicTypeSize) private var size
    @State private var openingCloud = false
    @State private var day: DateKey
    @State private var adding = false
    @State private var picking = false
    @State private var editing: FoodEntry?
    @State private var saving: [FoodEntry]?
    @State private var logged = 0

    init(today: DateKey) {
        self.today = today
        _day = State(initialValue: today)
    }

    var body: some View {
        let entries = store.data.entries(on: day)
        NavigationStack {
            List {
                if let cloud, let notice = cloud.backup.notice { BackupNotice(cloud: cloud, notice: notice) { openingCloud = true } }
                Section { Tingkat(total: entries.total, goals: store.data.settings.goals) }
                    .listSectionMargins(.bottom, 8)
                if entries.isEmpty {
                    empty.listRowBackground(Color.clear)
                } else {
                    Section(day == today ? "Recent Meals" : "Meals") {
                        ForEach(entries.newestFirst()) { row($0) }
                    }
                    .headerProminence(.increased)
                    Section {
                        SugarAndSodium(total: entries.total).monospacedDigit()
                    } footer: {
                        if let missing = entries.missingFigures { Text(missing) }
                    }
                }
            }
            .tabTitle(day == today ? "Today" : day.date.formatted(.dateTime.day().month(.wide)))
            .navigationSubtitle(subtitle)
            .toolbar {
                UndoButton(scope: .day(day))
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Choose Day", systemImage: "calendar") { picking = true }
                        .popover(isPresented: $picking) { calendar }
                }
            }
            .floatingAdd("Add Food") { adding = true }
            .sheet(isPresented: $adding) { AddFood(store: store, day: day, slot: .now) }
            .sheet(isPresented: $openingCloud) { if let cloud { CloudBackupSheet(cloud: cloud) } }
            .sheet(item: $editing) { EditFood(entry: $0) }
            .saveAsMeal($saving) { meal in
                change("Save \(meal.name)") { $0.save(meal) }
                logged += 1
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: logged)
        .onChange(of: day) { picking = false }
        .onChange(of: today) { old, new in if day == old { day = new } }
        #if DEBUG
        .task { if UserDefaults.standard.bool(forKey: "add") { adding = true } }
        #endif
    }

    private var subtitle: String {
        let weekday = Date.FormatStyle.dateTime.weekday(size.isAccessibilitySize ? .abbreviated : .wide)
        guard day == today else { return day.date.formatted(day.prefix(4) == today.prefix(4) ? weekday : weekday.year()) }
        return day.date.formatted(weekday.day().month(size.isAccessibilitySize ? .abbreviated : .wide))
    }

    private var empty: some View {
        let yesterday = Day.adding(-1, to: day)
        return ContentUnavailableView {
            Label("No Food Logged", systemImage: "fork.knife")
        } description: {
            Text("Tap + to add what you ate.")
        } actions: {
            if !store.data.entries(on: yesterday).isEmpty {
                Button(day == today ? "Copy Yesterday" : "Copy the Day Before") {
                    change("Copy") { $0.copyEntries(from: yesterday, to: day) }
                    logged += 1
                }
            }
        }
    }

    private var calendar: some View {
        DatePicker("Day", selection: Binding { day.date } set: { day = Day.key(for: $0) }, in: ...today.date, displayedComponents: .date)
            .datePickerStyle(.graphical).frame(width: 320, height: 330).padding()
            .presentationCompactAdaptation(.popover)
    }

    private func row(_ entry: FoodEntry) -> some View {
        Button { editing = entry } label: { LoggedRow(entry: entry) }
            .foregroundStyle(.primary)
            .listRowInsets(.vertical, 13)
            .swipeActions(edge: .trailing) {
                Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
                Button("Edit", systemImage: "pencil") { editing = entry }.tint(.gray)
            }
            .swipeActions(edge: .leading) {
                Button("Log Again", systemImage: "plus.square.on.square") { logAgain(entry) }.tint(.prominent)
            }
            .contextMenu {
                Button("Edit", systemImage: "pencil") { editing = entry }
                Button("Log Again", systemImage: "plus.square.on.square") { logAgain(entry) }
                Menu("Move To", systemImage: "arrow.right.square") {
                    ForEach(MealSlot.allCases.filter { $0 != entry.slot }, id: \.self) { slot in
                        Button(slot.title, systemImage: slot.symbol) {
                            var moved = entry
                            moved.slot = slot
                            change("Move \(entry.name)") { $0.update(moved) }
                        }
                    }
                }
                let meal = store.data.entries(on: day, slot: entry.slot)
                if meal.count > 1 {
                    Button("Save \(entry.slot.title) as Meal", systemImage: "square.and.arrow.down") { saving = meal.newestFirst().reversed() }
                }
                Divider()
                Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
            }
    }

    private func logAgain(_ entry: FoodEntry) {
        change("Add \(entry.name)") { $0.log(entry.again(on: day, slot: entry.slot, servings: entry.servings)) }
        logged += 1
    }

    private func delete(_ entry: FoodEntry) { change("Delete \(entry.name)") { $0.deleteEntries([entry.id]) } }

    private func change(_ name: String, _ edit: (inout AppData) -> Void) {
        withAnimation(.state) { store.change(name, in: .day(day), edit) }
    }
}

struct LoggedRow: View {
    var entry: FoodEntry
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let stacked = size.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            if !stacked { Spacer(minLength: 0) }
            VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
                Text("\(entry.total.calories.whole) kcal")
                Text("\(entry.total.protein.whole)g protein").font(.subheadline).foregroundStyle(.secondary)
            }
            .monospacedDigit().fixedSize()
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// "7:30 PM · Dinner", the same on every row.
    private var detail: String {
        var parts = [entry.time().formatted(date: .omitted, time: .shortened), entry.slot.title]
        if entry.servings != 1 { parts.append("\(entry.servings.short) servings") }
        return parts.joined(separator: " · ")
    }
}
