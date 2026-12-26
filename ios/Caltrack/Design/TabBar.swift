import SwiftUI

enum AppTab: CaseIterable {
    case today, progress, weight, settings

    var title: String {
        switch self {
        case .today: "Today"
        case .progress: "Progress"
        case .weight: "Weight"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .today: "house"
        case .progress: "chart.bar"
        case .weight: "scalemass"
        case .settings: "slider.horizontal.3"
        }
    }
}

/// The four tabs with the raised + between them. Like Apple's own bar, the labels don't grow with
/// the text size: holding a finger on a tab shows it large instead.
struct TabBar: View {
    @Binding var selection: AppTab
    var add: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            tab(.today)
            tab(.progress)
            Color.clear.frame(width: 76, height: 1)
            tab(.weight)
            tab(.settings)
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .background {
            Rectangle()
                .fill(.card)
                .overlay(alignment: .top) { Rectangle().fill(.hairline).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        // Over the bar rather than in it, so VoiceOver doesn't call it a tab.
        .overlay(alignment: .top) { addButton }
        .dynamicTypeSize(.large)
    }

    private func tab(_ tab: AppTab) -> some View {
        let selected = tab == selection
        return Button { selection = tab } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.icon)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.system(size: 21, weight: selected ? .bold : .semibold))
                    .frame(height: 26)
                Text(tab.title).font(.tabLabel)
            }
            .foregroundStyle(selected ? .leaf : .mutedInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.icon) }
    }

    private var addButton: some View {
        Button(action: add) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(.onLeaf)
                .frame(width: 54, height: 54)
                .background(.leaf, in: .circle)
                .padding(5)
                .background(.card, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .offset(y: -16)
        .accessibilityLabel("Log food")
        .accessibilityShowsLargeContentViewer { Label("Log food", systemImage: "plus") }
    }
}
