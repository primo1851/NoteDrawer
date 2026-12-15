import Foundation

enum PrecisionTool: String, CaseIterable, Hashable, Identifiable {
    case quickShape = "QuickShape"
    case ruler = "Ruler"
    case compass = "Compass"
    case protractor = "Protractor"
    case symmetry = "Symmetry"
    case perspective = "Perspective"
    case isometric = "Isometric"
    /// Draws on a square, triangle or polar grid (E9).
    case grid = "Grid"
    /// Places Bézier anchors and handles, or edits a stroke as a curve (E9).
    case pen = "Pen"

    var id: String { rawValue }

    func paths(for input: [LassoPoint], origin: LassoPoint, angle: Double, spacing: Double?,
               vanishingPoints: [LassoPoint], grid: PrecisionGrid? = nil) -> [[LassoPoint]] {
        guard let first = input.first, let last = input.last else { return [] }
        let step = spacing.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        func snap(_ value: Double) -> Double { step.map { (value / $0).rounded() * $0 } ?? value }
        func snapped(_ p: LassoPoint) -> LassoPoint { LassoPoint(x: snap(p.x), y: snap(p.y)) }

        switch self {
        case .quickShape:
            let raw = Self.quickShape(input)
            guard raw != input, step != nil else { return [raw] }
            if raw.count == 73, let bounds = VectorBounds(raw) {
                let low = snapped(LassoPoint(x: bounds.minX, y: bounds.minY))
                let high = snapped(LassoPoint(x: bounds.maxX, y: bounds.maxY))
                let rx = (high.x - low.x) / 2, ry = (high.y - low.y) / 2
                guard rx > 0, ry > 0 else { return [raw] }
                let center = LassoPoint(x: low.x + rx, y: low.y + ry)
                return [Self.ellipse(center: center, rx: rx, ry: ry)]
            }
            return [raw.map(snapped)]
        case .compass:
            let radius = snap(hypot(last.x - origin.x, last.y - origin.y))
            return radius > 0 ? [Self.ellipse(center: origin, rx: radius, ry: radius)] : []
        case .symmetry:
            let direction = LassoPoint(x: cos(angle), y: sin(angle))
            let mirror = input.map { point -> LassoPoint in
                let projected = Self.project(point, onto: direction, from: origin, snap: { $0 })
                return LassoPoint(x: 2 * projected.x - point.x, y: 2 * projected.y - point.y)
            }
            return [input, mirror]
        case .ruler:
            let direction = LassoPoint(x: cos(angle), y: sin(angle))
            return [[Self.project(first, onto: direction, from: origin, snap: snap),
                     Self.project(last, onto: direction, from: origin, snap: snap)]]
        case .protractor:
            let raw = atan2(last.y - origin.y, last.x - origin.x)
            let increment = 5 * Double.pi / 180
            let measured = step == nil ? raw : angle + ((raw - angle) / increment).rounded() * increment
            let direction = LassoPoint(x: cos(measured), y: sin(measured))
            return [[origin, Self.project(last, onto: direction, from: origin, snap: snap)]]
        case .perspective:
            let directions = vanishingPoints.map { atan2($0.y - first.y, $0.x - first.x) }
            return [Self.alignedLine(from: first, to: last, directions: directions, snap: snap)]
        case .grid:
            return [grid?.path(for: input) ?? input]
        case .pen:
            return [input]
        case .isometric:
            return [Self.alignedLine(from: first, to: last,
                                     directions: [angle + .pi / 6, angle + .pi / 2, angle + .pi * 5 / 6],
                                     snap: snap)]
        }
    }

    private static func alignedLine(from start: LassoPoint, to end: LassoPoint, directions: [Double],
                                    snap: (Double) -> Double) -> [LassoPoint] {
        let raw = atan2(end.y - start.y, end.x - start.x)
        guard let angle = directions.max(by: { abs(cos($0 - raw)) < abs(cos($1 - raw)) }) else { return [start, end] }
        return [start, project(end, onto: LassoPoint(x: cos(angle), y: sin(angle)), from: start, snap: snap)]
    }

    private static func project(_ point: LassoPoint, onto unit: LassoPoint, from origin: LassoPoint,
                                snap: (Double) -> Double) -> LassoPoint {
        let length = snap((point.x - origin.x) * unit.x + (point.y - origin.y) * unit.y)
        return LassoPoint(x: origin.x + unit.x * length, y: origin.y + unit.y * length)
    }

    private static func ellipse(center: LassoPoint, rx: Double, ry: Double) -> [LassoPoint] {
        (0...72).map {
            let angle = Double($0) * .pi / 36
            return LassoPoint(x: center.x + cos(angle) * rx, y: center.y + sin(angle) * ry)
        }
    }

    private static func quickShape(_ points: [LassoPoint]) -> [LassoPoint] {
        guard points.count >= 3, let start = points.first, let end = points.last, let bounds = VectorBounds(points)
        else { return points }
        let width = bounds.maxX - bounds.minX, height = bounds.maxY - bounds.minY
        let extent = max(width, height)
        guard extent >= 8 else { return points }
        if hypot(end.x - start.x, end.y - start.y) > 0.7 * extent,
           points.allSatisfy({ $0.distance(toSegmentFrom: start, to: end) <= max(2, extent * 0.045) }) {
            return [start, end]
        }
        guard min(width, height) >= 6, hypot(end.x - start.x, end.y - start.y) < 0.18 * extent else { return points }
        let center = LassoPoint(x: (bounds.minX + bounds.maxX) / 2, y: (bounds.minY + bounds.maxY) / 2)
        let cornerDistance = points.map {
            min(abs($0.x - bounds.minX), abs($0.x - bounds.maxX),
                abs($0.y - bounds.minY), abs($0.y - bounds.maxY))
        }
        if cornerDistance.filter({ $0 <= extent * 0.035 }).count >= Int(Double(points.count) * 0.86) {
            return [LassoPoint(x: bounds.minX, y: bounds.minY), LassoPoint(x: bounds.maxX, y: bounds.minY),
                    LassoPoint(x: bounds.maxX, y: bounds.maxY), LassoPoint(x: bounds.minX, y: bounds.maxY),
                    LassoPoint(x: bounds.minX, y: bounds.minY)]
        }
        let elliptical = points.filter { abs(hypot(($0.x - center.x) * 2 / width, ($0.y - center.y) * 2 / height) - 1) <= 0.18 }
        return elliptical.count >= Int(Double(points.count) * 0.86) ? ellipse(center: center, rx: width / 2, ry: height / 2) : points
    }
}

struct SpreadPageFrame {
    let x: Double
    let width: Double
    let height: Double

    func fragments(of stroke: VectorInkStroke) -> [VectorInkStroke] {
        let samples = stroke.renderedSamples
        guard let first = samples.first else { return [] }
        var runs: [[VectorInkSample]] = []
        var current: [VectorInkSample] = []

        func append(_ sample: VectorInkSample) {
            var local = sample
            local.x -= x
            if current.last != local { current.append(local) }
        }
        func flush() {
            guard !current.isEmpty else { return }
            runs.append(current)
            current = []
        }
        if samples.count == 1 {
            if contains(first) { append(first) }
        } else {
            for (a, b) in zip(samples, samples.dropFirst()) {
                guard let interval = clippingInterval(from: a, to: b) else { flush(); continue }
                if interval.lowerBound > 0 { flush() }
                append(a.interpolated(to: b, interval.lowerBound))
                append(a.interpolated(to: b, interval.upperBound))
                if interval.upperBound < 1 { flush() }
            }
        }
        flush()
        return runs.map { samples in
            var fragment = stroke
            fragment.id = UUID()
            fragment.spreadStrokeID = stroke.spreadStrokeID ?? stroke.id
            fragment.samples = samples
            fragment.handles = nil
            fragment.curveFit = false
            return fragment
        }
    }

    private func contains(_ point: VectorInkSample) -> Bool {
        (x...x + width).contains(point.x) && (0...height).contains(point.y)
    }

    private func clippingInterval(from a: VectorInkSample, to b: VectorInkSample) -> ClosedRange<Double>? {
        let dx = b.x - a.x, dy = b.y - a.y
        var lower = 0.0, upper = 1.0
        for (direction, distance) in [(-dx, a.x - x), (dx, x + width - a.x),
                                      (-dy, a.y), (dy, height - a.y)] {
            if direction == 0 {
                guard distance >= 0 else { return nil }
                continue
            }
            let t = distance / direction
            if direction < 0 { lower = max(lower, t) } else { upper = min(upper, t) }
            guard lower <= upper else { return nil }
        }
        return lower...upper
    }
}

extension DomainPage {
    func spreadStroke(at point: LassoPoint, tolerance: Double) -> UUID? {
        guard point.finite, tolerance.isFinite, tolerance >= 0 else { return nil }
        let center = LassoPoint(x: width / 2, y: height / 2)

        func hit(in layers: [DomainLayer], at point: LassoPoint, tolerance: Double) -> UUID? {
            for layer in layers.reversed() where layer.visible && layer.opacity > 0 {
                guard layer.maskPNG == nil, layer.vectorMask == nil, layer.clippedToBelow != true else { continue }
                let transform = layer.transform ?? LayerTransform()
                guard transform.scale > 0 else { continue }
                let angle = -transform.rotation * .pi / 180
                let dx = (point.x - center.x - transform.x) / transform.scale
                let dy = (point.y - center.y - transform.y) / transform.scale
                let local = LassoPoint(x: center.x + dx * cos(angle) - dy * sin(angle),
                                       y: center.y + dx * sin(angle) + dy * cos(angle))
                let reach = tolerance / transform.scale
                if layer.kind == .group {
                    if let id = hit(in: layer.children, at: local, tolerance: reach) { return id }
                } else if layer.kind == .vectorInk, layer.assetID == nil,
                          let ink = try? VectorInkArtwork.decode(layer.payload) {
                    for stroke in ink.strokes.reversed() {
                        guard let shared = stroke.spreadStrokeID, let bounds = stroke.spatialBounds,
                              local.x >= bounds.minX - reach, local.x <= bounds.maxX + reach,
                              local.y >= bounds.minY - reach, local.y <= bounds.maxY + reach else { continue }
                        let samples = stroke.renderedSamples
                        if samples.contains(where: {
                            hypot(local.x - $0.x, local.y - $0.y) <= $0.radius + reach
                        }) || zip(samples, samples.dropFirst()).contains(where: { start, end in
                            local.distance(toSegmentFrom: start.point, to: end.point) <= min(start.radius, end.radius) + reach
                        }) { return shared }
                    }
                }
            }
            return nil
        }
        return hit(in: layers, at: point, tolerance: tolerance)
    }

    mutating func removeSpreadStroke(_ shared: UUID) throws {
        func removing(from layers: [DomainLayer]) throws -> [DomainLayer] {
            try layers.map { layer in
                var updated = layer
                if layer.kind == .group {
                    updated.children = try removing(from: layer.children)
                } else if layer.kind == .vectorInk, layer.assetID == nil,
                          let data = layer.payload, var artwork = try? VectorInkArtwork.decode(data) {
                    let count = artwork.strokes.count
                    artwork.strokes.removeAll { $0.spreadStrokeID == shared }
                    if artwork.strokes.count != count { updated.payload = try JSONEncoder().encode(artwork) }
                }
                return updated
            }
        }
        layers = try removing(from: layers)
    }

    mutating func appendGuidedInk(_ strokes: [VectorInkStroke], layerName: String) throws -> UUID {
        guard !strokes.isEmpty, strokes.allSatisfy(\.valid) else { throw DomainError.invalid }
        let index = layers.last.flatMap { layer in
            layer.name == layerName && layer.kind == .vectorInk && layer.visible &&
            layer.assetID == nil && LayerTree.neutral(layer) ? layers.indices.last : nil
        }
        var layer = index.map { layers[$0] } ?? .vectorInk()
        layer.name = layerName
        var ink = try VectorInkArtwork.decode(layer.payload)
        let existing = Set(ink.strokes.map(\.id))
        let incoming = Set(strokes.map(\.id))
        guard incoming.count == strokes.count, existing.isDisjoint(with: incoming) else { throw DomainError.invalid }
        ink.strokes += strokes
        layer.payload = try JSONEncoder().encode(ink)
        if let index { layers[index] = layer } else { layers.append(layer) }
        return layer.id
    }
}
