import CaltrackCore
import SwiftUI

/// Temporary: the real log sheet over a sample Today page, with a made-up diary that is forgotten when the app closes.
struct PartsPreview: View {
    @State private var tab = AppTab.today
    @State private var logging = false
    @State private var toast: Toast?
    @State private var store = DiaryStore.preview()

    var body: some View {
        TabView(selection: $tab) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                screen(tab)
                    .toolbarVisibility(.hidden, for: .tabBar)
                    .tag(tab)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            TabBar(selection: $tab) { logging = true }
        }
        .toast(logging ? .constant(nil) : $toast, clearance: 84)
        .ignoresSafeArea(.keyboard)
        .sheet(isPresented: $logging) {
            LogSheet(store: store, day: DiaryStore.previewDay, slot: .dinner, toast: $toast)
        }
    }

    @ViewBuilder private func screen(_ tab: AppTab) -> some View {
        switch tab {
        case .today: TodayPreview(store: store)
        case .progress, .weight: ComingLater(title: tab.title)
        case .settings: InstallCheckView()
        }
    }
}

private struct ComingLater: View {
    var title: String

    var body: some View {
        VStack(spacing: 12) {
            Mascot(width: 140)
            Text(title).font(.screenTitle).foregroundStyle(.ink)
            Text("This screen comes in stage 2.").font(.copy).foregroundStyle(.mutedInk).multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ScreenBackground())
    }
}

private struct TodayPreview: View {
    let store: DiaryStore

    var body: some View {
        let data = store.data, day = DiaryStore.previewDay
        let entries = data.entries(on: day).sorted { $0.createdAt > $1.createdAt }
        let total = entries.total, goals = data.settings.goals
        let atDinner = entries.contains { $0.slot == .dinner }
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Mascot(width: 40)
                    Text("Caltrack").font(.screenTitle).foregroundStyle(.leaf)
                    Spacer()
                    Text("Made-up food").font(.detail).foregroundStyle(.mutedInk)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                CalorieCard(eaten: total.calories, goal: goals.calories, mood: atDinner ? .full : .happy)
                MacroCards(amounts: [(total.protein, goals.protein), (total.carbs, goals.carbs), (total.fat, goals.fat)])

                if !atDinner, let usual = data.usualFoods(for: .dinner).first?.entry {
                    UsualCard(entry: usual) { store.edit { $0.log(usual.again(on: day, slot: .dinner)) } }
                }

                Text("Today's food").font(.sectionTitle).foregroundStyle(.ink).padding([.top, .leading], 6).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        if entry.id != entries.first?.id { Rectangle().fill(.hairline).frame(height: 1) }
                        FoodRow(entry: entry)
                    }
                }
                .padding(.horizontal, 16)
                .card(padding: 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(ScreenBackground())
    }
}

extension DiaryStore {
    fileprivate static let previewDay = "2026-12-26"

    /// A few days of eating, enough for usual foods, whole meals and recent foods to show.
    fileprivate static func preview() -> DiaryStore {
        let store = DiaryStore(folder: .temporaryDirectory.appending(path: "preview-\(newID())"))
        let list = Hawker.shared
        var time = 1_798_000_000_000.0
        var data = AppData()
        func eat(_ daysAgo: Int, _ slot: MealSlot, _ ids: String...) {
            for dish in ids.compactMap({ list.dish($0) }) {
                time += 60_000
                var entry = FoodEntry(HawkerOrder(dish), on: Day.adding(-daysAgo, to: previewDay), slot: slot)
                entry.createdAt = time
                data.log(entry)
            }
        }
        eat(6, .dinner, "yong_tau_foo_soup")
        eat(5, .dinner, "bak_chor_mee", "barley")
        eat(4, .dinner, "yong_tau_foo_soup", "soya_milk")
        eat(3, .lunch, "laksa", "teh_c")
        eat(3, .dinner, "bak_chor_mee")
        eat(2, .dinner, "yong_tau_foo_soup")
        eat(1, .lunch, "nasi_lemak_chicken")
        eat(1, .dinner, "chicken_rice_roasted", "lime_juice")
        eat(0, .breakfast, "kopi_c")
        eat(0, .lunch, "chicken_rice_steamed", "barley")
        data.savedMeals = [
            SavedMeal(name: "Overnight oats", nutrients: Nutrients(calories: 320, protein: 16, carbs: 44, fat: 9), servingLabel: "1 jar", useCount: 12),
            SavedMeal(name: "Mum's fried rice", nutrients: Nutrients(calories: 540, protein: 21, carbs: 68, fat: 20), servingLabel: "1 plate", useCount: 4),
            SavedMeal(name: "Protein shake", nutrients: Nutrients(calories: 160, protein: 27, carbs: 6, fat: 3), servingLabel: "1 scoop", useCount: 9),
        ]
        data.settings.goals = Goals(calories: 1900, protein: 110, carbs: 200, fat: 63)
        store.edit { $0 = data }
        return store
    }
}
