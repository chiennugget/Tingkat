import CaltrackCore
import SwiftUI

struct SettingsView: View {
    enum Page: String, Hashable { case goals, calculator, meals, backup, errors }

    @Environment(DiaryStore.self) private var store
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
                    NavigationLink("Backup and Export", value: Page.backup)
                } footer: {
                    Text("Your diary is kept only on this iPhone. Export a backup before you delete the app.")
                }
                Section {
                    LabeledContent("Version", value: version)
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
                case .backup: BackupView()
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
