import CaltrackCore
import SwiftUI

/// The parts of a plate of cai png or yong tau foo.
struct BuilderSections<Servings: View>: View {
    @Binding var order: BuiltOrder
    @ViewBuilder var servings: Servings
    @State private var open: Set<String> = []
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let builder = order.builder
        Section {
            ForEach(builder.choices) { choice in
                Picker(choice.title, selection: $order[choice]) { ForEach(choice.options) { Text($0.name).tag($0) } }
            }
            servings
        }
        Section {
            ForEach(builder.groups) { group in
                if group.parts.count == 1 { row(group.parts[0]) } else { folder(group) }
            }
        } header: {
            Text(builder.isBowl ? "In Your Bowl" : "On Your Plate")
        } footer: {
            if builder.hasEstimates { Text("Estimated ones are worked out from what’s inside them, because the Health Promotion Board has no figures for them.") }
        }
    }

    private func folder(_ group: Builder.Group) -> some View {
        DisclosureGroup(isExpanded: isOpen(group)) {
            ForEach(group.parts) { row($0) }
        } label: {
            LabeledContent {
                let count = order.count(in: group)
                if count > 0 { Text("\(count)").monospacedDigit() }
            } label: {
                Text(group.title)
                // Says what's inside while it's closed.
                if !open.contains(group.id), let picked = order.picked(in: group) { Text(picked) }
            }
        }
    }

    private func isOpen(_ group: Builder.Group) -> Binding<Bool> {
        Binding { open.contains(group.id) } set: { isOpen in
            withAnimation(.state) { if isOpen { open.insert(group.id) } else { open.remove(group.id) } }
        }
    }

    private func row(_ part: Builder.Part) -> some View {
        Stepper(value: $order[part], in: 0...20) {
            let count = Text("\(order[part])").monospacedDigit()
            if size.isAccessibilitySize {
                // Beside the serving, the count would read as part of it.
                VStack(alignment: .leading) {
                    Text(part.name)
                    Text(part.detail).font(.subheadline).foregroundStyle(.secondary)
                    count.foregroundStyle(order[part] > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).bold()
                }
            } else {
                LabeledContent {
                    count
                } label: {
                    Text(part.name)
                    Text(part.detail)
                }
            }
        }
    }
}

extension Builder.Part {
    /// "236 kcal · 1 scoop (176g)".
    fileprivate var detail: String {
        ["\(nutrients.calories.whole) kcal", serving].compactMap(\.self).joined(separator: " · ") + (estimated == true ? "\nEstimated" : "")
    }
}
