import CaltrackCore
import Foundation
import notify

/// Hands the step goal from the app to its widget. They can't share storage the way this app is signed, and widgets with
/// an Edit Widget screen never get their figures on it. So the number travels with a system-wide notification, which holds
/// one while the app is running, and the widget keeps a copy.
enum StepGoalSignal {
    private static let name = "io.github.chiennugget.caltrack.step-goal"
    /// Registered once and kept, because the number is dropped when nobody is registered.
    private static let token: Int32? = {
        var token: Int32 = 0
        return notify_register_check(name, &token) == NOTIFY_STATUS_OK ? token : nil
    }()

    static func send(_ goal: Double) {
        guard let token else { return }
        notify_set_state(token, UInt64(max(goal, 0)))
    }

    /// The app's goal, or the last one received, or 10,000 before the first.
    static func received() -> Double {
        var state: UInt64 = 0
        if let token, notify_get_state(token, &state) == NOTIFY_STATUS_OK, Settings.stepGoals.contains(Double(state)) {
            UserDefaults.standard.set(Double(state), forKey: "goal")
        }
        let saved = UserDefaults.standard.double(forKey: "goal")
        return Settings.stepGoals.contains(saved) ? saved : Settings.usualStepGoal
    }
}
