import CaltrackCore
import SwiftUI

struct GoalCalculator: View {
    private let unit: Settings.WeightUnit
    private let waterMl: Double
    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sex: Profile.Sex
    @State private var activity: Profile.Activity
    @State private var goal: Profile.Goal
    @State private var age: String
    @State private var height: String
    @State private var feet: String
    @State private var inches: String
    @State private var weight: String
    @State private var rate: String
    @State private var goalWeight: String

    init(data: AppData) {
        let p = data.settings.profile, unit = data.settings.weightUnit
        self.unit = unit
        waterMl = data.settings.goals.waterMl
        func text(_ kg: Double?) -> String { kg.map { Weight.display($0, in: unit).typed } ?? "" }
        let totalInches = roundHalfUp((p?.heightCm ?? 0) / 2.54)
        _sex = State(initialValue: p?.sex ?? .male)
        _activity = State(initialValue: p?.activity ?? .light)
        _goal = State(initialValue: p?.goal ?? .lose)
        _age = State(initialValue: p?.age.typed ?? "")
        _height = State(initialValue: p?.heightCm.typed ?? "")
        _feet = State(initialValue: p == nil ? "" : (totalInches / 12).rounded(.down).typed)
        _inches = State(initialValue: p == nil ? "" : totalInches.truncatingRemainder(dividingBy: 12).typed)
        _weight = State(initialValue: text(data.weighIns.max { $0.date < $1.date }?.weightKg))
        _rate = State(initialValue: p.map { text($0.ratePerWeekKg) } ?? (unit == .lb ? "1" : 0.5.typed))
        _goalWeight = State(initialValue: text(p?.goalWeightKg))
    }

    private func kg(_ text: String) -> Double { Weight.kg(from: QuickAddDraft.number(text), in: unit) }

    private var profile: Profile {
        let number = QuickAddDraft.number
        return Profile(
            sex: sex, age: number(age),
            heightCm: unit == .lb ? roundHalfUp((number(feet) * 12 + number(inches)) * 2.54) : number(height),
            activity: activity, goal: goal, ratePerWeekKg: goal == .maintain ? 0 : kg(rate),
            goalWeightKg: kg(goalWeight) > 0 ? kg(goalWeight) : nil
        )
    }

    var body: some View {
        let profile = profile, weightKg = kg(weight)
        let ready = profile.age > 0 && profile.heightCm > 0 && WeighIn.believable.contains(weightKg)
        Form {
            Section {
                Picker("Sex", selection: $sex) { ForEach(Profile.Sex.allCases, id: \.self) { Text($0.rawValue.capitalized) } }
                NumberRow(label: "Age", unit: "years", text: $age)
                if unit == .lb {
                    NumberRow(label: "Height, Feet", unit: "ft", text: $feet)
                    NumberRow(label: "Height, Inches", unit: "in", text: $inches)
                } else {
                    NumberRow(label: "Height", unit: "cm", text: $height)
                }
                NumberRow(label: "Weight", unit: unit.rawValue, text: $weight)
                Picker("Activity", selection: $activity) { ForEach(Profile.Activity.allCases, id: \.self) { Text($0.title) } }
            } footer: {
                Text(activity.detail)
            }
            Section {
                Picker("Goal", selection: $goal) { ForEach(Profile.Goal.allCases, id: \.self) { Text("\($0.rawValue.capitalized) Weight") } }
                if goal != .maintain {
                    NumberRow(label: "Rate per Week", unit: unit.rawValue, text: $rate)
                    NumberRow(label: "Goal Weight", unit: unit.rawValue, text: $goalWeight, prompt: "Optional")
                }
            }
            if ready {
                let goals = profile.suggestedGoals(weightKg: weightKg, waterMl: waterMl)
                Section {
                    LabeledContent("Maintenance", value: "\(profile.maintenanceCalories(weightKg: weightKg).whole) kcal")
                    LabeledContent("Calories", value: "\(goals.calories.whole) kcal")
                    LabeledContent("Protein", value: "\(goals.protein.whole) g")
                    LabeledContent("Carbs", value: "\(goals.carbs.whole) g")
                    LabeledContent("Fat", value: "\(goals.fat.whole) g")
                } header: {
                    Text("Suggested Goals")
                } footer: {
                    Text("An estimate from the Mifflin–St Jeor formula. Progress works out your real maintenance once you’ve logged for a few weeks.")
                }
                .monospacedDigit()
                Section { Button("Use These Goals") { apply(profile, goals, weightKg) } }
            } else {
                Section {} footer: { Text("Fill in your age, height and weight to see suggested goals.") }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Goal Calculator").navigationBarTitleDisplayMode(.inline)
    }

    /// Also counts as today's weigh-in, unless there is one already.
    private func apply(_ profile: Profile, _ goals: Goals, _ weightKg: Double) {
        let today = Day.key()
        store.change("Use Suggested Goals", in: .goals) {
            $0.settings.profile = profile
            $0.settings.goals = goals
            $0.meta.onboarded = true
            if !$0.weighIns.contains(where: { $0.date == today }) { $0.log(WeighIn(date: today, weightKg: weightKg)) }
        }
        dismiss()
    }
}

extension Profile.Activity {
    var title: String {
        switch self {
        case .sedentary: "Sedentary"
        case .light: "Light"
        case .moderate: "Moderate"
        case .active: "Very Active"
        case .veryActive: "Athlete"
        }
    }

    var detail: String {
        switch self {
        case .sedentary: "Sedentary means little exercise."
        case .light: "Light means 1 to 3 workouts a week."
        case .moderate: "Moderate means 3 to 5 workouts a week."
        case .active: "Very active means 6 or 7 workouts a week."
        case .veryActive: "Athlete means a physical job plus training."
        }
    }
}

extension WeighIn {
    /// Outside this, it's a slip of the finger, and one slip would bend the trend for weeks.
    static let believable = 20.0...400.0
}
