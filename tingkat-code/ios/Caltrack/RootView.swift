import CaltrackCore
import SwiftUI
import WidgetKit

struct RootView: View {
    enum Screen: String { case today, activity, progress, weight, settings }

    /// Reads the diary from disk again, for when the phone couldn't open it the first time.
    let reopen: () -> Void
    @Environment(DiaryStore.self) private var store
    @Environment(Cloud.self) private var cloud: Cloud?
    @Environment(HealthReader.self) private var health
    @Environment(\.scenePhase) private var phase
    @State private var today = Day.key()
    @State private var screen = Screen.today

    var body: some View {
        content
            .alert("Couldn’t Save Your Diary", isPresented: .constant(store.saveFailed && store.problem == nil)) {
                Button("Try Again") { store.retrySave() }
            } message: {
                Text("Your last change isn’t on this iPhone yet. Free up some storage, then try again.")
            }
            .onChange(of: store.saveFailed) { _, failed in
                if failed { ErrorLog.shared.add("The diary could not be saved.") }
            }
            .onChange(of: phase) { _, phase in
                if phase == .background { cloud?.leaveApp() }
                guard phase == .active else { return }
                today = Day.key()
                store.retrySave()
                cloud?.backup.resume()
            }
            // On every tab, so a weigh-in from Health is there before Weight is opened.
            .task(id: "\(phase) \(today)") {
                guard phase == .active else { return }
                StepGoalSignal.send(store.data.settings.dailySteps)
                await health.refresh(store)
                // While the app is open, this doesn't use up the refreshes iOS allows.
                WidgetCenter.shared.reloadAllTimelines()
            }
            .onChange(of: store.data.settings.dailySteps) { _, goal in
                StepGoalSignal.send(goal)
                WidgetCenter.shared.reloadTimelines(ofKind: "steps")
            }
            // From a widget.
            .onOpenURL { if $0.host() == "activity" { screen = .activity } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in today = Day.key() }
    }

    @ViewBuilder private var content: some View {
        if let problem = store.problem {
            RepairView(problem: problem, reopen: reopen)
        } else if !store.data.meta.onboarded && store.data.size == 0 {
            WelcomeView()
        } else {
            TabView(selection: $screen) {
                Tab("Today", systemImage: "fork.knife", value: .today) { TodayView(today: today) }
                Tab("Activity", systemImage: "figure.walk", value: .activity) { ActivityView(today: today) }
                Tab("Progress", systemImage: "chart.bar.fill", value: .progress) { ProgressScreen(today: today) }
                Tab("Weight", systemImage: "scalemass.fill", value: .weight) { WeightView(today: today) }
                Tab("Settings", systemImage: "gear", value: .settings) { SettingsView() }
            }
            #if DEBUG
            .task { if let name = UserDefaults.standard.string(forKey: "tab"), let tab = Screen(rawValue: name) { screen = tab } }
            #endif
        }
    }
}
