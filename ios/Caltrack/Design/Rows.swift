import CaltrackCore
import SwiftUI

extension MealSlot {
    var title: String { rawValue.capitalized }
}

extension View {
    /// Compact white groups. The screen behind supplies the green background.
    func groupedList() -> some View {
        listStyle(.insetGrouped)
            .listSectionSpacing(16)
            .contentMargins(.top, 8, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 44)
            .scrollContentBackground(.hidden)
    }

    func compactRow(trailing: CGFloat = 16) -> some View {
        listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: trailing))
            .listRowBackground(Color(.card))
            .listRowSeparatorTint(Color(.hairline))
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

extension Color {
    /// Lets the palette's names be used where a plain `Color` is needed.
    init(_ color: Color) { self = color }
}

struct GroupTitle: View {
    private var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.itemName)
            .foregroundStyle(.ink)
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 6, trailing: 16))
    }
}

/// A food to pick: tapping the words opens it, tapping + logs it.
struct PickRow: View {
    var name: String
    var detail: String
    var open: (() -> Void)?
    var add: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            if let open {
                Button(action: open) { words }
                    .buttonStyle(PressStyle())
                    .accessibilityHint("Opens the amount and options")
            } else {
                words.accessibilityElement(children: .combine)
            }
            AddButton(name: name, action: add)
        }
        .compactRow(trailing: 6)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.itemName).foregroundStyle(.ink).lineLimit(3)
            Text(detail).font(.detail).foregroundStyle(.mutedInk)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }
}

/// The +, which turns into a tick for a moment so repeated adds feel confirmed.
struct AddButton: View {
    @ScaledMetric(relativeTo: .callout) private var scale = 1.0
    @State private var adds = 0
    @State private var ticked = false

    var name: String
    var action: () -> Void

    var body: some View {
        let size = 30 * min(scale, 1.5)
        Button {
            action()
            adds += 1
        } label: {
            Image(systemName: ticked ? "checkmark" : "plus")
                .font(.system(size: size * 0.5, weight: .heavy))
                .foregroundStyle(ticked ? .onLeaf : .leaf)
                .frame(width: size, height: size)
                .background(ticked ? .leaf : .softLeaf, in: .circle)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: adds)
        .accessibilityLabel("Log \(name)")
        .task(id: adds) {
            guard adds > 0 else { return }
            ticked = true
            // Tapping again restarts this, which cancels the wait.
            if (try? await Task.sleep(for: .seconds(1.2))) != nil { ticked = false }
        }
    }
}

/// Protein, carbs and fat in words, short enough for one line.
struct MacroLine: View {
    var nutrients: Nutrients

    var body: some View {
        Text("P \(nutrients.protein.grams)  C \(nutrients.carbs.grams)  F \(nutrients.fat.grams) g")
            .font(.detail)
            .foregroundStyle(.mutedInk)
            .accessibilityLabel("Protein \(nutrients.protein.grams), carbs \(nutrients.carbs.grams), fat \(nutrients.fat.grams) grams")
    }
}

/// One logged food.
struct FoodRow: View {
    var entry: FoodEntry

    var body: some View {
        let total = entry.total
        VStack(alignment: .leading, spacing: 0) {
            pair {
                Text(entry.name).font(.itemName).foregroundStyle(.ink)
            } _: {
                Text("\(total.calories.whole) kcal").font(.itemName).foregroundStyle(.ink)
            }
            pair {
                Text(entry.slot.title).font(.detail).foregroundStyle(.mutedInk)
            } _: {
                MacroLine(nutrients: total)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Side by side, or stacked when the text is too long for one line.
    private func pair(@ViewBuilder _ left: () -> some View, @ViewBuilder _ right: () -> some View) -> some View {
        let (left, right) = (left(), right())
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                left.lineLimit(1)
                Spacer(minLength: 0)
                right.lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                left.frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
                right.lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                left
                right
            }
        }
    }
}

/// Offers the food usually eaten at this meal.
struct UsualCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var entry: FoodEntry
    var log: () -> Void

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 0) {
                Text("Your usual \(entry.slot.title.lowercased())").font(.detail).foregroundStyle(.onSoftLeaf)
                Text(entry.name).font(.itemName).foregroundStyle(.ink)
                Text("\(entry.nutrients.calories.whole) kcal").font(.detail).foregroundStyle(.onSoftLeaf)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Log", action: log)
                .buttonStyle(MainButtonStyle(fillsWidth: large))
                .accessibilityLabel("Log \(entry.name) to \(entry.slot.title.lowercased())")
        }
        .padding(.vertical, 12)
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .background(.softLeaf, in: .rect(cornerRadius: 24))
    }
}
