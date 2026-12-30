import CaltrackCore
import HealthKit

// What the app and its widgets both read from Health.

extension HKSampleType {
    static let steps = HKQuantityType(.stepCount), distance = HKQuantityType(.distanceWalkingRunning)
    static let energy = HKQuantityType(.activeEnergyBurned), weight = HKQuantityType(.bodyMass)
}

extension HKHealthStore {
    /// Totals for each of the last 7 days that has any.
    func lastWeek() async throws -> [DateKey: ActivityDay] {
        async let steps = totals(.steps, in: .count())
        async let distance = totals(.distance, in: .meterUnit(with: .kilo))
        async let energy = totals(.energy, in: .kilocalorie())
        let (s, d, e) = try await (steps, distance, energy)
        return Dictionary(uniqueKeysWithValues: Set(s.keys).union(d.keys).union(e.keys).map {
            ($0, ActivityDay(date: $0, steps: s[$0], distanceKm: d[$0], calories: e[$0]))
        })
    }

    /// Health takes out what the iPhone and other apps both counted.
    private func totals(_ type: HKQuantityType, in unit: HKUnit) async throws -> [DateKey: Double] {
        let calendar = Calendar.current, today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: nil)),
            options: .cumulativeSum, anchorDate: today, intervalComponents: DateComponents(day: 1)
        )
        do {
            return try await query.result(for: self).statistics().reduce(into: [:]) { found, day in
                if let sum = day.sumQuantity() { found[Day.key(for: day.startDate)] = sum.doubleValue(for: unit) }
            }
        } catch let error as HKError where error.code == .errorNoData {
            return [:]
        }
    }

    /// In kilograms, or nil if Health has none.
    func latestWeight() async throws -> Double? {
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: .weight)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 1)
        return try await query.result(for: self).first?.quantity.doubleValue(for: .gramUnit(with: .kilo))
    }
}
