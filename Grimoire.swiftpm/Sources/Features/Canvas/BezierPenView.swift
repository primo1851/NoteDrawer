import SwiftUI

/// The Pen tool's surface (E9). Tap to place a point, drag while placing to pull out handles,
/// drag a point, a handle or the curve itself to reshape it, tap the first point to close the
/// curve, and double-tap a point to switch it between smooth and corner.
struct BezierPenView: View {
    @Binding var path: BezierPath
    @Binding var selection: Int?
    /// Screen points per page point.
    let scale: Double
    let color: Color
    /// Width of the curve in page points.
    let lineWidth: Double
    /// Where a placed or moved point lands: on the grid when snapping.
    let snap: (LassoPoint) -> LassoPoint
    /// A tap away from a closed curve finishes it, so the next one can start.
    let finishClosed: () -> Void
    /// While picking, a tap chooses a stroke on the page to edit.
    let picking: Bool
    let pick: (LassoPoint) -> Void

    private enum Drag {
        case ignore
        case pull(Int)
        case anchor(Int, dx: Double, dy: Double)
        case handle(Int, out: Bool, dx: Double, dy: Double)
    }
    @State private var drag: Drag?

    private var tolerance: Double { 14 / max(0.001, scale) }

    var body: some View {
        Canvas { context, _ in draw(in: &context) }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged(moved)
                .onEnded { _ in drag = nil })
            .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { value in
                if case .anchor(let i)? = path.hit(page(value.location), tolerance: tolerance) {
                    path.toggleSmooth(i)
                    selection = i
                    Haptics.selection()
                }
            })
            .accessibilityLabel("Pen canvas")
            .accessibilityHint("Tap to place points; drag to pull out handles.")
    }

    private func page(_ location: CGPoint) -> LassoPoint {
        LassoPoint(x: Double(location.x) / scale, y: Double(location.y) / scale)
    }

    private func moved(_ value: DragGesture.Value) {
        let p = page(value.location)
        guard let current = drag else { begin(at: page(value.startLocation)); return }
        switch current {
        case .ignore:
            break
        case .pull(let i):
            path.pull(i, toward: p)
        case .anchor(let i, let dx, let dy):
            path.moveAnchor(i, to: snap(LassoPoint(x: p.x + dx, y: p.y + dy)))
        case .handle(let i, let out, let dx, let dy):
            path.moveHandle(i, out: out, to: LassoPoint(x: p.x + dx, y: p.y + dy))
        }
    }

    private func begin(at start: LassoPoint) {
        if picking { pick(start); drag = .ignore; return }
        switch path.hit(start, tolerance: tolerance) {
        case .handle(let i, let out)?:
            let h = (out ? path.anchors[i].outHandle : path.anchors[i].inHandle) ?? start
            drag = .handle(i, out: out, dx: h.x - start.x, dy: h.y - start.y)
            selection = i
        case .anchor(let i)?:
            if i == 0, !path.closed, path.anchors.count >= 3, selection == path.anchors.count - 1 {
                path.closed = true
                selection = 0
                drag = .ignore
                Haptics.tap()
            } else {
                let a = path.anchors[i].point
                drag = .anchor(i, dx: a.x - start.x, dy: a.y - start.y)
                selection = i
            }
        case .segment(let s, let t)?:
            if let i = path.insertAnchor(segment: s, at: t) {
                let a = path.anchors[i].point
                drag = .anchor(i, dx: a.x - start.x, dy: a.y - start.y)
                selection = i
                Haptics.selection()
            } else {
                drag = .ignore
            }
        case nil:
            if path.closed { finishClosed() }
            guard path.anchors.count < BezierPath.maxAnchors else { drag = .ignore; return }
            path.append(snap(start))
            selection = path.anchors.count - 1
            drag = .pull(path.anchors.count - 1)
        }
    }

    private func draw(in context: inout GraphicsContext) {
        func screen(_ p: LassoPoint) -> CGPoint { CGPoint(x: p.x * scale, y: p.y * scale) }
        let points = path.polyline(steps: 32)
        if points.count > 1 {
            var curve = Path()
            curve.move(to: screen(points[0]))
            for p in points.dropFirst() { curve.addLine(to: screen(p)) }
            context.stroke(curve, with: .color(color), style: StrokeStyle(lineWidth: max(1, lineWidth * scale), lineCap: .round, lineJoin: .round))
            context.stroke(curve, with: .color(ReleaseAppearance.accent.opacity(0.7)), lineWidth: 1)
        }
        let accent = ReleaseAppearance.accent
        for (i, anchor) in path.anchors.enumerated() {
            let center = screen(anchor.point)
            for handle in [anchor.inHandle, anchor.outHandle].compactMap({ $0 }) {
                let h = screen(handle)
                var line = Path()
                line.move(to: center)
                line.addLine(to: h)
                context.stroke(line, with: .color(accent.opacity(0.8)), lineWidth: 1)
                let knob = CGRect(x: h.x - 4.5, y: h.y - 4.5, width: 9, height: 9)
                context.fill(Path(ellipseIn: knob), with: .color(.white))
                context.stroke(Path(ellipseIn: knob), with: .color(accent), lineWidth: 1.5)
            }
            let closable = i == 0 && !path.closed && path.anchors.count >= 3
            let size: CGFloat = closable ? 13 : 10
            let rect = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
            let shape = anchor.smooth ? Path(ellipseIn: rect) : Path(rect)
            context.fill(shape, with: .color(i == selection ? accent : .white))
            context.stroke(shape, with: .color(accent), lineWidth: 1.5)
        }
    }
}
