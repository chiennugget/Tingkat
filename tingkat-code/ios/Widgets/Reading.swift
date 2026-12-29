import CaltrackCore
import Foundation
import HealthKit

/// Today's figures, or why there are none.
enum Reading: Sendable {
    case figures(ActivityGlance)
    /// Tingkat hasn't asked for Health yet.
    case notConnected
    /// Health couldn't be read, and there's nothing from before to show.
    case unreadable

    static func now() async -> Reading {
        let today = Day.key()
        do {
            guard HKHealthStore.isHealthDataAvailable() else { return .unreadable }
            let health = HKHealthStore()
            let week = try await health.lastWeek()
            // Only for an estimate, so the figures don't wait on it.
            let figures = ActivityGlance(week: week, weightKg: try? await health.latestWeight(), on: today)
            last = figures
            return .figures(figures)
        } catch let error as HKError where error.code == .errorAuthorizationNotDetermined {
            return .notConnected
        } catch {
            // Most often the phone is locked, which closes Health. The last figures stay until it's opened.
            return last.map { .figures($0.on(today)) } ?? .unreadable
        }
    }

    /// Kept in the widget's own storage.
    private static var last: ActivityGlance? {
        get { UserDefaults.standard.data(forKey: "last").flatMap { try? JSONDecoder().decode(ActivityGlance.self, from: $0) } }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "last") }
    }
}
