import CaltrackCore
import SwiftUI

// The whole app's look: Apple's own components, text styles and background colours, one green accent,
// and a colour for each macro. Nothing else defines a colour.

extension ShapeStyle where Self == Color {
    /// The accent behind white symbols, so darker than the accent itself in dark mode.
    static var prominent: Color { .pair(light: 0x2F6B34, dark: 0x33803D) }
}

enum Macro: String, CaseIterable {
    case carbs = "Carbs", protein = "Protein", fat = "Fat"

    var color: Color {
        switch self {
        case .carbs: .pair(light: 0xC98A12, dark: 0xE0AE45)
        case .protein: .pair(light: 0xC9573A, dark: 0xE58A6C)
        case .fat: .pair(light: 0x3E86BE, dark: 0x7DB7E3)
        }
    }

    func amount(in n: Nutrients) -> Double {
        switch self { case .carbs: n.carbs; case .protein: n.protein; case .fat: n.fat }
    }

    func goal(in g: Goals) -> Double {
        switch self { case .carbs: g.carbs; case .protein: g.protein; case .fat: g.fat }
    }
}

extension Color {
    fileprivate static func pair(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

extension Animation {
    /// Every change of state in the app uses this one curve.
    static let state = Animation.smooth(duration: 0.25)
}

extension MealSlot {
    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .breakfast: "sunrise"
        case .lunch: "sun.max"
        case .snacks: "cup.and.saucer"
        case .dinner: "moon"
        }
    }

    /// The meal it probably is, using the web app's times. Tea and supper count as snacks.
    static var now: MealSlot {
        let time = Calendar.current.dateComponents([.hour, .minute], from: .now)
        return switch time.hour! * 60 + time.minute! {
        case ..<(11 * 60): .breakfast
        case ..<(15 * 60): .lunch
        case ..<(17 * 60 + 30): .snacks
        case ..<(21 * 60 + 30): .dinner
        default: .snacks
        }
    }
}

// MARK: Numbers and dates

extension Double {
    /// "1,900". Rounded like the web app, so both show the same figure.
    var whole: String { roundHalfUp(self).formatted(.number.precision(.fractionLength(0))) }
    /// "1.5", or "2" when it's a whole number.
    var short: String { formatted(.number.precision(.fractionLength(0...2))) }
    /// For a text field: no thousands separator, so it can be read back.
    var typed: String { formatted(.number.grouping(.never).precision(.fractionLength(0...1))) }
}

extension Settings.WeightUnit {
    func text(_ kg: Double) -> String {
        "\(Weight.display(kg, in: self).formatted(.number.precision(.fractionLength(1)))) \(rawValue)"
    }

    /// "+0.4 kg" or "−0.4 kg".
    func change(_ kg: Double) -> String {
        let size = Weight.display(abs(kg), in: self)
        return (size == 0 ? "" : kg > 0 ? "+" : "\u{2212}") + text(abs(kg))
    }
}

extension DateKey {
    var date: Date { Day.date(self) }
    /// "23 Dec", with the year once it isn't this one.
    func short(today: DateKey) -> String {
        let style = Date.FormatStyle.dateTime.day().month()
        return date.formatted(prefix(4) == today.prefix(4) ? style : style.year())
    }

    /// "Today", "Yesterday" or "Wed 23 Dec", with the year once it isn't this one.
    func name(today: DateKey) -> String {
        if self == today { return "Today" }
        if self == Day.adding(-1, to: today) { return "Yesterday" }
        let style = Date.FormatStyle.dateTime.weekday().day().month()
        return date.formatted(prefix(4) == today.prefix(4) ? style : style.year())
    }
}

extension AppData {
    /// "349 diary entries, 51 weigh-ins and 3 saved meals, from 11 Oct to 26 Dec 2026"
    var contents: String {
        func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n.formatted()) \(n == 1 ? one : many)" }
        var parts = [count(entries.count, "diary entry", "diary entries"), count(weighIns.count, "weigh-in", "weigh-ins")]
        if !savedMeals.isEmpty { parts.append(count(savedMeals.count, "saved meal", "saved meals")) }
        let dates = entries.map(\.date) + weighIns.map(\.date), text = parts.formatted(.list(type: .and))
        guard let first = dates.min(), let last = dates.max() else { return text }
        let end = last.date.formatted(.dateTime.day().month().year())
        return first == last ? "\(text), from \(end)" : "\(text), from \(first.short(today: last)) to \(end)"
    }
}
