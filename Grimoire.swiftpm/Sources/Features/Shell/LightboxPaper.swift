import SwiftUI
import UIKit

extension UIDevice {
    /// The model as Apple numbers them, such as iPad14,1.
    static let machine: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()
}

/// Reads the window's size and the display's pixels per point, which SwiftUI doesn't give.
struct ScreenReader: UIViewRepresentable {
    struct Reading: Equatable {
        var size = CGSize.zero
        var nativeScale = 2.0
    }

    @Binding var reading: Reading

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.report = { reading = $0 }
    }

    final class Probe: UIView {
        var report: (Reading) -> Void = { _ in }
        private var last: Reading?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            read()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            read()
        }

        private func read() {
            guard let window else { return }
            let reading = Reading(size: window.bounds.size, nativeScale: Double(window.screen.nativeScale))
            guard reading != last else { return }
            last = reading
            // Not while SwiftUI is still laying out.
            DispatchQueue.main.async { [weak self] in self?.report(reading) }
        }
    }
}

/// Full brightness and no auto-lock while paper lies on the screen, then both as they were.
@MainActor final class LightboxLamp {
    private var before: (screen: UIScreen, brightness: CGFloat, staysOn: Bool)?

    func turnOn() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard before == nil, let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
        before = (scene.screen, scene.screen.brightness, UIApplication.shared.isIdleTimerDisabled)
        scene.screen.brightness = 1
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func turnOff() {
        guard let before else { return }
        before.screen.brightness = before.brightness
        UIApplication.shared.isIdleTimerDisabled = before.staysOn
        self.before = nil
    }
}

/// The sheet at real size, filling the screen, with paper on top of it. A hand resting on the paper
/// changes nothing; only holding the controls in the top right corner turns the sheet or closes it.
@MainActor struct LightboxPaper: View {
    let settings: LightboxSettings
    let pointsPerMillimetre: Double
    /// Takes the sheet that was showing.
    let close: (Int) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var lamp = LightboxLamp()
    @State private var sheet: Int

    static let holdSeconds = 2.0, turnSeconds = 1.0

    init(settings: LightboxSettings, sheet: Int, pointsPerMillimetre: Double, close: @escaping (Int) -> Void) {
        self.settings = settings
        self.pointsPerMillimetre = pointsPerMillimetre
        self.close = close
        _sheet = State(initialValue: sheet)
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = LightboxLayout(settings, width: Double(proxy.size.width), height: Double(proxy.size.height),
                                        pointsPerMillimetre: pointsPerMillimetre)
            let shown = min(max(0, sheet), layout.sheets.count - 1)
            LightboxSheetView(sheet: layout.sheets[shown], settings: settings)
                .accessibilityElement()
                .accessibilityLabel("Sheet to trace")
                .accessibilityIdentifier("lightbox.paper")
                .overlay(alignment: .topTrailing) {
                    // A narrow window has no room for the words.
                    ViewThatFits(in: .horizontal) {
                        controls(layout, shown: shown, closeText: "Hold here to close")
                        controls(layout, shown: shown, closeText: nil)
                    }
                }
        }
        .background(SheetColor.glass)
        .ignoresSafeArea()
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Control Center and the app switcher get the usual brightness back too.
            if phase == .active { lamp.turnOn() } else { lamp.turnOff() }
        }
        .onDisappear { lamp.turnOff() }
    }

    private func controls(_ layout: LightboxLayout, shown: Int, closeText: String?) -> some View {
        HStack(spacing: 0) {
            if layout.sheets.count > 1 {
                Text("Sheet \(shown + 1) of \(layout.sheets.count)")
                    .font(.grimoireSymbol(size: 10)).foregroundStyle(SheetColor.baseline)
                    .accessibilityIdentifier("lightbox.count")
                turn("Previous sheet", symbol: "chevron.left", identifier: "lightbox.previous", to: layout.sheet(shown, turnedBy: -1))
                turn("Next sheet", symbol: "chevron.right", identifier: "lightbox.next", to: layout.sheet(shown, turnedBy: 1))
            }
            HoldControl(text: closeText, symbol: "xmark", seconds: Self.holdSeconds, name: "Close the sheet",
                        hint: "Without VoiceOver, hold for two seconds", identifier: "lightbox.close") { close(shown) }
        }
    }

    private func turn(_ name: String, symbol: String, identifier: String, to next: Int?) -> some View {
        HoldControl(symbol: symbol, seconds: Self.turnSeconds, name: name, hint: "Without VoiceOver, hold for one second",
                    identifier: identifier, enabled: next != nil) { if let next { sheet = next } }
    }
}

/// A control for the paper mode: it works when held, once each time, and a tap does nothing. Its
/// ring fills meanwhile.
private struct HoldControl: View {
    var text: String?
    let symbol: String
    let seconds: Double
    let name: String
    let hint: String
    let identifier: String
    var enabled = true
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var holding = false

    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            if let text { Text(text).font(.grimoireSymbol(size: 10)) }
            ZStack {
                Circle().stroke(SheetColor.guide, lineWidth: 1)
                Circle().trim(from: 0, to: holding ? 1 : 0)
                    .stroke(SheetColor.mark, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol).font(.grimoireSymbol(size: 9, weight: .semibold))
            }
            .frame(width: 22, height: 22)
        }
        .foregroundStyle(SheetColor.baseline)
        .opacity(enabled ? 1 : 0.35)
        .padding(.horizontal, ReleaseAppearance.Spacing.panel)
        .frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: seconds, maximumDistance: 40) {
            fill(false)
            action()
        } onPressingChanged: { fill($0) }
        .disabled(!enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if enabled { action() } }
        .accessibilityIdentifier(identifier)
    }

    private func fill(_ pressing: Bool) {
        withAnimation(.calm(pressing ? .linear(duration: seconds) : .easeOut(duration: 0.15), reduceMotion: reduceMotion)) {
            holding = pressing
        }
    }
}

/// A bank card's outline, made larger or smaller until a real card fits it: every bank card is the
/// same size, so afterwards a millimetre on the screen is a millimetre.
@MainActor struct LightboxSizeCheck: View {
    /// Points in a millimetre as worked out from the iPad's model.
    let pointsPerMillimetre: Double
    @Binding var correction: Double
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Double

    private static let card = (width: 85.6, height: 53.98, radius: 3.18)
    private static let step = 0.005

    init(pointsPerMillimetre: Double, correction: Binding<Double>) {
        self.pointsPerMillimetre = pointsPerMillimetre
        _correction = correction
        _draft = State(initialValue: correction.wrappedValue > 0 ? correction.wrappedValue : 1)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: ReleaseAppearance.Spacing.section) {
                        Text("Lay a bank card on the outline. If the edges don't match, move the slider until they do.")
                            .multilineTextAlignment(.center)
                        outline(upright: Self.card.width * scale > Double(proxy.size.width) - 24)
                        HStack(spacing: ReleaseAppearance.Spacing.panel) {
                            nudge("Smaller", symbol: "minus", by: -Self.step)
                            Slider(value: $draft, in: ScreenScale.corrections, step: Self.step)
                                .accessibilityLabel("Outline size")
                                .accessibilityValue(draft.formatted(.percent.precision(.fractionLength(1))))
                            nudge("Larger", symbol: "plus", by: Self.step)
                        }
                        .frame(maxWidth: 460)
                        Text(draft.formatted(.percent.precision(.fractionLength(1)))).manuscriptNote()
                        Button("Back to this iPad's size") { draft = 1 }
                            .grimoireSecondaryButton()
                            .disabled(abs(draft - 1) < Self.step / 2)
                    }
                    .padding(ReleaseAppearance.Spacing.panel)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).tint(ReleaseAppearance.accent)
            .navigationTitle("Check the size")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("It matches") { correction = draft; dismiss() }.fontWeight(.semibold)
                }
            }
            .grimoireSheetSurface()
        }
    }

    private var scale: Double { ScreenScale.corrected(pointsPerMillimetre, by: draft) }

    private func outline(upright: Bool) -> some View {
        let long = Self.card.width * scale, short = Self.card.height * scale
        return RoundedRectangle(cornerRadius: Self.card.radius * scale)
            .strokeBorder(ReleaseAppearance.ink, lineWidth: 1)
            .frame(width: upright ? short : long, height: upright ? long : short)
            .accessibilityElement()
            .accessibilityLabel("Outline of a bank card")
    }

    private func nudge(_ name: String, symbol: String, by amount: Double) -> some View {
        Button { draft = min(ScreenScale.corrections.upperBound, max(ScreenScale.corrections.lowerBound, draft + amount)) } label: {
            Image(systemName: symbol).frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(ReleaseAppearance.accent)
        .accessibilityLabel(name)
    }
}
