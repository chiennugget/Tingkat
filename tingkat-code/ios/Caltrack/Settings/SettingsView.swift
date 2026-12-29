import CaltrackCore
import SwiftUI

struct SettingsView: View {
    enum Page: String, Hashable { case goals, calculator, meals, cloud, backup, sources, errors }

    @Environment(DiaryStore.self) private var store
    @Environment(Cloud.self) private var cloud: Cloud?
    @State private var path: [Page] = []

    var body: some View {
        let settings = store.data.settings
        NavigationStack(path: $path) {
            Form {
                Section {
                    NavigationLink(value: Page.goals) { LabeledContent("Daily Goals", value: "\(settings.goals.calories.whole) kcal") }
                    NavigationLink("Goal Calculator", value: Page.calculator)
                    NavigationLink(value: Page.meals) { LabeledContent("My Meals", value: "\(store.data.savedMeals.count)") }
                    Picker("Units", selection: units) {
                        Text("Kilograms").tag(Settings.WeightUnit.kg)
                        Text("Pounds").tag(Settings.WeightUnit.lb)
                    }
                }
                Section {
                    if let cloud { NavigationLink(value: Page.cloud) { LabeledContent("Cloud Backup", value: cloud.backup.title) } }
                    NavigationLink("Import and Export", value: Page.backup)
                } footer: {
                    if cloud?.backup.email == nil { Text("Your diary is kept only on this iPhone. Turn on Cloud Backup so you don’t lose it with the phone.") }
                }
                Section {
                    LabeledContent("Version", value: version)
                    NavigationLink("Food Sources", value: Page.sources)
                    NavigationLink("Error Log", value: Page.errors)
                }
            }
            .tabTitle("Settings")
            .toolbar { UndoButton(scope: .goals) }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .goals: GoalsForm(goals: settings.goals, isFirstRun: false)
                case .calculator: GoalCalculator(data: store.data)
                case .meals: MyMeals()
                case .cloud: if let cloud { CloudBackupView(cloud: cloud) }
                case .backup: BackupView()
                case .sources: FoodSources()
                case .errors: ErrorLogView()
                }
            }
        }
        #if DEBUG
        .task { if let name = UserDefaults.standard.string(forKey: "page"), let page = Page(rawValue: name) { path = [page] } }
        #endif
    }

    /// Water isn't shown, but its unit follows along, as on the web.
    private var units: Binding<Settings.WeightUnit> {
        Binding { store.data.settings.weightUnit } set: { unit in
            store.edit {
                $0.settings.weightUnit = unit
                $0.settings.waterUnit = unit == .lb ? .oz : .ml
            }
        }
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

private struct FoodSources: View {
    var body: some View {
        Form {
            HPBSource(title: "Hawker Dishes and Drinks")
            Section("Tingkat’s Own Estimates") {
                Text("A few dishes, and add-ons such as extra meat, aren’t in SG FoodID, so their figures are estimates.")
            }
        }
        .navigationTitle("Food Sources").navigationBarTitleDisplayMode(.inline)
    }
}
