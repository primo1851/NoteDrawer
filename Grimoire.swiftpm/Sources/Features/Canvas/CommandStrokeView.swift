import UIKit

/// Catches one Apple Pencil stroke as a symbol instead of ink (E7 shortcut strokes and sigils).
/// Laid over the page while command mode is on, and used on its own to record a sigil. A finger
/// touch cancels, so the page can still be left with a tap.
final class CommandStrokeView: UIView {
    var onStroke: (([CGPoint]) -> Void)?
    var onCancel: (() -> Void)?
    /// Keeps the drawn trail until the next stroke, for recording sigils.
    var keepsTrail = false
    /// Recording a sigil also takes a finger.
    var acceptsFingers = false
    var tint: UIColor = .systemPurple { didSet { trail.strokeColor = tint.withAlphaComponent(0.75).cgColor } }
    private let trail = CAShapeLayer()
    private var points: [CGPoint] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        trail.fillColor = nil
        trail.lineWidth = 5
        trail.lineCap = .round
        trail.lineJoin = .round
        trail.strokeColor = tint.withAlphaComponent(0.75).cgColor
        trail.shadowColor = tint.cgColor
        trail.shadowRadius = 6
        trail.shadowOpacity = 0.5
        trail.shadowOffset = .zero
        layer.addSublayer(trail)
        accessibilityLabel = "Draw a command with Apple Pencil"
    }
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() { super.layoutSubviews(); trail.frame = bounds }

    func clear() { points = []; redraw() }

    private func redraw() {
        let path = UIBezierPath()
        for (i, p) in points.enumerated() { if i == 0 { path.move(to: p) } else { path.addLine(to: p) } }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        trail.opacity = 1
        trail.path = path.cgPath
        CATransaction.commit()
    }

    private func collect(_ touch: UITouch, _ event: UIEvent?) {
        for t in event?.coalescedTouches(for: touch) ?? [touch] {
            let p = t.preciseLocation(in: self)
            if let last = points.last, hypot(p.x - last.x, p.y - last.y) < 1 { continue }
            points.append(p)
        }
        if points.count > 4000 { points = points.enumerated().compactMap { $0.offset % 2 == 0 ? $0.element : nil } }
        redraw()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        guard touch.type == .pencil || acceptsFingers else { onCancel?(); return }
        points = []
        collect(touch, event)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, touch.type == .pencil || acceptsFingers else { return }
        collect(touch, event)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, touch.type == .pencil || acceptsFingers else { return }
        collect(touch, event)
        let stroke = points
        if !keepsTrail {
            CATransaction.begin(); CATransaction.setAnimationDuration(0.35)
            trail.opacity = 0
            CATransaction.commit()
            points = []
        }
        onStroke?(stroke)
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { clear() }
}
