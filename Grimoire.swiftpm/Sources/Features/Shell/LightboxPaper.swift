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

/// No auto-lock while the owner writes, and full brightness while paper lies on the screen, then
/// both as they were.
@MainActor final class LightboxLamp {
    private var before: (screen: UIScreen, brightness: CGFloat)?
    /// Whether auto-lock was off already. Nil while the lamp is off.
    private var stayedOn: Bool?

    /// Without full brightness the screen keeps the owner's, even if they change it meanwhile.
    func turnOn(fullBrightness: Bool = true) {
        guard stayedOn == nil else { return }
        if fullBrightness {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
            before = (scene.screen, scene.screen.brightness)
            scene.screen.brightness = 1
        }
        stayedOn = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func turnOff() {
        guard let stayedOn else { return }
        if let before { before.screen.brightness = before.brightness }
        UIApplication.shared.isIdleTimerDisabled = stayedOn
        before = nil
        self.stayedOn = nil
    }
}

/// The sheet at real size, filling the screen, with paper on top of it. A hand resting on the paper
/// changes nothing; only holding the top right corner closes it.
@MainActor struct LightboxPaper: View {
    let settings: LightboxSettings
    let sheet: Int
    let pointsPerMillimetre: Double
    let close: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lamp = LightboxLamp()
    @State private var holding = false

    static let holdSeconds = 2.0

    var body: some View {
        GeometryReader { proxy in
            let sheets = LightboxLayout(settings, width: Double(proxy.size.width), height: Double(proxy.size.height),
                                        pointsPerMillimetre: pointsPerMillimetre).sheets
            LightboxSheetView(sheet: sheets[min(max(0, sheet), sheets.count - 1)], settings: settings)
                .accessibilityElement()
                .accessibilityLabel("Sheet to trace")
                .accessibilityIdentifier("lightbox.paper")
        }
        .overlay(alignment: .topTrailing) { corner }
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

    private var corner: some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            Text("Hold here to close").font(.grimoireSymbol(size: 10))
            ZStack {
                Circle().stroke(SheetColor.guide, lineWidth: 1)
                Circle().trim(from: 0, to: holding ? 1 : 0)
                    .stroke(SheetColor.mark, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "xmark").font(.grimoireSymbol(size: 9, weight: .semibold))
            }
            .frame(width: 22, height: 22)
        }
        .foregroundStyle(SheetColor.baseline)
        .padding(.horizontal, ReleaseAppearance.Spacing.panel)
        .frame(minWidth: 88, minHeight: ReleaseAppearance.touchTarget, alignment: .trailing)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: Self.holdSeconds, maximumDistance: 40, perform: close) { pressing in
            withAnimation(.calm(pressing ? .linear(duration: Self.holdSeconds) : .easeOut(duration: 0.15), reduceMotion: reduceMotion)) {
                holding = pressing
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Close the sheet")
        .accessibilityHint("Without VoiceOver, hold for two seconds")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { close() }
        .accessibilityIdentifier("lightbox.close")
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
