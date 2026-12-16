import SwiftUI

private struct HoverTipAnchor {
    let title: String
    let detail: String
    let bounds: Anchor<CGRect>
}

private struct HoverTipPreference: PreferenceKey {
    static var defaultValue: HoverTipAnchor? { nil }
    static func reduce(value: inout HoverTipAnchor?, nextValue: () -> HoverTipAnchor?) {
        if let next = nextValue() { value = next }
    }
}

/// A UI-only hover gesture: no touch recognizer, canvas state or render-loop callback.
private struct HoverTooltip: ViewModifier {
    let title: String
    let detail: String
    @AppStorage("grimoire.hover.help") private var helpOn = true
    // Calm mode (E19) shows no tips.
    @AppStorage("grimoire.calm") private var calm = false
    private var enabled: Bool { helpOn && !calm }
    @State private var hovering = false
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .accessibilityLabel(Text(title))
            .accessibilityHint(Text(detail))
            .onHover { entered in
                hovering = entered
                if !entered { visible = false }
            }
            .task(id: enabled && hovering) {
                guard enabled && hovering else { visible = false; return }
                do {
                    try await Task.sleep(nanoseconds: HoverHelp.delayNanoseconds)
                    try Task.checkCancellation()
                    if enabled && hovering { visible = true }
                } catch { /* A quick pass over a control should not display a tip. */ }
            }
            .onDisappear { hovering = false; visible = false }
            .anchorPreference(key: HoverTipPreference.self, value: .bounds) { bounds in
                enabled && hovering && visible ? HoverTipAnchor(title: title, detail: detail, bounds: bounds) : nil
            }
    }
}

extension View {
    func grimoireTip(_ title: String, detail: String? = nil) -> some View {
        modifier(HoverTooltip(title: title, detail: detail ?? HoverHelp.detail(title)))
    }

    /// Display above clipped toolbars and floating panels, never inside their hit regions.
    func grimoireHoverHost() -> some View {
        overlayPreferenceValue(HoverTipPreference.self) { tip in
            GeometryReader { proxy in
                if let tip {
                    let frame = HoverHelp.frame(target: proxy[tip.bounds], available: proxy.size)
                    if frame.width > 0 && frame.height > 0 {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tip.title).font(.caption.weight(.semibold)).lineLimit(2)
                            if !tip.detail.isEmpty {
                                Text(tip.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(3)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .frame(width: frame.width, height: frame.height, alignment: .leading)
                        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(Color.primary.opacity(0.12)))
                        .shadow(color: .black.opacity(0.18), radius: 7, y: 3)
                        .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
