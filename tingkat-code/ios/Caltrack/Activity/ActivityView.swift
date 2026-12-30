import CaltrackCore
import Charts
import SwiftUI

struct ActivityView: View {
    var today: DateKey
    @Environment(DiaryStore.self) private var store
    @Environment(HealthReader.self) private var health
    @Environment(\.scenePhase) private var phase
    @State private var settingGoal = false
    @State private var visible = false
    @State private var jumps = 0

    var body: some View {
        let days = Day.last(7, endingAt: today).map { health.days[$0] ?? ActivityDay(date: $0) }
        NavigationStack {
            List {
                switch health.state {
                case .checking: EmptyView()
                case .notConnected: connect
                case .unavailable(let reason):
                    ContentUnavailableView("Can’t Open Apple Health", systemImage: "heart.slash", description: Text(reason)).listRowBackground(Color.clear)
                case .connected:
                    if days.averageSteps == nil { noSteps } else {
                        steps(days[6])
                        Section("Last 7 Days") { StepsChart(days: days, goal: goal, today: today) }.headerProminence(.increased)
                    }
                    if !health.workouts.isEmpty || days.averageSteps != nil { workouts }
                }
            }
            // An empty list is white, which would flash while Health is first read.
            .scrollContentBackground(.hidden).background(Color(.systemGroupedBackground))
            .tabTitle("Activity")
            .toolbar { UndoButton(scope: .steps) }
            .refreshable { await health.refresh(store) }
            .sheet(isPresented: $settingGoal) { StepGoalSheet(goal: goal) }
            .navigationDestination(for: AllWorkouts.self) { _ in
                List { ForEach(health.workouts) { WorkoutRow(workout: $0, today: today) } }
                    .navigationTitle("Workouts").navigationBarTitleDisplayMode(.inline)
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .task(id: celebrating) { await celebrate() }
        .sensoryFeedback(.impact(weight: .light), trigger: jumps)
    }

    private struct AllWorkouts: Hashable {}

    private var goal: Double { store.data.settings.dailySteps }

    private func steps(_ day: ActivityDay) -> some View {
        Section {
            StepAvatar(day: day, goal: goal, weightKg: store.data.weighIns.max { $0.date < $1.date }?.weightKg, jumps: jumps)
                .listRowSeparator(.hidden)
            Button { settingGoal = true } label: {
                LabeledContent("Step Goal") { Text(goal.whole).foregroundStyle(.tint) }.contentShape(.rect)
            }
            .foregroundStyle(.primary).monospacedDigit()
        }
    }

    private var workouts: some View {
        Section {
            ForEach(health.workouts.prefix(5)) { WorkoutRow(workout: $0, today: today) }
            if health.workouts.count > 5 { NavigationLink("All \(health.workouts.count) Workouts", value: AllWorkouts()) }
            if health.workouts.isEmpty { Text("No workouts in the last 30 days").foregroundStyle(.secondary) }
        } header: {
            Text("Workouts")
        } footer: {
            Text("From Apple Health, for the last 30 days. Calories burned aren’t added to what you can eat.")
        }
        .headerProminence(.increased)
    }

    private var connect: some View {
        ContentUnavailableView {
            Label("Connect Apple Health", systemImage: "figure.walk")
        } description: {
            Text("See your steps and distance, and workouts from apps like Hevy and Strava. New weigh-ins go into your diary on days you haven’t added one.")
        } actions: {
            Button("Connect") { Task { await health.connect(store) } }.buttonStyle(.borderedProminent).controlSize(.large).tint(.prominent)
        }
        .listRowBackground(Color.clear)
    }

    /// Health doesn't tell apps when reading was turned off, so this has to cover both.
    private var noSteps: some View {
        ContentUnavailableView("No Steps", systemImage: "figure.walk", description: Text("Health has no steps for the last 7 days, or Tingkat can’t read them. To check, open the Health app, tap your picture, then Apps, then Tingkat."))
            .listRowBackground(Color.clear)
    }

    // MARK: The jump

    /// True only while today's goal is reached and on screen.
    private var celebrating: Bool {
        visible && phase == .active && health.state == .connected && StepMood(steps: health.days[today]?.steps ?? 0, goal: goal) == .reached
    }

    /// Once a day, the first time the reached goal is seen.
    private func celebrate() async {
        guard celebrating, HealthReader.Saved.celebrated != today else { return }
        // Lets the tab settle first, so the jump isn't missed.
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        HealthReader.Saved.celebrated = today
        jumps += 1
    }
}

private struct WorkoutRow: View {
    var workout: Workout, today: DateKey
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        LabeledContent {
            VStack(alignment: size.isAccessibilitySize ? .leading : .trailing) {
                ForEach(figures, id: \.self) { Text($0) }
            }
            .monospacedDigit()
        } label: {
            Text(workout.name)
            Text("\(Day.key(for: workout.start).name(today: today)), \(workout.start.formatted(date: .omitted, time: .shortened)) · \(workout.source)")
        }
        .accessibilityElement(children: .combine)
    }

    /// How long it took, when that's all the app saved.
    private var figures: [String] {
        let saved = [workout.distanceKm.map { "\($0.kilometres) km" }, workout.calories.map { "\($0.whole) kcal" }].compactMap(\.self)
        let length = Duration.seconds(workout.end.timeIntervalSince(workout.start)).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return saved.isEmpty ? [length] : saved
    }
}

/// Holds the touch itself, like the calories chart on Progress.
private struct StepsChart: View {
    var days: [ActivityDay], goal: Double, today: DateKey
    @State private var touched: Date?

    var body: some View {
        let day = touched.flatMap { date in days.first { $0.date == Day.key(for: date) } }
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(day.map { $0.date.name(today: today) } ?? "Daily Average").font(.subheadline).foregroundStyle(.secondary)
                Text(((day.map { $0.steps ?? 0 } ?? days.averageSteps) ?? 0).whole + " steps").font(.largeTitle.bold()).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .combine)
            Chart {
                ForEach(days, id: \.date) { d in
                    BarMark(x: .value("Day", d.date.date, unit: .day), y: .value("Steps", d.steps ?? 0))
                        .cornerRadius(4)
                        .foregroundStyle(.tint).opacity(day == nil || day?.date == d.date ? 1 : 0.35)
                        .accessibilityLabel(d.date.name(today: today))
                        .accessibilityValue("\((d.steps ?? 0).whole) steps")
                }
                RuleMark(y: .value("Goal", goal)).foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartYScale(domain: 0...max(goal, days.compactMap(\.steps).max() ?? 0) * 1.15)
            // Beside its line: most weeks have bars above the goal, which a label on the chart would cover.
            .chartYAxis {
                AxisMarks(values: [0]) { _ in AxisGridLine(); AxisValueLabel() }
                AxisMarks(values: [goal]) { _ in AxisValueLabel("Goal") }
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true) } }
            .chartXSelection(value: $touched)
            .frame(height: 160)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .padding(.vertical, 8)
    }
}

private struct StepGoalSheet: View {
    @Environment(DiaryStore.self) private var store
    @State private var text: String
    private let original: Double

    init(goal: Double) {
        original = goal
        _text = State(initialValue: goal.typed)
    }

    var body: some View {
        let goal = roundHalfUp(QuickAddDraft.number(text)), ok = Settings.stepGoals.contains(goal)
        NavigationStack {
            Form {
                Section { NumberRow(label: "Step Goal", unit: "steps", text: $text) } footer: {
                    if !text.isEmpty && !ok {
                        Text("Enter a goal between \(Settings.stepGoals.lowerBound.whole) and \(Settings.stepGoals.upperBound.whole).")
                    } else {
                        Text("Your tingkat wakes up at 30% of this, lifts its lid at 70% and opens at 100%.")
                    }
                }
            }
            .navigationTitle("Step Goal").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                EditButtons(canSave: ok) {
                    withAnimation(.state) { store.change("Edit Step Goal", in: .steps) { $0.settings.stepGoal = goal == Settings.usualStepGoal ? nil : goal } }
                }
            }
        }
    }
}
