#if DEBUG
import CaltrackCore
import Foundation

extension DiaryStore {
    static let sampleFolder = URL.applicationSupportDirectory.appending(path: "Sample")

    /// For trying the app in the simulator: `-sample full`, `day` (nothing logged today), `over` (past today's goal), `new` or `damaged`.
    /// Kept in its own folder, so the real diary is never touched. Add `-keep` to reopen it as it was left.
    static func sampleForTesting() -> DiaryStore? {
        guard let kind = UserDefaults.standard.string(forKey: "sample") else { return nil }
        let folder = sampleFolder
        if CommandLine.arguments.contains("-keep") { return DiaryStore(folder: folder) }
        try? FileManager.default.removeItem(at: folder)
        let store = DiaryStore(folder: folder)
        if kind == "new" { return store }
        store.edit { $0 = .sample(today: Day.key(), logToday: kind != "day") }
        if kind == "over" { store.edit { $0.goOver(today: Day.key()) } }
        guard kind == "damaged" else { return store }
        store.edit { $0.meta.onboarded = true }
        try? Data("{\"version\": 2, \"entr".utf8).write(to: folder.appending(path: "diary.json"))
        return DiaryStore(folder: folder)
    }
}

extension AppData {
    /// Eleven weeks of hawker meals and weigh-ins, the same on every run. Only today has HPB's figures, as after an update.
    static func sample(today: DateKey, logToday: Bool) -> AppData {
        var data = AppData()
        data.meta.onboarded = true
        data.settings.goals = Goals(calories: 1900, protein: 110, carbs: 200, fat: 63)
        data.settings.profile = Profile(sex: .male, age: 29, heightCm: 172, activity: .light, goal: .lose, ratePerWeekKg: 0.4, goalWeightKg: 70)

        func eat(_ daysAgo: Int, _ slot: MealSlot, _ hour: Double, _ ids: [String]) {
            let day = Day.adding(-daysAgo, to: today)
            for (n, dish) in ids.compactMap({ Hawker.shared.dish($0) }).enumerated() {
                var entry = daysAgo > 0 ? FoodEntry(HawkerOrder(dish), on: day, slot: slot) : FoodOrder.today(dish).entry(on: day, slot: slot)
                entry.createdAt = day.date.addingTimeInterval((hour - 12) * 3600 + Double(n) * 60).milliseconds
                data.log(entry)
            }
        }
        let breakfasts = [["kaya_toast", "kopi_c"], ["soft_boiled_eggs", "kopi_o"], ["thosai", "teh_c"], ["chwee_kueh"], ["kopi_c"]]
        let lunches = [["chicken_rice_steamed", "barley"], ["bak_chor_mee"], ["economy_rice"], ["mee_soto", "lime_juice"], ["nasi_lemak_chicken"], ["fish_soup"], ["laksa", "teh_c"]]
        let snacks = [[], ["tau_huay"], [], ["curry_puff"], [], ["bubble_tea"]]
        let dinners = [["yong_tau_foo_soup", "soya_milk"], ["hokkien_mee"], ["duck_rice"], ["ban_mian"], ["yong_tau_foo_soup"], ["satay_chicken", "sugarcane"], ["fish_porridge"], ["chicken_rice_roasted", "lime_juice"]]
        for ago in stride(from: 76, through: 1, by: -1) where ago % 17 != 5 {
            eat(ago, .breakfast, 8.5, breakfasts[ago % 5])
            eat(ago, .lunch, 12.75, lunches[ago % 7])
            eat(ago, .snacks, 16, snacks[ago % 6])
            eat(ago, .dinner, 19.25, dinners[ago % 8])
        }
        if logToday {
            eat(0, .breakfast, 8.5, ["kaya_toast", "kopi_c"])
            eat(0, .lunch, 12.75, ["chicken_rice_steamed", "barley"])
        }
        // A packet copied by hand once, for scanning without a connection: 8888000123456.
        var packet = FoodEntry(date: Day.adding(-3, to: today), slot: .snacks, name: "Seaweed crackers", nutrients: Nutrients(calories: 140, protein: 2, carbs: 18, fat: 6.5), servingLabel: "28g", source: .quick, barcode: "8888000123456")
        packet.createdAt = Day.adding(-3, to: today).date.addingTimeInterval(3 * 3600).milliseconds
        data.log(packet)
        let wobble = [0.3, -0.4, 0.1, 0.5, -0.2, -0.5, 0.4, 0, -0.3, 0.6, -0.1]
        for ago in stride(from: 76, through: 0, by: -1) where ago % 3 != 1 {
            data.log(WeighIn(date: Day.adding(-ago, to: today), weightKg: round1(72.1 + Double(ago) * 0.045 + wobble[ago % 11]), note: ago == 32 ? "Back from Penang" : nil))
        }
        data.savedMeals = [
            SavedMeal(name: "Overnight oats", nutrients: Nutrients(calories: 320, protein: 16, carbs: 44, fat: 9), servingLabel: "1 jar", useCount: 12),
            SavedMeal(name: "Mum’s fried rice", nutrients: Nutrients(calories: 540, protein: 21, carbs: 68, fat: 20), servingLabel: "1 plate", useCount: 4),
            SavedMeal(name: "Protein shake", nutrients: Nutrients(calories: 160, protein: 27, carbs: 6, fat: 3), servingLabel: "1 scoop", useCount: 9),
        ]
        return data
    }

    /// Dinner and more on top of today, and one dish added to yesterday just now.
    fileprivate mutating func goOver(today: DateKey) {
        for (n, id) in ["laksa", "teh_c", "satay_chicken"].enumerated() {
            guard let dish = Hawker.shared.dish(id) else { continue }
            var entry = FoodOrder.today(dish).entry(on: today, slot: .dinner, servings: n == 1 ? 2 : 1)
            entry.createdAt = today.date.addingTimeInterval(7.5 * 3600 + Double(n) * 60).milliseconds
            log(entry)
        }
        if let dish = Hawker.shared.dish("tau_huay") { log(FoodEntry(HawkerOrder(dish), on: Day.adding(-1, to: today), slot: .snacks)) }
    }
}
#endif
