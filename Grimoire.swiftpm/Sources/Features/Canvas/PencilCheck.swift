import SwiftUI
import UIKit

/// Settings › About › Apple Pencil check (GRI-703): a scratch pad that records what
/// this iPad's Pencil reports and shows it as a checklist. Nothing is saved.
@MainActor final class PencilCheckModel: ObservableObject {
    @Published var report = PencilCapabilityReport()
    @Published var lastEvent = "Draw with the Pencil, hover, double-tap or squeeze."
    @Published var clearRequest = 0

    init() {
        if #available(iOS 17.5, *) {} else {
            report.rollAvailable = false
            report.squeezeAvailable = false
        }
    }

    func reset() {
        let roll = report.rollAvailable, squeeze = report.squeezeAvailable
        report = PencilCapabilityReport()
        report.rollAvailable = roll
        report.squeezeAvailable = squeeze
        lastEvent = "Draw with the Pencil, hover, double-tap or squeeze."
        clearRequest += 1
    }
}

final class PencilCheckPad: UIView, UIPencilInteractionDelegate {
    private struct Segment { var from: CGPoint; var to: CGPoint; var width: CGFloat }
    private var segments: [Segment] = []
    private var pencil: UITouch?
    private var lastPoint: CGPoint?
    private var predicted: CGPoint?
    private var hoverPoint: CGPoint?
    weak var model: PencilCheckModel?
    var darkPaper = false { didSet { if oldValue != darkPaper { setNeedsDisplay() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
        addGestureRecognizer(hover)
        let interaction = UIPencilInteraction()
        interaction.delegate = self
        addInteraction(interaction)
        isAccessibilityElement = true
        accessibilityLabel = "Pencil check pad"
        accessibilityHint = "Draw with Apple Pencil. Results are listed below."
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) unsupported") }

    func clear() {
        segments = []; pencil = nil; lastPoint = nil; predicted = nil; hoverPoint = nil
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.setFillColor((darkPaper ? UIColor(white: 0.12, alpha: 1) : UIColor(red: 0.96, green: 0.94, blue: 0.89, alpha: 1)).cgColor)
        context.fill(bounds)
        context.setLineCap(.round)
        context.setStrokeColor((darkPaper ? UIColor(white: 0.92, alpha: 1) : UIColor(red: 0.12, green: 0.09, blue: 0.18, alpha: 1)).cgColor)
        for segment in segments {
            context.setLineWidth(segment.width)
            context.move(to: segment.from)
            context.addLine(to: segment.to)
            context.strokePath()
        }
        if let hoverPoint {
            context.setStrokeColor(UIColor.systemPurple.cgColor)
            context.setLineWidth(1)
            context.strokeEllipse(in: CGRect(x: hoverPoint.x - 6, y: hoverPoint.y - 6, width: 12, height: 12))
        }
    }

    private func pressure(_ touch: UITouch) -> Double {
        touch.maximumPossibleForce > 0 ? Double(touch.force / touch.maximumPossibleForce) : 1
    }

    private func record(_ touch: UITouch) {
        let point = touch.preciseLocation(in: self)
        if let predicted {
            model?.report.prediction(gap: Double(hypot(point.x - predicted.x, point.y - predicted.y)))
            self.predicted = nil
        }
        var roll: Double?
        if #available(iOS 17.5, *) { roll = Double(touch.rollAngle) }
        let force = pressure(touch)
        model?.report.pencilSample(pressure: force, altitude: Double(touch.altitudeAngle),
                                   azimuth: Double(touch.azimuthAngle(in: self)), roll: roll)
        if let lastPoint {
            segments.append(Segment(from: lastPoint, to: point, width: 1 + CGFloat(force) * 7))
        }
        lastPoint = point
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch.type == .pencil, pencil == nil {
                pencil = touch
                lastPoint = nil
                hoverPoint = nil
                model?.report.beginPencilStroke()
                record(touch)
                model?.lastEvent = "Pencil down"
            } else if touch.type == .direct {
                // Fingers never ink here, matching the notebook; the count proves arbitration.
                model?.report.fingerTouch(leftInk: false)
                model?.lastEvent = "Finger touch: no ink"
            }
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pencil, touches.contains(pencil) else { return }
        for sample in event?.coalescedTouches(for: pencil) ?? [pencil] { record(sample) }
        if let next = event?.predictedTouches(for: pencil)?.last { predicted = next.preciseLocation(in: self) }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    private func finish(_ touches: Set<UITouch>) {
        guard let pencil, touches.contains(pencil) else { return }
        self.pencil = nil; lastPoint = nil; predicted = nil
        model?.lastEvent = "Pencil up"
    }

    @objc private func hovered(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            hoverPoint = recognizer.location(in: self)
            model?.report.hover(height: Double(recognizer.zOffset))
            model?.lastEvent = "Hovering"
        default:
            hoverPoint = nil
        }
        setNeedsDisplay()
    }

    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
        model?.report.doubleTap()
        model?.lastEvent = "Double-tap"
    }

    @available(iOS 17.5, *)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        guard squeeze.phase == .ended else { return }
        model?.report.squeeze()
        model?.lastEvent = "Squeeze"
    }
}

private struct PencilCheckPadView: UIViewRepresentable {
    let model: PencilCheckModel
    let darkPaper: Bool
    let clearRequest: Int

    final class Coordinator { var clearRequest = 0 }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PencilCheckPad {
        let pad = PencilCheckPad(frame: .zero)
        pad.model = model
        pad.darkPaper = darkPaper
        context.coordinator.clearRequest = clearRequest
        return pad
    }

    func updateUIView(_ pad: PencilCheckPad, context: Context) {
        pad.model = model
        pad.darkPaper = darkPaper
        if context.coordinator.clearRequest != clearRequest {
            context.coordinator.clearRequest = clearRequest
            pad.clear()
        }
    }
}

struct PencilCheckView: View {
    let header: String
    @StateObject private var model = PencilCheckModel()
    @State private var darkPaper = false
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            PencilCheckPadView(model: model, darkPaper: darkPaper, clearRequest: model.clearRequest)
                .frame(minHeight: 260, maxHeight: .infinity)
                .overlay(alignment: .topLeading) {
                    Text(model.lastEvent)
                        .manuscriptText(.caption)
                        .padding(ReleaseAppearance.Spacing.control)
                        .background(ReleaseAppearance.chrome, in: Capsule())
                        .padding(ReleaseAppearance.Spacing.control)
                        .allowsHitTesting(false)
                }
            Divider().overlay(ReleaseAppearance.border)
            List {
                Section {
                    ForEach(model.report.items) { item in
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: Self.symbol(item.result))
                                .foregroundStyle(Self.color(item.result))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                Text(item.name)
                                Text(item.result.detail).manuscriptNote(.caption)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                } footer: {
                    Text("Light and dark paper check that the line appears under the tip on both. Fingers never leave ink. Nothing here is saved.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .listStyle(.insetGrouped)
            .frame(maxHeight: 360)
        }
        .manuscriptList()
        .navigationTitle("Apple Pencil check")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Toggle("Dark paper", isOn: $darkPaper).toggleStyle(.button)
                Button("Clear", systemImage: "eraser") { model.reset(); copied = false }
                Button(copied ? "Copied" : "Copy results", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = header + "\nApple Pencil check\n" + model.report.text
                    copied = true
                }
            }
        }
    }

    private static func symbol(_ result: PencilCapabilityReport.Result) -> String {
        switch result {
        case .passed: "checkmark.circle.fill"
        case .notSeen: "circle.dashed"
        case .unsupported: "minus.circle"
        }
    }

    private static func color(_ result: PencilCapabilityReport.Result) -> Color {
        switch result {
        case .passed: ReleaseAppearance.ink
        case .notSeen: ReleaseAppearance.inkMuted
        case .unsupported: ReleaseAppearance.inkMuted
        }
    }
}
