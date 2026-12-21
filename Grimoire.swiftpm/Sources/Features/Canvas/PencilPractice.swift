import SwiftUI
import UIKit

/// Settings › Apple Pencil › Pencil practice (E10): a scratch pad that says what the Pencil
/// just did — squeeze-hold dial ticks and sweeps, air sweeps and loops, shortcut strokes and
/// sigils — with a sensitivity for each, so they can be tuned to one's own hand. Nothing is saved
/// but the sensitivities.
@MainActor final class PencilPracticeModel: ObservableObject {
    struct Event: Identifiable, Equatable {
        let id = UUID()
        var symbol: String
        var text: String
        var recognised: Bool
    }
    @Published var events: [Event] = []
    @Published var clearRequest = 0

    func note(_ text: String, symbol: String, recognised: Bool = true) {
        events.insert(Event(symbol: symbol, text: text, recognised: recognised), at: 0)
        if events.count > 12 { events.removeLast(events.count - 12) }
    }
}

final class PencilPracticePad: UIView, UIPencilInteractionDelegate {
    weak var model: PencilPracticeModel?
    var sigils: [Sigil] = []
    private var stroke: [CGPoint] = []
    private var strokes: [[CGPoint]] = []
    private var pencil: UITouch?
    private var hoverPoint: CGPoint?
    private var air = AirGestureDetector()
    private var dial = PencilDial()
    private var dialTotal = 0
    private var sweepStart: (point: CGPoint, time: TimeInterval)?
    private var squeezeHeld = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:))))
        let interaction = UIPencilInteraction()
        interaction.delegate = self
        addInteraction(interaction)
        isAccessibilityElement = true
        accessibilityLabel = "Pencil practice pad"
        accessibilityHint = "Draw shapes, squeeze and roll, or gesture above the pad. What was recognized is listed beside it."
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) unsupported") }

    func clear() { strokes = []; stroke = []; setNeedsDisplay() }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.setFillColor(UIColor(red: 0.96, green: 0.94, blue: 0.89, alpha: 1).cgColor)
        context.fill(bounds)
        context.setLineCap(.round); context.setLineJoin(.round); context.setLineWidth(3)
        context.setStrokeColor(UIColor(red: 0.12, green: 0.09, blue: 0.18, alpha: 0.85).cgColor)
        for line in strokes + [stroke] where line.count > 1 {
            context.move(to: line[0])
            for point in line.dropFirst() { context.addLine(to: point) }
            context.strokePath()
        }
        if let hoverPoint {
            context.setStrokeColor(UIColor.systemPurple.cgColor); context.setLineWidth(1)
            context.strokeEllipse(in: CGRect(x: hoverPoint.x - 6, y: hoverPoint.y - 6, width: 12, height: 12))
        }
    }

    // MARK: Shapes and sigils

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard pencil == nil, let touch = touches.first(where: { $0.type == .pencil }) else { return }
        pencil = touch
        stroke = [touch.preciseLocation(in: self)]
        air.reset()
        hoverPoint = nil
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pencil, touches.contains(pencil) else { return }
        for sample in event?.coalescedTouches(for: pencil) ?? [pencil] { stroke.append(sample.preciseLocation(in: self)) }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, recognise: true) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches, recognise: false) }

    private func finish(_ touches: Set<UITouch>, recognise: Bool) {
        guard let pencil, touches.contains(pencil) else { return }
        self.pencil = nil
        let drawn = stroke
        strokes.append(drawn)
        if strokes.count > 8 { strokes.removeFirst() }
        stroke = []
        setNeedsDisplay()
        guard recognise else { return }
        let points = drawn.map { SigilPoint(Double($0.x), Double($0.y)) }
        guard let found = StrokeMatcher.closest(points, sigils: sigils) else {
            model?.note("Too small to be a shape", symbol: "scribble", recognised: false)
            return
        }
        let name: String
        switch found.match {
        case .builtIn(let kind): name = kind.title
        case .sigil(let id): name = "Sigil “" + (sigils.first { $0.id == id }?.name ?? "?") + "”"
        }
        let percent = Int((found.score * 100).rounded())
        let needed = Int((StrokeMatcher.threshold * 100).rounded())
        if found.score >= StrokeMatcher.threshold {
            model?.note("\(name) · \(percent)% (needs \(needed)%)", symbol: "checkmark.seal")
        } else {
            model?.note("Nearest is \(name) · \(percent)%, needs \(needed)%", symbol: "questionmark.circle", recognised: false)
        }
    }

    // MARK: Hover and air gestures

    @objc private func hovered(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            let point = recognizer.location(in: self)
            hoverPoint = point
            if let gesture = air.update(x: Double(point.x), y: Double(point.y), height: Double(recognizer.zOffset),
                                        time: ProcessInfo.processInfo.systemUptime) {
                switch gesture {
                case .flick(let direction):
                    model?.note(direction > 0 ? "Air sweep: next page" : "Air sweep: previous page", symbol: "hand.wave")
                case .circle:
                    model?.note("Air loop: quick actions", symbol: "circle.dashed")
                }
            }
        default:
            hoverPoint = nil
            air.reset()
        }
        setNeedsDisplay()
    }

    // MARK: Squeeze and hold

    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
        model?.note("Double-tap", symbol: "hand.tap")
    }

    @available(iOS 17.5, *)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        switch squeeze.phase {
        case .began:
            dial = PencilDial(); dialTotal = 0; squeezeHeld = false
            if let pose = squeeze.hoverPose {
                _ = dial.update(roll: Double(pose.rollAngle))
                sweepStart = (pose.location, squeeze.timestamp)
            } else { sweepStart = nil }
        case .changed:
            guard let pose = squeeze.hoverPose else { break }
            if let start = sweepStart, !squeezeHeld {
                let turn = PencilFlick.direction(dx: Double(pose.location.x - start.point.x), dy: Double(pose.location.y - start.point.y),
                                                 elapsed: squeeze.timestamp - start.time)
                if turn != 0 {
                    squeezeHeld = true; sweepStart = nil
                    model?.note(turn > 0 ? "Squeeze sweep: next page" : "Squeeze sweep: previous page", symbol: "arrow.left.arrow.right")
                    break
                }
                if squeeze.timestamp - start.time > PencilFlick.window { sweepStart = (pose.location, squeeze.timestamp) }
            }
            let ticks = dial.update(roll: Double(pose.rollAngle))
            if ticks != 0 {
                squeezeHeld = true; sweepStart = nil
                dialTotal += ticks
                UISelectionFeedbackGenerator().selectionChanged()
                model?.note("Dial \(ticks > 0 ? "+" : "")\(ticks) · \(dialTotal) in all", symbol: "dial.medium")
            }
        case .ended:
            if !squeezeHeld { model?.note("Squeeze: opens the squeeze action", symbol: "hand.pinch") }
            squeezeHeld = false
        case .cancelled:
            squeezeHeld = false
        @unknown default:
            break
        }
    }
}

struct PencilPracticePadView: UIViewRepresentable {
    @ObservedObject var model: PencilPracticeModel
    var sigils: [Sigil]

    func makeUIView(context: Context) -> PencilPracticePad {
        let pad = PencilPracticePad()
        pad.model = model
        pad.sigils = sigils
        return pad
    }

    func updateUIView(_ pad: PencilPracticePad, context: Context) {
        pad.model = model
        pad.sigils = sigils
        if context.coordinator.clearRequest != model.clearRequest {
            context.coordinator.clearRequest = model.clearRequest
            pad.clear()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var clearRequest = 0 }
}

struct PencilPracticeView: View {
    let sigils: [Sigil]
    @StateObject private var model = PencilPracticeModel()
    @AppStorage(PencilSensitivity.storageKey) private var stored = ""

    private var sensitivity: PencilSensitivity { PencilSensitivity.decode(stored) }

    private func binding(_ key: WritableKeyPath<PencilSensitivity, Double>) -> Binding<Double> {
        Binding(get: { sensitivity[keyPath: key] }, set: { value in
            var next = sensitivity
            next[keyPath: key] = value
            stored = next.encoded
            PencilSensitivity.current = next
        })
    }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width > 760
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: ReleaseAppearance.Spacing.inset)) : AnyLayout(VStackLayout(spacing: ReleaseAppearance.Spacing.inset))
            layout {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                    PencilPracticePadView(model: model, sigils: sigils)
                        .frame(minHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
                        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border))
                    HStack {
                        Text("Draw a shape or sigil, squeeze and roll or sweep, or gesture held high above the pad.")
                            .manuscriptNote(.caption)
                        Spacer()
                        Button("Clear") { model.clearRequest += 1; model.events = [] }
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                    recognised
                    sliders
                }
                .frame(width: wide ? 340 : nil)
            }
            .padding(ReleaseAppearance.Spacing.inset)
        }
        .manuscriptList()
        .navigationTitle("Pencil practice")
        .onAppear { PencilSensitivity.current = sensitivity }
    }

    private var recognised: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
            Text("Recognized").rubricHeading().accessibilityAddTraits(.isHeader)
            if model.events.isEmpty {
                Text("Nothing yet.").manuscriptNote(.callout)
            }
            ForEach(model.events) { event in
                Label(event.text, systemImage: event.symbol)
                    .manuscriptText(.callout)
                    .foregroundStyle(event.recognised ? ReleaseAppearance.ink : ReleaseAppearance.inkMuted)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(ReleaseAppearance.Spacing.panel)
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
    }

    private var sliders: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            Text("Sensitivity").rubricHeading().accessibilityAddTraits(.isHeader)
            slider("Squeeze dial", detail: "\(Int((sensitivity.dialStep * 180 / .pi).rounded()))° of roll a step", \.dial)
            slider("Squeeze sweep", detail: "\(Int(sensitivity.sweepDistance)) pt sideways", \.sweep)
            slider("Air sweep", detail: "\(Int(sensitivity.airSweepDistance)) pt held high", \.airSweep)
            slider("Air loop", detail: "\(Int((sensitivity.loopTurn / (2 * .pi) * 100).rounded()))% of a turn", \.airLoop)
            slider("Shapes and sigils", detail: "\(Int((sensitivity.shapeThreshold * 100).rounded()))% match", \.shapes)
            Button("Reset to tested values") {
                stored = PencilSensitivity().encoded
                PencilSensitivity.current = PencilSensitivity()
            }
            .manuscriptText(.callout)
            .frame(minHeight: ReleaseAppearance.touchTarget)
            Text("Further right takes a slighter gesture, and may catch ones you did not mean.")
                .manuscriptNote(.caption)
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
    }

    private func slider(_ title: String, detail: String, _ key: WritableKeyPath<PencilSensitivity, Double>) -> some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            HStack {
                Text(title).manuscriptText(.callout)
                Spacer()
                Text(detail).manuscriptNote(.caption).monospacedDigit()
            }
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                Text("Clear").manuscriptNote(.caption)
                Slider(value: binding(key), in: 0...1).accessibilityLabel(title + " sensitivity")
                Text("Slight").manuscriptNote(.caption)
            }
        }
    }
}
