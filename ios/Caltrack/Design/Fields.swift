import CaltrackCore
import SwiftUI

/// − 1 +, with the number typed directly when a step isn't enough.
struct AmountStepper: View {
    var label: String
    @Binding var text: String
    var step = 0.5

    private var amount: Double { QuickAddDraft.number(text) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                title
                Spacer(minLength: 8)
                controls
            }
            VStack(alignment: .leading, spacing: 4) {
                title
                controls
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var title: some View { Text(label).font(.copy).foregroundStyle(.ink) }

    private var controls: some View {
        HStack(spacing: 0) {
            StepButton(symbol: "minus", label: "Less", enabled: amount > step) { text = (amount - step).amount }
            TextField("1", text: $text)
                .font(.figure)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .keyboardType(.decimalPad)
                .frame(minWidth: 44, minHeight: 44)
                .fixedSize()
                .accessibilityLabel(label)
            StepButton(symbol: "plus", label: "More") { text = (amount + step).amount }
        }
    }
}

struct StepButton: View {
    var symbol: String
    var label: String
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(enabled ? .leaf : .mutedInk)
                .frame(width: 30, height: 30)
                .background(enabled ? .softLeaf : .track, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

extension Double {
    /// "1.25", written so it can be typed back in.
    var amount: String { formatted(.number.precision(.fractionLength(0...2)).grouping(.never)) }
}

/// The total and the button that logs it, held at the bottom of the screen.
struct LogBar: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var total: Nutrients
    var button: String
    var enabled: Bool
    var action: () -> Void

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(total.calories.whole) kcal").font(.figure).foregroundStyle(.ink)
                MacroLine(nutrients: total)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(button, action: action)
                .buttonStyle(MainButtonStyle(fillsWidth: typeSize.isAccessibilitySize))
                .disabled(!enabled)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // Leaves room for the list above it.
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background {
            Rectangle()
                .fill(.card)
                .overlay(alignment: .top) { Rectangle().fill(.hairline).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
