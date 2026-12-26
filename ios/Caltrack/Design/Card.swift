import SwiftUI

extension View {
    /// The white rounded card. In dark mode it is lighter than the ground instead of casting a shadow.
    func card(padding: CGFloat = 14, radius: CGFloat = 24) -> some View {
        modifier(CardModifier(padding: padding, radius: radius))
    }
}

private struct CardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat
    var radius: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: radius)
                    .fill(.card)
                    .shadow(color: scheme == .dark ? .clear : Color(red: 0.27, green: 0.36, blue: 0.16).opacity(0.1), radius: 10, y: 6)
            }
    }
}
