import Foundation

// The Lightbox's letters: each is the strokes a broad-edged pen makes, so the model on the screen
// is exactly as wide as the pen that traces it, and the order and direction of the strokes are
// part of the letter. Lengths are in nib widths; y goes up from the baseline.

/// One stroke, from putting the pen down to lifting it: the path of the middle of the nib.
struct NibStroke: Equatable {
    /// How thick the nib's edge writes, as a part of its width: 0.3 mm for a 1.5 mm pen.
    static let nibThickness = 0.2
    /// The width of a line drawn with one corner of the nib.
    static let cornerWidth = 0.24

    var points: [LassoPoint]
    /// The nib's edge above the writing line, in degrees.
    var angle = PenFeel.blackletterAngle
    /// Drawn with a corner of the nib, for fine lines the flat edge can't make.
    var corner = false

    /// Polygons whose non-zero union is the stroke's ink, all wound the same way, in nib widths
    /// with y down from the baseline as the screen has it.
    func polygons(_ visit: ([LassoPoint]) -> Void) {
        let width = corner ? Self.cornerWidth : 1
        let nib = VectorNib(angle: -angle * .pi / 180, followsAzimuth: false,
                            thickness: corner ? 1 : Self.nibThickness, sweepVersion: 1)
        nib.polygons(points.map { VectorInkSample(x: $0.x, y: -$0.y, radius: width / 2) }, visit)
    }

    func moved(x: Double = 0, y: Double = 0) -> NibStroke {
        var copy = self
        copy.points = points.map { LassoPoint(x: $0.x + x, y: $0.y + y) }
        return copy
    }

    /// The parts of the path whose ink is wide enough to carry a white line showing the way,
    /// without cutting the hairlines made along the nib's edge.
    var wideRuns: [[LassoPoint]] {
        guard !corner else { return [] }
        var runs: [[LassoPoint]] = [], open = false
        for (a, b) in zip(points, points.dropFirst()) {
            let wide = abs(sin(atan2(b.y - a.y, b.x - a.x) - angle * .pi / 180)) >= 0.35
            if wide, open { runs[runs.count - 1].append(b) } else if wide { runs.append([a, b]) }
            open = wide
        }
        return runs
    }

    /// How far a point is from the path of the middle of the nib.
    func distance(to p: LassoPoint) -> Double {
        zip(points, points.dropFirst()).map { a, b in
            let dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
            let t = length > 0 ? max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length)) : 0
            return hypot(p.x - a.x - dx * t, p.y - a.y - dy * t)
        }.min() ?? .infinity
    }

    /// Where the arrow's head goes and the direction it points, in degrees with y up: the end of
    /// the stroke, looking back far enough to skip a small turn at the end.
    var arrow: (tip: LassoPoint, degrees: Double)? {
        guard let tip = points.last,
              let from = points.dropLast().last(where: { hypot(tip.x - $0.x, tip.y - $0.y) > 0.3 }) ?? points.first,
              from != tip else { return nil }
        return (tip, atan2(tip.y - from.y, tip.x - from.x) * 180 / .pi)
    }
}

struct LetterBounds: Equatable {
    var minX: Double, minY: Double, maxX: Double, maxY: Double
}

struct BroadLetter: Equatable {
    /// The character, or what a drill is called.
    var name: String
    var strokes: [NibStroke]
    /// From this letter's origin to the next letter's.
    var advance: Double

    /// The ink's extent in nib widths, y up from the baseline.
    var bounds: LetterBounds {
        var box = LetterBounds(minX: .infinity, minY: .infinity, maxX: -.infinity, maxY: -.infinity)
        for stroke in strokes {
            stroke.polygons { polygon in
                for p in polygon {
                    box.minX = min(box.minX, p.x); box.maxX = max(box.maxX, p.x)
                    box.minY = min(box.minY, -p.y); box.maxY = max(box.maxY, -p.y)
                }
            }
        }
        return box
    }

    /// Where each stroke's number goes: near its start, off the ink, clear of the other numbers and
    /// nearer to its own stroke than to any other. Strokes that start at the same point get their
    /// numbers further along.
    var numberSpots: [LassoPoint] {
        let ink = inkPolygons
        var spots: [LassoPoint] = []
        for (i, stroke) in strokes.enumerated() {
            let others = strokes.indices.filter { $0 != i }.map { strokes[$0] }
            let open = Self.numberCandidates(stroke).filter { spot in
                spots.allSatisfy { hypot($0.x - spot.x, $0.y - spot.y) >= Self.numberSize }
            }
            let clear = open.filter { spot in !ink.contains { Self.contains($0, spot) } }
            let own = clear.first { spot in
                let near = stroke.distance(to: spot)
                return others.allSatisfy { $0.distance(to: spot) - near >= 0.25 }
            }
            spots.append(own ?? clear.first ?? open.first ?? stroke.points.first ?? LassoPoint(x: 0, y: 0))
        }
        return spots
    }

    /// The same for a figure with room around it: the whole number off the ink wherever a place
    /// beside the stroke allows, and as far from it as possible where none does.
    var clearNumberSpots: [LassoPoint] {
        let ink = inkPolygons
        var spots: [LassoPoint] = []
        for (i, stroke) in strokes.enumerated() {
            let others = strokes.indices.filter { $0 != i }.map { strokes[$0] }
            let open = Self.numberCandidates(stroke).filter { spot in
                spots.allSatisfy { hypot($0.x - spot.x, $0.y - spot.y) >= Self.numberSize }
            }.map { (spot: $0, room: Self.distance(from: $0, to: ink)) }
            let own = open.filter { place in
                let near = stroke.distance(to: place.spot)
                return others.allSatisfy { $0.distance(to: place.spot) - near >= 0.25 }
            }
            let best = own.first { $0.room >= 0.45 } ?? own.first { $0.room >= 0.3 }
                ?? open.first { $0.room >= 0.3 } ?? open.max { $0.room < $1.room }
            spots.append(best?.spot ?? stroke.points.first ?? LassoPoint(x: 0, y: 0))
        }
        return spots
    }

    /// How far a point is from the letter's ink, in nib widths; 0 on it.
    func inkDistance(to p: LassoPoint) -> Double { Self.distance(from: p, to: inkPolygons) }

    /// The ink as polygons, with y up like the strokes.
    private var inkPolygons: [[LassoPoint]] {
        var ink: [[LassoPoint]] = []
        for stroke in strokes { stroke.polygons { ink.append($0.map { LassoPoint(x: $0.x, y: -$0.y) }) } }
        return ink
    }

    private static func distance(from p: LassoPoint, to ink: [[LassoPoint]]) -> Double {
        ink.map { polygon in
            contains(polygon, p) ? 0 : NibStroke(points: polygon + polygon.prefix(1)).distance(to: p)
        }.min() ?? .infinity
    }

    /// The room a number takes, in nib widths.
    static let numberSize = 1.0

    /// Places beside a stroke, best first: behind its start, then on either side along its path.
    private static func numberCandidates(_ stroke: NibStroke) -> [LassoPoint] {
        var result: [LassoPoint] = []
        for (i, (a, b)) in zip(stroke.points, stroke.points.dropFirst()).enumerated() {
            let length = hypot(b.x - a.x, b.y - a.y)
            guard length > 0 else { continue }
            let dx = (b.x - a.x) / length, dy = (b.y - a.y) / length
            if i == 0 {
                for reach in [0.8, 1.1] { result.append(LassoPoint(x: a.x - dx * reach, y: a.y - dy * reach)) }
            }
            for along in stride(from: 0, through: length, by: 0.4) {
                for reach in [0.95, 1.25] {
                    for side in [-1.0, 1.0] {
                        result.append(LassoPoint(x: a.x + dx * along - dy * reach * side, y: a.y + dy * along + dx * reach * side))
                    }
                }
            }
        }
        return result
    }

    /// Whether a point is inside a convex polygon.
    private static func contains(_ polygon: [LassoPoint], _ p: LassoPoint) -> Bool {
        var sign = 0.0
        for (a, b) in zip(polygon, polygon.dropFirst() + polygon.prefix(1)) {
            let cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
            if cross == 0 { continue }
            if sign == 0 { sign = cross } else if (cross > 0) != (sign > 0) { return false }
        }
        return true
    }
}

/// Builds a stroke's path from straight runs and curves.
struct NibPath {
    private(set) var points: [LassoPoint]
    private static let curveSteps = 14

    init(_ x: Double, _ y: Double) { points = [LassoPoint(x: x, y: y)] }

    func line(_ x: Double, _ y: Double) -> NibPath {
        var copy = self
        copy.points.append(LassoPoint(x: x, y: y))
        return copy
    }

    /// A cubic curve with two control points.
    func curve(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x: Double, _ y: Double) -> NibPath {
        var copy = self
        guard let start = points.last else { return self }
        for step in 1...Self.curveSteps {
            let t = Double(step) / Double(Self.curveSteps), u = 1 - t
            let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
            copy.points.append(LassoPoint(x: a * start.x + b * x1 + c * x2 + d * x,
                                          y: a * start.y + b * y1 + c * y2 + d * y))
        }
        return copy
    }

    /// The head of a Textura downstroke: a diamond centered on the stem, then back along the
    /// nib's edge to the middle of it. `top` is where the ink begins.
    static func head(_ x: Double, top: Double) -> NibPath {
        NibPath(x - 0.32, top - 0.4).line(x + 0.32, top - 1.16).line(x, top - 1.43)
    }

    /// The foot: the same diamond turned half round, standing on `bottom`.
    func foot(_ x: Double, bottom: Double = 0) -> NibPath {
        line(x, bottom + 1.43).line(x - 0.32, bottom + 1.16).line(x + 0.32, bottom + 0.4)
    }

    var stroke: NibStroke { NibStroke(points: points) }
    /// The same path with a corner of the nib.
    var hairline: NibStroke { NibStroke(points: points, corner: true) }
}
