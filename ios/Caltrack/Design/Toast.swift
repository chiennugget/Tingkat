import SwiftUI

/// A short message with Undo, shown over whichever screen is in front.
struct Toast: Equatable {
    let id = UUID()
    var message: String
    var undo: () -> Void

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

extension View {
    /// `clearance` keeps the message off anything at the bottom, such as the tab bar.
    func toast(_ toast: Binding<Toast?>, clearance: CGFloat = 8) -> some View {
        modifier(ToastModifier(toast: toast, clearance: clearance))
    }
}

private struct ToastModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var toast: Toast?
    var clearance: CGFloat

    func body(content: Content) -> some View {
        ZStack {
            content
            // A layer of its own rather than an overlay, so that it rises above the keyboard.
            VStack {
                Spacer(minLength: 0)
                if let toast { message(toast) }
            }
        }
        .animation(.press.speed(0.6), value: toast)
        .task(id: toast) {
            guard let shown = toast else { return }
            AccessibilityNotification.Announcement(shown.message).post()
            if (try? await Task.sleep(for: .seconds(6))) != nil, toast == shown { toast = nil }
        }
    }

    private func message(_ toast: Toast) -> some View {
        HStack(spacing: 12) {
            Text(toast.message).font(.detail).foregroundStyle(.ground)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                toast.undo()
                self.toast = nil
            } label: {
                Text("Undo").font(.button).foregroundStyle(.softLeaf).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .padding(.vertical, 2)
        .background(.ink, in: .rect(cornerRadius: 24))
        .padding(.horizontal, 16)
        .padding(.bottom, clearance)
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
        .id(toast.id)
    }
}
