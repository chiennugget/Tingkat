import SwiftUI

/// Picks one of a few short choices, such as the meal. Two per row when text is very large.
struct PillPicker<Value: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var label: String
    var options: [Value]
    @Binding var selection: Value
    var title: (Value) -> String

    var body: some View {
        let perRow = typeSize.isAccessibilitySize ? 2 : options.count
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(Array(stride(from: 0, to: options.count, by: perRow)), id: \.self) { start in
                GridRow {
                    ForEach(options[start..<min(start + perRow, options.count)], id: \.self, content: pill)
                }
            }
        }
        .padding(3)
        .background(.card, in: .rect(cornerRadius: 25))
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func pill(_ value: Value) -> some View {
        let selected = value == selection
        return Button { selection = value } label: {
            Text(title(value))
                .font(.itemName)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(selected ? .onLeaf : .mutedInk)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? .leaf : .clear, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
