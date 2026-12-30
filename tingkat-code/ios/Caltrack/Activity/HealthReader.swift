import CaltrackCore
import HealthKit
import Observation
import WidgetKit

/// Reads steps, workouts and weigh-ins from Apple Health. Steps and workouts are only held while the app is open.
@MainActor @Observable
final class HealthReader {
    enum State: Equatable {
        case checking, notConnected, connected
        /// Health can't be used here, and why.
        case unavailable(String)
    }

    private(set) var state = State.checking
    private(set) var days: [DateKey: ActivityDay] = [:]
    private(set) var workouts: [Workout] = []

    @ObservationIgnored private let health = HKHealthStore()
    @ObservationIgnored private var observers: [HKObserverQuery] = []
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var readAgain = false

    private static let types: Set<HKSampleType> = [.steps, .distance, .energy, .weight, .workoutType()]

    /// Asks for access. Apple doesn't say whether it was given, only that the question was answered.
    func connect(_ store: DiaryStore) async {
        do {
            try await health.requestAuthorization(toShare: [], read: Self.types)
        } catch let error as HKError where error.code == .errorUserCanceled {
            return
        } catch {
            return state = .unavailable(error.localizedDescription)
        }
        await refresh(store)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Reads everything again. Calls that come while it's reading get one more read after it, between them.
    func refresh(_ store: DiaryStore) async {
        if let reading {
            readAgain = true
            return await reading.value
        }
        let task = Task {
            repeat {
                readAgain = false
                await read(store)
            } while readAgain
        }
        reading = task
        await task.value
        reading = nil
    }

    private func read(_ store: DiaryStore) async {
        #if DEBUG
        if showSample() { return }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return state = .unavailable("This device doesn’t have Apple Health.") }
        do {
            guard try await health.statusForAuthorizationRequest(toShare: [], read: Self.types) == .unnecessary else { return state = .notConnected }
            let since = Saved.connected ?? Day.key()
            Saved.connected = since
            watch(store)
            async let week = health.lastWeek()
            async let sessions = recentWorkouts()
            days = try await week
            workouts = try await sessions
            state = .connected
            addWeighIns(try await weighIns(since: since), since: since, to: store)
        } catch let error as HKError where error.code == .errorDatabaseInaccessible {
            // The phone is locked. What was read before stays until it's opened again.
        } catch {
            ErrorLog.shared.add("Apple Health could not be read: \(error.localizedDescription)")
            if state != .connected { state = .unavailable(error.localizedDescription) }
        }
    }

    /// Reads again whenever Health gets something new while the app is open.
    private func watch(_ store: DiaryStore) {
        guard observers.isEmpty else { return }
        observers = Self.types.map { type in
            HKObserverQuery(sampleType: type, predicate: nil) { [weak self, weak store] _, done, error in
                done()
                guard error == nil else { return }
                Task { @MainActor in if let store { await self?.refresh(store) } }
            }
        }
        observers.forEach(health.execute)
    }

    // MARK: Reading

    private func recentWorkouts() async throws -> [Workout] {
        let start = Calendar.current.date(byAdding: .day, value: -30, to: .now)
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        return try await query.result(for: health).map(Workout.init).withoutDuplicates
    }

    /// Oldest first.
    private func weighIns(since day: DateKey) async throws -> [WeighIn] {
        let start = Calendar.current.startOfDay(for: day.date)
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: .weight, predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        return try await query.result(for: health).map {
            WeighIn(date: Day.key(for: $0.startDate), weightKg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)), note: "From Apple Health")
        }
    }

    private func addWeighIns(_ found: [WeighIn], since: DateKey, to store: DiaryStore) {
        guard !found.isEmpty, store.problem == nil, store.data.meta.onboarded else { return }
        let new = store.data.newWeighIns(from: found, since: since, seen: Saved.seenWeighIns)
        if !new.isEmpty { store.edit { data in new.forEach { data.log($0) } } }
        Saved.seenWeighIns.formUnion(found.map(\.date))
    }

    // MARK: Kept on this iPhone

    /// Not in the diary, because another phone connects to its own Health.
    enum Saved {
        private static var store: UserDefaults { .standard }

        /// The day Health was connected. Weigh-ins from before it stay out of the diary.
        static var connected: DateKey? {
            get { store.string(forKey: "healthConnected") }
            set { store.set(newValue, forKey: "healthConnected") }
        }
        static var seenWeighIns: Set<DateKey> {
            get { Set(store.stringArray(forKey: "healthWeighInsSeen") ?? []) }
            set { store.set(newValue.sorted(), forKey: "healthWeighInsSeen") }
        }
        /// The last day the lid jumped for reaching the goal.
        static var celebrated: DateKey? {
            get { store.string(forKey: "stepsCelebrated") }
            set { store.set(newValue, forKey: "stepsCelebrated") }
        }
    }
}

extension Workout {
    init(_ workout: HKWorkout) {
        let distances: [HKQuantityTypeIdentifier] = [
            .distanceWalkingRunning, .distanceCycling, .distanceSwimming, .distanceRowing, .distancePaddleSports,
            .distanceWheelchair, .distanceDownhillSnowSports, .distanceCrossCountrySkiing, .distanceSkatingSports,
        ]
        let distance = distances.lazy.compactMap { workout.statistics(for: HKQuantityType($0))?.sumQuantity() }.first ?? workout.totalDistance
        let energy = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()
        // Some apps save a 0 for what they didn't measure.
        func positive(_ value: Double?) -> Double? { value.flatMap { $0 > 0 ? $0 : nil } }
        self.init(
            id: workout.uuid.uuidString, name: workout.workoutActivityType.title, start: workout.startDate, end: workout.endDate,
            source: workout.sourceRevision.source.name,
            distanceKm: positive(distance?.doubleValue(for: .meterUnit(with: .kilo))), calories: positive(energy?.doubleValue(for: .kilocalorie()))
        )
    }
}

extension HKWorkoutActivityType {
    var title: String {
        switch self {
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength Training"
        case .running: "Run"
        case .walking: "Walk"
        case .cycling: "Ride"
        case .swimming: "Swim"
        case .hiking: "Hike"
        case .highIntensityIntervalTraining: "HIIT"
        case .coreTraining: "Core Training"
        case .crossTraining: "Cross Training"
        case .mixedCardio: "Cardio"
        case .elliptical: "Elliptical"
        case .rowing: "Rowing"
        case .stairClimbing, .stairs: "Stairs"
        case .stepTraining: "Step Training"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .barre: "Barre"
        case .flexibility: "Stretching"
        case .cooldown: "Cooldown"
        case .preparationAndRecovery: "Recovery"
        case .mindAndBody: "Mind and Body"
        case .cardioDance, .socialDance: "Dance"
        case .badminton: "Badminton"
        case .tennis: "Tennis"
        case .tableTennis: "Table Tennis"
        case .pickleball: "Pickleball"
        case .squash: "Squash"
        case .basketball: "Basketball"
        case .soccer: "Football"
        case .volleyball: "Volleyball"
        case .golf: "Golf"
        case .climbing: "Climbing"
        case .boxing: "Boxing"
        case .kickboxing: "Kickboxing"
        case .martialArts: "Martial Arts"
        case .jumpRope: "Jump Rope"
        case .skatingSports: "Skating"
        case .paddleSports: "Paddling"
        default: "Workout"
        }
    }
}

#if DEBUG
extension HealthReader {
    /// For trying the screen in the simulator: `-steps 4820` shows made-up days instead of Health, `-steps none` an empty Health,
    /// `-steps off` no connection. Everything else reads the simulator's own Health.
    private func showSample() -> Bool {
        guard let text = UserDefaults.standard.string(forKey: "steps") else { return false }
        if text == "off" { state = .notConnected; return true }
        state = .connected
        guard let count = Double(text) else { return true }
        let today = Day.key(), week = [6210.0, 9480, 11_240, 3890, 7630, 8105]
        for (ago, steps) in ([count] + week).enumerated() {
            let day = Day.adding(-ago, to: today)
            days[day] = ActivityDay(date: day, steps: steps, distanceKm: steps * 0.00071, calories: steps * 0.0283)
        }
        func session(_ name: String, _ ago: Int, _ hour: Double, _ minutes: Double, _ source: String, km: Double? = nil, kcal: Double? = nil) -> Workout {
            let start = Day.adding(-ago, to: today).date.addingTimeInterval((hour - 12) * 3600)
            return Workout(id: "\(ago)\(name)", name: name, start: start, end: start.addingTimeInterval(minutes * 60), source: source, distanceKm: km, calories: kcal)
        }
        workouts = [
            session("Strength Training", 0, 7, 58, "Hevy", kcal: 212), session("Run", 1, 18.5, 31, "Strava", km: 5.02, kcal: 348), session("Strength Training", 2, 7.25, 64, "Hevy"),
            session("Ride", 4, 9, 75, "Strava", km: 24.6, kcal: 510), session("Walk", 5, 20, 40, "Strava", km: 3.1), session("Strength Training", 6, 7, 55, "Hevy", kcal: 198), session("Swim", 8, 8, 35, "Strava", km: 1.2, kcal: 260),
        ].withoutDuplicates
        return true
    }
}
#endif
