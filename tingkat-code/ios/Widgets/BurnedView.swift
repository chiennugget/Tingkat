import CaltrackCore
import SwiftUI
import WidgetKit

struct BurnedView: View {
    var entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let burned = entry.reading.burned
        Group {
            switch family {
            case .accessoryInline: Label(burned.kcal.map { "\($0.whole) kcal burned" } ?? "No calorie data", systemImage: "flame")
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "flame.fill").font(.caption)
                        Text(burned.kcal?.whole ?? "–").font(.title3.weight(.semibold))
                        Text("kcal").font(.caption2)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).padding(4)
                }
            default: small(burned)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories Burned")
        .accessibilityValue(burned.kcal == nil ? entry.reading.problem : burned.text)
        .tingkatWidget()
    }

    private func small(_ burned: ActivityDay.Burned) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "flame.fill").font(.title3).foregroundStyle(.tint).widgetAccentable()
            Spacer(minLength: 4)
            if let kcal = burned.kcal {
                Text(kcal.whole).font(.largeTitle.bold())
                Text(burned.isEstimate ? "kcal burned, estimated" : "kcal burned").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("Calories Burned").font(.headline).lineLimit(1)
                Text(burned == .needsWeight ? "Add your weight in Health" : entry.reading.problem).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
            }
        }
        .lineLimit(2).minimumScaleFactor(0.6)
        // A widget can't grow with its text.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

extension Reading {
    var figures: ActivityGlance? { if case .figures(let figures) = self { figures } else { nil } }
    var burned: ActivityDay.Burned { figures?.burned ?? .missing }
    /// Health doesn't say when reading was refused, so an empty one has to cover both.
    var problem: String { if case .notConnected = self { "Tap to connect Health" } else { "No data in Health" } }
}

extension ActivityDay.Burned {
    var kcal: Double? {
        switch self { case .recorded(let kcal), .estimated(let kcal): kcal; case .needsWeight, .missing: nil }
    }
    var isEstimate: Bool { if case .estimated = self { true } else { false } }
    var text: String {
        switch self {
        case .recorded(let kcal): "\(kcal.whole) kcal"
        case .estimated(let kcal): "About \(kcal.whole) kcal"
        case .needsWeight, .missing: "No data"
        }
    }
}

extension Double {
    /// "842", "7.4K" or "12K", for the Lock Screen ring.
    var brief: String { self < 1000 ? whole : (self / 1000).formatted(.number.precision(.fractionLength(self < 10_000 ? 1 : 0)).rounded(rule: .down)) + "K" }
}

extension View {
    /// What every widget here shares: the app's green, which widgets don't pick up themselves, and opening Activity.
    /// The address only goes from the widget to its own app, so it needs no registered scheme.
    func tingkatWidget() -> some View {
        tint(Color(.accent)).widgetURL(URL(string: "tingkat://activity"))
            .containerBackground(Color.widgetBackground, for: .widget)
    }
}
