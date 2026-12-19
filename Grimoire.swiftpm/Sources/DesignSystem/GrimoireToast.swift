import SwiftUI

/// A short notice at the top of the screen, optionally with one action such as Undo.
/// Destructive actions happen at once and offer Undo here, instead of asking first.
struct GrimoireToast: Identifiable {
    var id = UUID()
    var text: String
    var symbol: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    /// Long enough to read: 0.4 seconds a word, at least 1.6 (5 with an action), at most 8.
    /// A recovery or low-storage notice was gone before it could be read.
    var duration: Double {
        let words = Double(text.split(separator: " ").count)
        return min(8, max(action == nil ? 1.6 : 5, words * 0.4))
    }
}

private struct ToastHost: ViewModifier {
    @Binding var toast: GrimoireToast?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let item = toast {
                card(item)
                    .padding(.top, 10)
                    // With Reduce Motion the notice fades in place instead of sliding down.
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .task(id: item.id) {
                        try? await Task.sleep(nanoseconds: UInt64(item.duration * 1_000_000_000))
                        if toast?.id == item.id { withAnimation(.easeOut) { toast = nil } }
                    }
            }
        }
        .animation(reduceMotion ? .easeOut : .snappy, value: toast?.id)
    }

    private func card(_ item: GrimoireToast) -> some View {
        HStack(spacing: 12) {
            Label(item.text, systemImage: item.symbol)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
            if let title = item.actionTitle, let action = item.action {
                Divider().frame(height: 20)
                Button(title) {
                    action()
                    Haptics.tap()
                    withAnimation(.easeOut) { toast = nil }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ReleaseAppearance.accent)
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(ReleaseAppearance.border, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        .accessibilityElement(children: .contain)
    }
}

extension View {
    func grimoireToast(_ toast: Binding<GrimoireToast?>) -> some View {
        modifier(ToastHost(toast: toast))
    }
}
