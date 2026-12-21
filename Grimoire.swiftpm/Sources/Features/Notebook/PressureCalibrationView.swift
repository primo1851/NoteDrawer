import SwiftUI
import UIKit

/// Find my pressure: write a few words as usual, and the pressure curve is set so that your
/// ordinary pressure sits half way, leaving room to swell and to lighten.
struct PressureCalibrationView: View {
    let current: Double
    let apply: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var forces: [Double] = []
    @State private var clearCount = 0

    private var found: Double? { PressureCalibration.gamma(forces) }
    private var progress: Double { min(1, Double(forces.count) / Double(PressureCalibration.enough)) }

    var body: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            Text("Write “minimum” and “illuminate” with Apple Pencil at your usual speed and pressure.")
                .manuscriptNote(.subheadline)
            PressurePad(clearCount: clearCount) { force in
                guard forces.count < 2048, force.isFinite, force > 0.03, force <= 1 else { return }
                forces.append(force)
            }
                .frame(height: 220)
                .background(ReleaseAppearance.paper, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border))
                .accessibilityLabel("Writing area")
            let result = found
            if let found = result {
                LabeledContent("Your hand", value: PressureCalibration.name(for: found))
                Text("Currently: \(PressureCalibration.name(for: current)).").manuscriptNote(.caption)
            } else if forces.count >= PressureCalibration.enough {
                Text("Pressure stayed near maximum. Try a lighter touch or check that your Pencil supports pressure.")
                    .manuscriptText(.caption)
            } else {
                ProgressView(value: progress) { Text("Keep writing") }
            }
            HStack {
                Button("Start again") { forces = []; clearCount += 1 }.grimoireSecondaryButton()
                Spacer()
                Button("Use this") {
                    if let result { apply(result) }
                    dismiss()
                }
                .grimoirePrimaryButton()
                .disabled(result == nil)
            }
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).grimoireSheetSurface().tint(ReleaseAppearance.accent)
        .navigationTitle("Find my pressure")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A plain writing surface that reports the Pencil's force and leaves a thin trace.
private struct PressurePad: UIViewRepresentable {
    let clearCount: Int
    let reading: (Double) -> Void

    func makeUIView(context: Context) -> PressurePadView {
        let view = PressurePadView()
        view.reading = reading
        return view
    }

    func updateUIView(_ view: PressurePadView, context: Context) {
        view.reading = reading
        if view.clearCount != clearCount { view.clearCount = clearCount; view.clear() }
    }
}

final class PressurePadView: UIView {
    var reading: (Double) -> Void = { _ in }
    var clearCount = 0
    private let trace = CAShapeLayer()
    private let path = UIBezierPath()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        // Dark ink on the light paper, in light and dark appearance alike.
        trace.strokeColor = UIColor(red: 0.16, green: 0.12, blue: 0.2, alpha: 0.85).cgColor
        trace.fillColor = nil
        trace.lineWidth = 1.6
        trace.lineCap = .round
        trace.lineJoin = .round
        layer.addSublayer(trace)
    }
    required init?(coder: NSCoder) { fatalError() }

    func clear() { path.removeAllPoints(); trace.path = nil }

    private func record(_ touches: Set<UITouch>, _ event: UIEvent?, starting: Bool) {
        guard let touch = touches.first(where: { $0.type == .pencil }) else { return }
        var first = starting
        for t in event?.coalescedTouches(for: touch) ?? [touch] {
            let p = t.preciseLocation(in: self)
            if first || path.isEmpty { path.move(to: p); first = false } else { path.addLine(to: p) }
            if t.maximumPossibleForce > 0 { reading(Double(t.force / t.maximumPossibleForce)) }
        }
        trace.path = path.cgPath
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { record(touches, event, starting: true) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { record(touches, event, starting: false) }
}
