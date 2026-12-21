import SwiftUI

/// Sections of the brush editor, grouped the way painters look for them.
enum StudioSection: String, CaseIterable, Identifiable {
    case stroke = "Stroke"
    case taper = "Taper"
    case pressure = "Pressure and tilt"
    case grain = "Shape and grain"
    case wet = "Wet paint"
    case properties = "Properties"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .stroke: return "scribble.variable"
        case .taper: return "pencil.tip"
        case .pressure: return "applepencil"
        case .grain: return "circle.dotted"
        case .wet: return "drop"
        case .properties: return "info.circle"
        }
    }
}

/// A full-width slider with its name on the left and its value on the right, above the track.
struct StudioSlider: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var format: String = "%.2f"

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).manuscriptText(.subheadline)
                Spacer(minLength: 8)
                Text(String(format: format, value)).manuscriptText(.subheadline).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted)
            }
            Slider(value: $value, in: range).accessibilityLabel(title)
        }
        .padding(.vertical, ReleaseAppearance.Spacing.small)
    }
}

/// A titled group of controls on a tile background.
struct StudioGroup<Content: View>: View {
    var title: String
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).manuscriptText(.caption).fontWeight(.semibold).foregroundStyle(ReleaseAppearance.inkMuted)
                .textCase(.uppercase).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 8) { content }
                .padding(ReleaseAppearance.Spacing.panel)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            if let footer {
                Text(footer).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
    }
}

/// Draggable pressure curve. Points are kept in order; the end points stay at the left and right edges.
/// Tap the grid to add a point, double-tap a point to remove it.
struct PressureCurveEditor: View {
    @Binding var points: [BrushPressurePoint]?
    var title: String

    private static let linear = [BrushPressurePoint(x: 0, y: 0), BrushPressurePoint(x: 1, y: 1)]
    @State private var dragging: Int? = nil

    private var current: [BrushPressurePoint] { points ?? Self.linear }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { g in
                let w = g.size.width
                let h = g.size.height
                ZStack {
                    grid(width: w, height: h)
                    curvePath(width: w, height: h)
                        .stroke(ReleaseAppearance.accent, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                    ForEach(Array(current.enumerated()), id: \.offset) { item in
                        handle(index: item.offset, point: item.element, width: w, height: h)
                    }
                }
                .coordinateSpace(.named("curve"))
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { tap in addPoint(at: tap.location, width: w, height: h) })
            }
            .frame(height: 170)
            .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border, lineWidth: 1))
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityValue(points == nil ? "Linear" : "\(current.count) points")
            .accessibilityHint("Swipe up for a softer response, down for a firmer one.")
            .accessibilityAdjustableAction { direction in
                if direction == .increment { bend(by: 0.05) }
                if direction == .decrement { bend(by: -0.05) }
            }
            HStack {
                Text("Light touch").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                Spacer()
                Button("Reset to linear") { points = nil }
                    .manuscriptText(.caption).disabled(points == nil)
                Spacer()
                Text("Firm press").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
    }

    private func position(_ p: BrushPressurePoint, width: CGFloat, height: CGFloat) -> CGPoint {
        CGPoint(x: CGFloat(p.x) * width, y: (1 - CGFloat(p.y)) * height)
    }

    private func grid(width: CGFloat, height: CGFloat) -> some View {
        Path { path in
            for i in 1..<4 {
                let x = width * CGFloat(i) / 4
                let y = height * CGFloat(i) / 4
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: height))
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: width, y: y))
            }
        }
        .stroke(ReleaseAppearance.border, lineWidth: 0.5)
    }

    private func curvePath(width: CGFloat, height: CGFloat) -> Path {
        Path { path in
            let pts = current
            guard let first = pts.first else { return }
            path.move(to: CGPoint(x: 0, y: (1 - CGFloat(first.y)) * height))
            for p in pts { path.addLine(to: position(p, width: width, height: height)) }
            if let last = pts.last { path.addLine(to: CGPoint(x: width, y: (1 - CGFloat(last.y)) * height)) }
        }
    }

    private func handle(index: Int, point: BrushPressurePoint, width: CGFloat, height: CGFloat) -> some View {
        let active = dragging == index
        return Circle()
            .fill(active ? ReleaseAppearance.accent : ReleaseAppearance.panel)
            .frame(width: 18, height: 18)
            .overlay(Circle().strokeBorder(ReleaseAppearance.accent, lineWidth: 2))
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .onTapGesture(count: 2) { remove(index) }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("curve"))
                .onChanged { v in move(index, to: v.location, width: width, height: height) }
                .onEnded { _ in dragging = nil })
            .position(position(point, width: width, height: height))
    }

    private func move(_ index: Int, to location: CGPoint, width: CGFloat, height: CGFloat) {
        dragging = index
        var pts = current
        guard pts.indices.contains(index) else { return }
        let y = min(1, max(0, 1 - Double(location.y / max(1, height))))
        var x = min(1, max(0, Double(location.x / max(1, width))))
        if index == 0 {
            x = 0
        } else if index == pts.count - 1 {
            x = 1
        } else {
            let low = pts[index - 1].x + 0.02
            let high = pts[index + 1].x - 0.02
            x = min(high, max(low, x))
        }
        pts[index] = BrushPressurePoint(x: x, y: y)
        points = pts
    }

    private func addPoint(at location: CGPoint, width: CGFloat, height: CGFloat) {
        var pts = current
        guard pts.count < 8 else { return }
        let x = min(0.98, max(0.02, Double(location.x / max(1, width))))
        let y = min(1, max(0, 1 - Double(location.y / max(1, height))))
        guard !pts.contains(where: { abs($0.x - x) < 0.04 }) else { return }
        pts.append(BrushPressurePoint(x: x, y: y))
        pts.sort { $0.x < $1.x }
        points = pts
    }

    private func remove(_ index: Int) {
        var pts = current
        guard index > 0, index < pts.count - 1 else { return }
        pts.remove(at: index)
        points = pts
    }

    /// Accessibility: lift or lower the middle of the curve.
    private func bend(by amount: Double) {
        var pts = current
        if pts.count == 2 {
            pts.insert(BrushPressurePoint(x: 0.5, y: 0.5), at: 1)
        }
        let mid = pts.count / 2
        let y = min(1, max(0, pts[mid].y + amount))
        pts[mid] = BrushPressurePoint(x: pts[mid].x, y: y)
        points = pts
    }
}
