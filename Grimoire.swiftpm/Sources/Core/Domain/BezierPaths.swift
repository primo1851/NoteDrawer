import Foundation

// Editable curves (E9). A Bézier path is anchors with handles, drawn with the Pen tool or made
// from an existing stroke. It is stored as an ordinary vector ink stroke whose samples are the
// anchors and whose per-segment handles give the curve, so it renders, exports and selects like
// any other ink.

/// One point of an editable curve. Handles are page positions; nil leaves the anchor straight.
struct BezierAnchor: Equatable {
    var point: LassoPoint
    var inHandle: LassoPoint? = nil
    var outHandle: LassoPoint? = nil
    /// A smooth anchor keeps its two handles in line; a corner lets them point anywhere.
    var smooth = false
    /// The stroke's width here as a multiple of the curve's width (E10); nil is even width.
    var width: Double? = nil
    /// Pencil pressure here, for brushes that read it; nil is full pressure.
    var pressure: Double? = nil

    static let widthRange = 0.05...8.0
}

struct BezierPath: Equatable {
    static let maxAnchors = 2000
    static var widthLimit: ClosedRange<Double> { BezierAnchor.widthRange }
    var anchors: [BezierAnchor] = []
    var closed = false

    enum Hit: Equatable {
        case anchor(Int)
        case handle(Int, out: Bool)
        case segment(Int, t: Double)
    }

    var segmentCount: Int { anchors.count < 2 ? 0 : (closed ? anchors.count : anchors.count - 1) }

    /// Start, first control, second control and end of a segment.
    func controls(_ segment: Int) -> (LassoPoint, LassoPoint, LassoPoint, LassoPoint) {
        let a = anchors[segment], b = anchors[(segment + 1) % anchors.count]
        return (a.point, a.outHandle ?? a.point, b.inHandle ?? b.point, b.point)
    }

    func point(on segment: Int, at t: Double) -> LassoPoint {
        let (p0, c1, c2, p3) = controls(segment)
        let u = 1 - t
        let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
        return LassoPoint(x: a * p0.x + b * c1.x + c * c2.x + d * p3.x, y: a * p0.y + b * c1.y + c * c2.y + d * p3.y)
    }

    /// Points along the whole path, for drawing previews.
    func polyline(steps: Int = 24) -> [LassoPoint] {
        guard let first = anchors.first else { return [] }
        var out = [first.point]
        for s in 0..<segmentCount { for i in 1...max(1, steps) { out.append(point(on: s, at: Double(i) / Double(max(1, steps)))) } }
        return out
    }

    // MARK: Editing

    /// Adds an anchor at the end; dragging from it pulls out matching handles.
    mutating func append(_ point: LassoPoint) {
        guard anchors.count < Self.maxAnchors, point.finite else { return }
        anchors.append(BezierAnchor(point: point))
    }

    /// Pulls an anchor's handles toward a point, like dragging while placing it with the Pen.
    mutating func pull(_ index: Int, toward point: LassoPoint) {
        guard anchors.indices.contains(index), point.finite else { return }
        let p = anchors[index].point
        if hypot(point.x - p.x, point.y - p.y) < 0.5 {
            anchors[index].outHandle = nil; anchors[index].inHandle = nil; anchors[index].smooth = false
            return
        }
        anchors[index].outHandle = point
        anchors[index].inHandle = LassoPoint(x: 2 * p.x - point.x, y: 2 * p.y - point.y)
        anchors[index].smooth = true
    }

    /// Moves an anchor; its handles move with it.
    mutating func moveAnchor(_ index: Int, to point: LassoPoint) {
        guard anchors.indices.contains(index), point.finite else { return }
        let old = anchors[index].point
        let dx = point.x - old.x, dy = point.y - old.y
        anchors[index].point = point
        anchors[index].inHandle = anchors[index].inHandle.map { LassoPoint(x: $0.x + dx, y: $0.y + dy) }
        anchors[index].outHandle = anchors[index].outHandle.map { LassoPoint(x: $0.x + dx, y: $0.y + dy) }
    }

    /// Moves one handle. On a smooth anchor the other handle turns to stay in line, keeping its length.
    mutating func moveHandle(_ index: Int, out: Bool, to point: LassoPoint) {
        guard anchors.indices.contains(index), point.finite else { return }
        var a = anchors[index]
        if out { a.outHandle = point } else { a.inHandle = point }
        if a.smooth, let other = out ? a.inHandle : a.outHandle {
            let length = hypot(other.x - a.point.x, other.y - a.point.y)
            let dx = a.point.x - point.x, dy = a.point.y - point.y
            let d = hypot(dx, dy)
            if d > 0.000001 {
                let mirrored = LassoPoint(x: a.point.x + dx / d * length, y: a.point.y + dy / d * length)
                if out { a.inHandle = mirrored } else { a.outHandle = mirrored }
            }
        }
        anchors[index] = a
    }

    /// Turns a corner smooth (handles brought into line, or made from its neighbours) or a smooth anchor into a corner.
    mutating func toggleSmooth(_ index: Int) {
        guard anchors.indices.contains(index) else { return }
        if anchors[index].smooth { anchors[index].smooth = false; return }
        let p = anchors[index].point
        let previous = index > 0 ? anchors[index - 1].point : (closed ? anchors.last?.point : nil)
        let next = index + 1 < anchors.count ? anchors[index + 1].point : (closed ? anchors.first?.point : nil)
        var dx = 0.0, dy = 0.0
        if let o = anchors[index].outHandle, let i = anchors[index].inHandle { dx = o.x - i.x; dy = o.y - i.y }
        else if let previous, let next { dx = next.x - previous.x; dy = next.y - previous.y }
        else if let next { dx = next.x - p.x; dy = next.y - p.y }
        else if let previous { dx = p.x - previous.x; dy = p.y - previous.y }
        let d = hypot(dx, dy)
        guard d > 0.000001 else { return }
        let ux = dx / d, uy = dy / d
        let inLength = anchors[index].inHandle.map { hypot($0.x - p.x, $0.y - p.y) } ?? previous.map { hypot($0.x - p.x, $0.y - p.y) / 3 } ?? 0
        let outLength = anchors[index].outHandle.map { hypot($0.x - p.x, $0.y - p.y) } ?? next.map { hypot($0.x - p.x, $0.y - p.y) / 3 } ?? 0
        anchors[index].inHandle = inLength > 0 ? LassoPoint(x: p.x - ux * inLength, y: p.y - uy * inLength) : nil
        anchors[index].outHandle = outLength > 0 ? LassoPoint(x: p.x + ux * outLength, y: p.y + uy * outLength) : nil
        anchors[index].smooth = true
    }

    /// Splits a segment at t, keeping the curve's shape exactly. Returns the new anchor's index.
    @discardableResult mutating func insertAnchor(segment: Int, at t: Double) -> Int? {
        guard (0..<segmentCount).contains(segment), anchors.count < Self.maxAnchors, t > 0, t < 1 else { return nil }
        let (p0, c1, c2, p3) = controls(segment)
        func mix(_ a: LassoPoint, _ b: LassoPoint) -> LassoPoint { LassoPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        let a = mix(p0, c1), b = mix(c1, c2), c = mix(c2, p3)
        let d = mix(a, b), e = mix(b, c)
        let middle = mix(d, e)
        let next = (segment + 1) % anchors.count
        let straight = anchors[segment].outHandle == nil && anchors[next].inHandle == nil
        if !straight {
            anchors[segment].outHandle = a
            anchors[next].inHandle = c
        }
        var anchor = BezierAnchor(point: middle, inHandle: straight ? nil : d, outHandle: straight ? nil : e, smooth: !straight)
        let left = anchors[segment], right = anchors[next]
        if left.width != nil || right.width != nil {
            anchor.width = (left.width ?? 1) + ((right.width ?? 1) - (left.width ?? 1)) * t
        }
        if left.pressure != nil || right.pressure != nil {
            anchor.pressure = (left.pressure ?? 1) + ((right.pressure ?? 1) - (left.pressure ?? 1)) * t
        }
        let index = segment + 1
        anchors.insert(anchor, at: index)
        // A handle left on top of its anchor is no handle.
        for i in anchors.indices {
            let p = anchors[i].point
            if let h = anchors[i].inHandle, hypot(h.x - p.x, h.y - p.y) < 0.001 { anchors[i].inHandle = nil }
            if let h = anchors[i].outHandle, hypot(h.x - p.x, h.y - p.y) < 0.001 { anchors[i].outHandle = nil }
        }
        return index
    }

    mutating func removeAnchor(_ index: Int) {
        guard anchors.indices.contains(index) else { return }
        anchors.remove(at: index)
        if anchors.count < 3 { closed = false }
    }

    // MARK: Finding

    /// Handles first, then anchors, then the nearest place on a segment, within `tolerance`.
    func hit(_ p: LassoPoint, tolerance: Double) -> Hit? {
        func distance(_ a: LassoPoint) -> Double { hypot(a.x - p.x, a.y - p.y) }
        var best: (Hit, Double)?
        func consider(_ hit: Hit, _ d: Double) { if d <= tolerance, d < (best?.1 ?? .infinity) { best = (hit, d) } }
        for (i, a) in anchors.enumerated() {
            if let h = a.inHandle { consider(.handle(i, out: false), distance(h)) }
            if let h = a.outHandle { consider(.handle(i, out: true), distance(h)) }
        }
        if let best { return best.0 }
        for (i, a) in anchors.enumerated() { consider(.anchor(i), distance(a.point)) }
        if let best { return best.0 }
        let steps = 32
        for s in 0..<segmentCount {
            for k in 1..<steps {
                let t = Double(k) / Double(steps)
                consider(.segment(s, t: t), distance(point(on: s, at: t)))
            }
        }
        return best?.0
    }

    // MARK: Ink

    /// The path as a vector ink stroke: `radius` times each anchor's width, even where none is set.
    func stroke(radius: Double, rgba: [Double], id: UUID = UUID(), brushProfile: VectorBrushProfile? = nil) -> VectorInkStroke? {
        guard anchors.count >= 2 else { return nil }
        var ends = anchors
        if closed { ends.append(anchors[0]) }
        var handles: [Int: InkHandles] = [:]
        for s in 0..<segmentCount {
            let (_, c1, c2, _) = controls(s)
            handles[s] = InkHandles(x1: c1.x, y1: c1.y, x2: c2.x, y2: c2.y)
        }
        let samples = ends.map { anchor in
            VectorInkSample(x: anchor.point.x, y: anchor.point.y,
                            radius: radius * min(Self.widthLimit.upperBound, max(Self.widthLimit.lowerBound, anchor.width ?? 1)),
                            pressure: min(1, max(0, anchor.pressure ?? 1)))
        }
        var stroke = VectorInkStroke(samples: samples, rgba: rgba)
        stroke.id = id
        stroke.curveFit = true
        stroke.handles = handles
        stroke.brushProfile = brushProfile
        return stroke.valid ? stroke : nil
    }

    /// The anchors of a stroke made with the Pen, or of any short stroke. Long freehand strokes
    /// go through `simplified` first.
    init?(stroke: VectorInkStroke) {
        let samples = stroke.samples
        // Curves from the Pen, and short strokes such as ruler lines; freehand goes through `simplified`.
        guard samples.count >= 2, samples.count <= Self.maxAnchors + 1,
              (stroke.curveFit == true && stroke.handles != nil) || samples.count <= 12 else { return nil }
        let first = samples[0].point, last = samples[samples.count - 1].point
        let isClosed = samples.count >= 4 && hypot(first.x - last.x, first.y - last.y) < 0.001
        let count = isClosed ? samples.count - 1 : samples.count
        var anchors = (0..<count).map { BezierAnchor(point: samples[$0].point) }
        Self.keepWidths(&anchors, radii: samples.prefix(count).map(\.radius), pressures: samples.prefix(count).map(\.pressure),
                        base: Self.baseRadius(samples.map(\.radius)))
        for s in 0..<(samples.count - 1) {
            let c: InkCubic? = stroke.curveFit == true ? stroke.fittedCubic(at: s) : nil
            guard let c else { continue }
            let a = s, b = (s + 1) % count
            if hypot(c.c1.x - samples[s].x, c.c1.y - samples[s].y) > 0.001 { anchors[a].outHandle = c.c1 }
            if hypot(c.c2.x - samples[s + 1].x, c.c2.y - samples[s + 1].y) > 0.001 { anchors[b].inHandle = c.c2 }
        }
        for i in anchors.indices {
            guard let h1 = anchors[i].inHandle, let h2 = anchors[i].outHandle else { continue }
            let p = anchors[i].point
            let ax = p.x - h1.x, ay = p.y - h1.y, bx = h2.x - p.x, by = h2.y - p.y
            let da = hypot(ax, ay), db = hypot(bx, by)
            anchors[i].smooth = da > 0 && db > 0 && abs(ax * by - ay * bx) / (da * db) < 0.02 && ax * bx + ay * by > 0
        }
        self.anchors = anchors
        self.closed = isClosed
    }

    /// The mean radius of a stroke: the curve's width that anchor widths are measured against.
    static func baseRadius(_ radii: [Double]) -> Double {
        radii.isEmpty ? 1 : radii.reduce(0, +) / Double(radii.count)
    }

    /// Widths and pressures kept from the samples a curve was made from, where they vary.
    private static func keepWidths(_ anchors: inout [BezierAnchor], radii: [Double], pressures: [Double], base: Double) {
        guard radii.count == anchors.count, pressures.count == anchors.count, !radii.isEmpty else { return }
        if base > 0, radii.contains(where: { abs($0 / base - 1) > 0.02 }) {
            for i in anchors.indices { anchors[i].width = min(widthLimit.upperBound, max(widthLimit.lowerBound, radii[i] / base)) }
        }
        if pressures.contains(where: { abs($0 - 1) > 0.001 }) {
            for i in anchors.indices { anchors[i].pressure = pressures[i] }
        }
    }

    init(anchors: [BezierAnchor] = [], closed: Bool = false) {
        self.anchors = anchors
        self.closed = closed
    }

    /// A long freehand stroke turned into a few anchors: points that matter are kept (within
    /// `tolerance` of the stroke), gentle turns become smooth anchors, sharp ones corners.
    static func simplified(_ stroke: VectorInkStroke, tolerance: Double) -> BezierPath? {
        var points: [LassoPoint] = [], radii: [Double] = [], pressures: [Double] = []
        for sample in stroke.renderedSamples {
            let p = sample.point
            guard points.last.map({ hypot($0.x - p.x, $0.y - p.y) > 0.01 }) ?? true else { continue }
            points.append(p); radii.append(sample.radius); pressures.append(sample.pressure)
        }
        guard points.count >= 2 else { return nil }
        let first = points[0], last = points[points.count - 1]
        let closed = points.count >= 8 && hypot(first.x - last.x, first.y - last.y) <= max(tolerance * 2, 2)
        var keep = Set([0, points.count - 1])
        let widthTolerance = max(0.2, baseRadius(radii) * 0.12)
        func reduce(_ a: Int, _ b: Int) {
            guard b > a + 1 else { return }
            let pa = points[a], pb = points[b]
            let dx = pb.x - pa.x, dy = pb.y - pa.y, length = hypot(dx, dy)
            var worst = -1.0, index = a
            // Where the width swells or thins away from a straight blend, a point is kept too.
            var worstWidth = -1.0, widthIndex = a
            for i in (a + 1)..<b {
                let p = points[i]
                let d = length < 0.000001 ? hypot(p.x - pa.x, p.y - pa.y) : abs((p.x - pa.x) * dy - (p.y - pa.y) * dx) / length
                if d > worst { worst = d; index = i }
                let blend = radii[a] + (radii[b] - radii[a]) * Double(i - a) / Double(b - a)
                let w = abs(radii[i] - blend)
                if w > worstWidth { worstWidth = w; widthIndex = i }
            }
            if worst > tolerance { keep.insert(index); reduce(a, index); reduce(index, b) }
            else if worstWidth > widthTolerance { keep.insert(widthIndex); reduce(a, widthIndex); reduce(widthIndex, b) }
        }
        reduce(0, points.count - 1)
        var indices = keep.sorted()
        if closed, indices.count > 3 { indices.removeLast() }
        let kept = indices.map { points[$0] }
        guard kept.count >= 2, kept.count <= maxAnchors else { return nil }
        var path = BezierPath(anchors: kept.map { BezierAnchor(point: $0) }, closed: closed && kept.count >= 3)
        // Widths are measured against the whole stroke's mean radius, as the Pen reads it.
        keepWidths(&path.anchors, radii: indices.map { radii[$0] }, pressures: indices.map { pressures[$0] },
                   base: baseRadius(stroke.samples.map(\.radius)))
        for i in path.anchors.indices {
            let hasPrevious = i > 0 || path.closed, hasNext = i < kept.count - 1 || path.closed
            guard hasPrevious, hasNext else { continue }
            let p = kept[i], a = kept[(i - 1 + kept.count) % kept.count], b = kept[(i + 1) % kept.count]
            let ax = p.x - a.x, ay = p.y - a.y, bx = b.x - p.x, by = b.y - p.y
            let da = hypot(ax, ay), db = hypot(bx, by)
            guard da > 0, db > 0 else { continue }
            let turn = acos(max(-1, min(1, (ax * bx + ay * by) / (da * db))))
            if turn < .pi / 3 { path.toggleSmooth(i) }
        }
        return path
    }
}

/// A grid to draw on (E9): squares, triangles, or rings and spokes around an origin. Points
/// snap to its crossings.
struct PrecisionGrid: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case square = "Square", triangle = "Triangle", polar = "Polar"
        var id: String { rawValue }
    }
    var kind = Kind.square
    /// Distance between lines, or between rings, in page points.
    var spacing = 14.17
    var origin = LassoPoint(x: 0, y: 0)
    /// Rotation of the grid, in radians.
    var angle = 0.0
    /// Spokes of a polar grid.
    var divisions = 12

    var valid: Bool { spacing.isFinite && spacing >= 2 && spacing <= 2000 && origin.finite && angle.isFinite && (2...72).contains(divisions) }

    private func local(_ p: LassoPoint) -> LassoPoint {
        let dx = p.x - origin.x, dy = p.y - origin.y, c = cos(-angle), s = sin(-angle)
        return LassoPoint(x: dx * c - dy * s, y: dx * s + dy * c)
    }
    private func page(_ p: LassoPoint) -> LassoPoint {
        let c = cos(angle), s = sin(angle)
        return LassoPoint(x: origin.x + p.x * c - p.y * s, y: origin.y + p.x * s + p.y * c)
    }

    /// The grid crossing nearest a point.
    func snap(_ p: LassoPoint) -> LassoPoint {
        guard valid, p.finite else { return p }
        let q = local(p)
        switch kind {
        case .square:
            return page(LassoPoint(x: (q.x / spacing).rounded() * spacing, y: (q.y / spacing).rounded() * spacing))
        case .triangle:
            // Lattice of a = (s, 0) and b = (s/2, s·√3/2).
            let h = spacing * 3.0.squareRoot() / 2
            let j = q.y / h, i = q.x / spacing - j / 2
            var best = q, distance = Double.infinity
            for ii in [floor(i), ceil(i)] { for jj in [floor(j), ceil(j)] {
                let c = LassoPoint(x: (ii + jj / 2) * spacing, y: jj * h)
                let d = hypot(c.x - q.x, c.y - q.y)
                if d < distance { distance = d; best = c }
            } }
            return page(best)
        case .polar:
            let r = (hypot(q.x, q.y) / spacing).rounded() * spacing
            guard r > 0 else { return origin }
            let step = 2 * Double.pi / Double(divisions)
            let theta = (atan2(q.y, q.x) / step).rounded() * step
            return page(LassoPoint(x: r * cos(theta), y: r * sin(theta)))
        }
    }

    /// A stroke drawn on the grid: a straight line between the crossings nearest its ends, or
    /// on a polar grid an arc along a ring when both ends land on the same ring and the stroke bows.
    func path(for input: [LassoPoint]) -> [LassoPoint] {
        guard let first = input.first, let last = input.last else { return [] }
        let a = snap(first), b = snap(last)
        if kind == .polar, input.count > 2 {
            let qa = local(a), qb = local(b)
            let ra = hypot(qa.x, qa.y), rb = hypot(qb.x, qb.y)
            let chord = hypot(b.x - a.x, b.y - a.y)
            let middle = input[input.count / 2]
            let bow = chord < 0.001 ? hypot(middle.x - a.x, middle.y - a.y)
                : abs((middle.x - a.x) * (b.y - a.y) - (middle.y - a.y) * (b.x - a.x)) / chord
            if ra > 0, abs(ra - rb) < 0.001, bow > max(spacing / 2, chord * 0.15) {
                let qm = local(middle)
                let start = atan2(qa.y, qa.x), mid = atan2(qm.y, qm.x)
                var end = atan2(qb.y, qb.x)
                // Go the way the stroke went: through the middle of the input.
                func ahead(_ x: Double) -> Double { var v = x - start; while v < 0 { v += 2 * .pi }; return v }
                var sweep = ahead(end)
                if chord < 0.001 { sweep = 2 * .pi }
                let throughMiddle = ahead(mid) <= sweep
                if !throughMiddle { sweep -= 2 * .pi }
                end = start + sweep
                let steps = max(8, Int(abs(sweep) / (2 * .pi) * 96))
                return (0...steps).map { k in
                    let t = start + (end - start) * Double(k) / Double(steps)
                    return page(LassoPoint(x: ra * cos(t), y: ra * sin(t)))
                }
            }
        }
        return [a, b]
    }

    /// Lines to draw the grid over a page.
    func lines(width: Double, height: Double) -> [[LassoPoint]] {
        guard valid else { return [] }
        let corners = [LassoPoint(x: 0, y: 0), LassoPoint(x: width, y: 0), LassoPoint(x: 0, y: height), LassoPoint(x: width, y: height)].map(local)
        let reach = corners.map { hypot($0.x, $0.y) }.max() ?? 0
        var out: [[LassoPoint]] = []
        switch kind {
        case .square, .triangle:
            let directions = kind == .square ? [0.0, Double.pi / 2] : [0.0, Double.pi / 3, 2 * Double.pi / 3]
            let gap = kind == .square ? spacing : spacing * 3.0.squareRoot() / 2
            let count = min(400, Int(reach / gap) + 1)
            for heading in directions {
                let dx = cos(heading), dy = sin(heading)
                for k in -count...count {
                    let offset = Double(k) * gap
                    let cx = -dy * offset, cy = dx * offset
                    out.append([page(LassoPoint(x: cx - dx * reach, y: cy - dy * reach)), page(LassoPoint(x: cx + dx * reach, y: cy + dy * reach))])
                }
            }
        case .polar:
            let rings = min(200, Int(reach / spacing))
            if rings >= 1 {
                for ring in 1...rings {
                    let r = Double(ring) * spacing
                    out.append((0...96).map { k in
                        let t = Double(k) / 96 * 2 * .pi
                        return page(LassoPoint(x: r * cos(t), y: r * sin(t)))
                    })
                }
            }
            for spoke in 0..<divisions {
                let t = Double(spoke) / Double(divisions) * 2 * .pi
                out.append([origin, page(LassoPoint(x: reach * cos(t), y: reach * sin(t)))])
            }
        }
        return out
    }
}

/// Finding and replacing one vector stroke on a page, to edit it as a curve (E9). Only strokes
/// on visible, untransformed layers that are not linked components can be edited.
extension DomainPage {
    private static func editable(_ layer: DomainLayer) -> Bool {
        layer.kind == .vectorInk && layer.visible && layer.transform == nil && layer.assetID == nil
    }

    /// The stroke drawn nearest a point, within `tolerance` of its edge, and its layer.
    func vectorStroke(near p: LassoPoint, tolerance: Double) -> (layer: UUID, stroke: VectorInkStroke)? {
        var best: (UUID, VectorInkStroke, Double)?
        func visit(_ layers: [DomainLayer]) {
            for layer in layers {
                if layer.visible { visit(layer.children) }
                guard Self.editable(layer), let ink = try? VectorInkArtwork.decode(layer.payload) else { continue }
                for stroke in ink.strokes {
                    let reach = tolerance + (stroke.samples.map(\.radius).max() ?? 0)
                    if let bounds = stroke.spatialBounds,
                       p.x < bounds.minX - tolerance || p.x > bounds.maxX + tolerance || p.y < bounds.minY - tolerance || p.y > bounds.maxY + tolerance { continue }
                    let points = stroke.renderedSamples.map(\.point)
                    var nearest = points.first.map { hypot($0.x - p.x, $0.y - p.y) } ?? .infinity
                    for (a, b) in zip(points, points.dropFirst()) {
                        let dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
                        let t = length > 0 ? max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length)) : 0
                        nearest = min(nearest, hypot(a.x + dx * t - p.x, a.y + dy * t - p.y))
                    }
                    if nearest <= reach, nearest < (best?.2 ?? .infinity) { best = (layer.id, stroke, nearest) }
                }
            }
        }
        visit(layers)
        return best.map { (layer: $0.0, stroke: $0.1) }
    }

    /// Puts an edited stroke back in place of the one with its identity, in the same layer.
    mutating func replaceVectorStroke(_ stroke: VectorInkStroke, in layerID: UUID) throws {
        guard stroke.valid else { throw DomainError.invalid }
        var found = false
        func update(_ layers: [DomainLayer]) throws -> [DomainLayer] {
            try layers.map { layer in
                var l = layer
                l.children = try update(layer.children)
                guard layer.id == layerID, Self.editable(layer) else { return l }
                var ink = try VectorInkArtwork.decode(layer.payload)
                guard let index = ink.strokes.firstIndex(where: { $0.id == stroke.id }) else { return l }
                var replacement = stroke
                // A new shape for old writing: it keeps the day it was written.
                replacement.written = stroke.written ?? ink.strokes[index].written
                ink.strokes[index] = replacement
                l.payload = try JSONEncoder().encode(ink)
                found = true
                return l
            }
        }
        let updated = try update(layers)
        guard found else { throw DomainError.missing }
        layers = updated
    }

    /// The page without one stroke, to show while that stroke is being edited.
    func removingVectorStroke(_ strokeID: UUID, in layerID: UUID) -> DomainPage {
        var copy = self
        func update(_ layers: [DomainLayer]) -> [DomainLayer] {
            layers.map { layer in
                var l = layer
                l.children = update(layer.children)
                guard layer.id == layerID, var ink = try? VectorInkArtwork.decode(layer.payload) else { return l }
                ink.strokes.removeAll { $0.id == strokeID }
                l.payload = try? JSONEncoder().encode(ink)
                return l
            }
        }
        copy.layers = update(layers)
        return copy
    }
}

/// Paper drawn from a precision grid (E10): triangle and polar paper as lines in page points,
/// so they show on the page and in prints and exports. Other paper styles draw themselves.
enum GridPaper {
    static let styles = ["Triangle", "Polar"]
    static let polarSpokes = 12

    static func lines(style: String?, spacing: Double, width: Double, height: Double) -> [[LassoPoint]] {
        let grid: PrecisionGrid
        switch style {
        case "Triangle":
            grid = PrecisionGrid(kind: .triangle, spacing: spacing, origin: LassoPoint(x: 0, y: 0))
        case "Polar":
            grid = PrecisionGrid(kind: .polar, spacing: spacing, origin: LassoPoint(x: width / 2, y: height / 2),
                                 divisions: polarSpokes)
        default:
            return []
        }
        return grid.lines(width: width, height: height)
    }

    /// The paper style for a precision grid kind.
    static func style(for kind: PrecisionGrid.Kind) -> String {
        switch kind {
        case .square: return "Grid"
        case .triangle: return "Triangle"
        case .polar: return "Polar"
        }
    }
}
