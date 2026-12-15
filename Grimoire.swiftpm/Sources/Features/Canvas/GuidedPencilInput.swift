import SwiftUI
import UIKit

struct GuidedPencilInput: UIViewRepresentable {
    let pointsPerScreenPoint: Double
    let radius: Double
    let color: UIColor
    let paths: ([VectorInkSample]) -> [[VectorInkSample]]
    let ended: ([VectorInkSample]) -> Void
    /// Tick when the guided stroke moves onto a new snapped length or direction (E7).
    var snapsLength = false
    var snapsDirection = false

    func makeUIView(context: Context) -> GuidedPencilSurface { GuidedPencilSurface() }

    func updateUIView(_ view: GuidedPencilSurface, context: Context) {
        view.pointsPerScreenPoint = pointsPerScreenPoint
        view.radius = radius
        view.color = color
        view.paths = paths
        view.ended = ended
        view.snapsLength = snapsLength
        view.snapsDirection = snapsDirection
    }
}

final class GuidedPencilSurface: UIView {
    private struct StrokeInput {
        let size: CGSize
        let pointsPerScreenPoint: Double
        let radius: Double
        let color: UIColor
        let paths: ([VectorInkSample]) -> [[VectorInkSample]]
        let ended: ([VectorInkSample]) -> Void
    }

    var pointsPerScreenPoint = 1.0
    var radius = 1.0
    var color = UIColor.label
    var paths: ([VectorInkSample]) -> [[VectorInkSample]] = { [$0] }
    var ended: ([VectorInkSample]) -> Void = { _ in }
    var snapsLength = false
    var snapsDirection = false
    private var ticker = SnapTicker()
    private var lastTick = 0.0

    private var samples: [VectorInkSample] = []
    private var pencil: UITouch?
    private var input: StrokeInput?
    private let preview = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        clipsToBounds = true
        layer.addSublayer(preview)
    }

    required init?(coder: NSCoder) { return nil }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard pencil == nil, let touch = touches.first(where: { $0.type == .pencil }) else { return }
        pencil = touch
        input = StrokeInput(size: bounds.size, pointsPerScreenPoint: pointsPerScreenPoint, radius: radius,
                            color: color, paths: paths, ended: ended)
        PencilPreviewActivity.contact(true)
        ticker.reset()
        append(touch)
        redraw()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pencil, touches.contains(pencil) else { return }
        for sample in event?.coalescedTouches(for: pencil) ?? [pencil] { append(sample) }
        redraw()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pencil, touches.contains(pencil), let input else { return }
        for sample in event?.coalescedTouches(for: pencil) ?? [pencil] { append(sample) }
        let completed = samples
        if (snapsLength || snapsDirection), Haptics.enabled, let last = completed.last, #available(iOS 17.5, *) {
            let inverse = 1 / input.pointsPerScreenPoint
            UICanvasFeedbackGenerator(view: self).pathCompleted(at: CGPoint(x: last.x * inverse, y: last.y * inverse))
        }
        resetInput()
        input.ended(completed)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let pencil, touches.contains(pencil) { resetInput() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil, pencil != nil { resetInput() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let input, input.size != bounds.size { resetInput() }
    }

    private func resetInput() {
        pencil = nil
        input = nil
        samples.removeAll(keepingCapacity: true)
        PencilPreviewActivity.contact(false)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.path = nil
        CATransaction.commit()
    }

    private func append(_ touch: UITouch) {
        guard let input else { return }
        let point = touch.preciseLocation(in: self)
        let pressure = touch.maximumPossibleForce > 0 ? Double(touch.force / touch.maximumPossibleForce) : 1
        let force = min(1, max(0, pressure))
        let sample = VectorInkSample(
            x: Double(point.x) * input.pointsPerScreenPoint, y: Double(point.y) * input.pointsPerScreenPoint,
            radius: input.radius * (0.5 + 0.5 * force), pressure: force, altitude: Double(touch.altitudeAngle),
            azimuth: Double(touch.azimuthAngle(in: self)), time: touch.timestamp
        )
        guard sample.valid, samples.last?.point != sample.point else { return }
        if samples.count == 12_000 {
            samples.removeLast()
        }
        samples.append(sample)
    }

    private func redraw() {
        guard let input else { return }
        let outline = CGMutablePath()
        let inverse = 1 / input.pointsPerScreenPoint
        let runs = input.paths(samples)
        if let run = runs.first {
            let key = SnapTicker.key(run.map { LassoPoint(x: $0.x, y: $0.y) }, length: snapsLength, direction: snapsDirection)
            let now = CACurrentMediaTime()
            if ticker.moved(to: key), now - lastTick > 0.03, Haptics.enabled, let end = run.last {
                lastTick = now
                let point = CGPoint(x: end.x * inverse, y: end.y * inverse)
                if #available(iOS 17.5, *) { UICanvasFeedbackGenerator(view: self).alignmentOccurred(at: point) }
                else { UISelectionFeedbackGenerator().selectionChanged() }
            }
        }
        for run in runs {
            let stroke = VectorInkStroke(samples: run, rgba: [0, 0, 0, 1])
            stroke.quads { points in
                outline.addLines(between: points.map { CGPoint(x: $0.x * inverse, y: $0.y * inverse) })
                outline.closeSubpath()
            }
            for point in run {
                let r = point.radius * inverse
                outline.addEllipse(in: CGRect(x: point.x * inverse - r, y: point.y * inverse - r,
                                              width: 2 * r, height: 2 * r))
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.fillColor = input.color.cgColor
        preview.path = outline
        CATransaction.commit()
    }
}

struct PrecisionGuides: View {
    let tool: PrecisionTool
    let origin: LassoPoint
    let angle: Double
    let vanishingPoints: [LassoPoint]
    let scale: Double
    /// The grid to show for the Grid tool, and for the Pen when it snaps (E9).
    var grid: PrecisionGrid? = nil
    var pageSize = CGSize.zero

    var body: some View {
        Canvas { context, size in
            guard tool != .quickShape else { return }
            let center = CGPoint(x: origin.x * scale, y: origin.y * scale)
            let reach = Double(hypot(size.width, size.height))
            var path = Path()
            func line(from a: CGPoint, to b: CGPoint) { path.move(to: a); path.addLine(to: b) }
            func axis(_ heading: Double, distance: Double = 0) {
                let dx = cos(heading), dy = sin(heading)
                let x = Double(center.x) - dy * distance, y = Double(center.y) + dx * distance
                line(from: CGPoint(x: x - dx * reach, y: y - dy * reach),
                     to: CGPoint(x: x + dx * reach, y: y + dy * reach))
            }
            switch tool {
            case .ruler, .symmetry:
                axis(angle)
                if tool == .ruler {
                    let step = max(5, 72 * scale / 25.4 * 5)
                    let count = min(200, Int(reach / step))
                    for tick in -count...count {
                        let d = Double(tick) * step
                        let x = Double(center.x) + cos(angle) * d, y = Double(center.y) + sin(angle) * d
                        line(from: CGPoint(x: x, y: y),
                             to: CGPoint(x: x - sin(angle) * 7, y: y + cos(angle) * 7))
                    }
                }
            case .compass:
                for radius in [20.0, 40, 60] {
                    path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                               width: 2 * radius, height: 2 * radius))
                }
            case .protractor:
                for tick in 0..<24 {
                    let heading = angle + Double(tick) * .pi / 12
                    let x = cos(heading), y = sin(heading)
                    line(from: CGPoint(x: Double(center.x) + x * 34, y: Double(center.y) + y * 34),
                         to: CGPoint(x: Double(center.x) + x * 45, y: Double(center.y) + y * 45))
                }
                axis(angle)
            case .perspective:
                for point in vanishingPoints {
                    let vanishing = CGPoint(x: point.x * scale, y: point.y * scale)
                    for step in 0...8 {
                        line(from: vanishing, to: CGPoint(x: center.x, y: size.height * CGFloat(step) / 8))
                    }
                }
            case .isometric:
                for heading in [angle + .pi / 6, angle + .pi / 2, angle + .pi * 5 / 6] {
                    for offset in -10...10 { axis(heading, distance: Double(offset) * 24) }
                }
            case .quickShape:
                break
            case .grid, .pen:
                if let grid {
                    var lines = Path()
                    for polyline in grid.lines(width: Double(pageSize.width), height: Double(pageSize.height)) {
                        guard let first = polyline.first else { continue }
                        lines.move(to: CGPoint(x: first.x * scale, y: first.y * scale))
                        for p in polyline.dropFirst() { lines.addLine(to: CGPoint(x: p.x * scale, y: p.y * scale)) }
                    }
                    context.stroke(lines, with: .color(ReleaseAppearance.accent.opacity(0.28)), lineWidth: 0.6)
                }
            }
            path.addEllipse(in: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6))
            context.stroke(path, with: .color(ReleaseAppearance.accent.opacity(0.55)), lineWidth: 1)
        }.accessibilityHidden(true)
    }
}
