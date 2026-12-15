import Foundation

// Sacred geometry (E11): figures for the Pen and Grid tools, drawn as editable curves. Regular
// and star polygons, the vesica piscis, the seed and flower of life, the planetary squares with a
// sigil traced from a word, and a letter wheel to trace sigils on.

enum SacredFigure: String, CaseIterable, Identifiable, Codable {
    case polygon = "Polygon", star = "Star", vesica = "Vesica piscis", seed = "Seed of life",
         flower = "Flower of life", square = "Planetary square", wheel = "Letter wheel"
    var id: String { rawValue }
    var tracesWord: Bool { self == .square || self == .wheel }
}

/// The traditional magic squares of the seven planets, Saturn (3 by 3) to the Moon (9 by 9).
enum PlanetarySquare: Int, CaseIterable, Identifiable, Codable {
    case saturn = 3, jupiter, mars, sun, venus, mercury, moon
    var id: Int { rawValue }
    var order: Int { rawValue }
    var name: String {
        switch self {
        case .saturn: return "Saturn"
        case .jupiter: return "Jupiter"
        case .mars: return "Mars"
        case .sun: return "Sun"
        case .venus: return "Venus"
        case .mercury: return "Mercury"
        case .moon: return "Moon"
        }
    }
    /// What every row, column and diagonal adds up to.
    var magicSum: Int { order * (order * order + 1) / 2 }

    private var flat: String {
        switch self {
        case .saturn: return "4 9 2 3 5 7 8 1 6"
        case .jupiter: return "4 14 15 1 9 7 6 12 5 11 10 8 16 2 3 13"
        case .mars: return "11 24 7 20 3 4 12 25 8 16 17 5 13 21 9 10 18 1 14 22 23 6 19 2 15"
        case .sun: return "6 32 3 34 35 1 7 11 27 28 8 30 19 14 16 15 23 24 18 20 22 21 17 13 25 29 10 9 26 12 36 5 33 4 2 31"
        case .venus: return "22 47 16 41 10 35 4 5 23 48 17 42 11 29 30 6 24 49 18 36 12 13 31 7 25 43 19 37 38 14 32 1 26 44 20 21 39 8 33 2 27 45 46 15 40 9 34 3 28"
        case .mercury: return "8 58 59 5 4 62 63 1 49 15 14 52 53 11 10 56 41 23 22 44 45 19 18 48 32 34 35 29 28 38 39 25 40 26 27 37 36 30 31 33 17 47 46 20 21 43 42 24 9 55 54 12 13 51 50 16 64 2 3 61 60 6 7 57"
        case .moon: return "37 78 29 70 21 62 13 54 5 6 38 79 30 71 22 63 14 46 47 7 39 80 31 72 23 55 15 16 48 8 40 81 32 64 24 56 57 17 49 9 41 73 33 65 25 26 58 18 50 1 42 74 34 66 67 27 59 10 51 2 43 75 35 36 68 19 60 11 52 3 44 76 77 28 69 20 61 12 53 4 45"
        }
    }

    /// Rows of numbers, top to bottom.
    var numbers: [[Int]] {
        let all = flat.split(separator: " ").compactMap { Int($0) }
        return stride(from: 0, to: all.count, by: order).map { Array(all[$0..<min(all.count, $0 + order)]) }
    }

    /// Where a number sits in the square.
    func cell(of number: Int) -> (row: Int, column: Int)? {
        for (r, row) in numbers.enumerated() {
            if let c = row.firstIndex(of: number) { return (r, c) }
        }
        return nil
    }
}

/// Text a figure needs (numbers in a square, letters on a wheel), centred on a page point.
struct SacredLabel: Equatable {
    var text: String
    var center: LassoPoint
    /// Font size, in page points.
    var size: Double
}

struct SacredDrawing: Equatable {
    var paths: [BezierPath] = []
    var labels: [SacredLabel] = []
}

struct SacredOptions: Equatable {
    var figure = SacredFigure.polygon
    /// Sides of a polygon, or points of a star.
    var sides = 6
    /// How many points a star's lines skip: 2 makes {5/2}, the pentagram.
    var step = 2
    var planet = PlanetarySquare.saturn
    var word = ""
    /// Draw the square with its numbers, or the wheel with its letters, beneath the sigil.
    var showGuide = true
    /// Draw the circle a polygon or star is inscribed in.
    var circled = false

    static let sideRange = 3...24
    static let maxWordLength = 40

    /// Steps that make a star of this many points: from 2 to under half the points.
    static func steps(for points: Int) -> [Int] { points < 5 ? [] : Array(2...((points - 1) / 2)) }
}

enum SacredGeometry {
    /// Handle length of a quarter circle drawn as one cubic.
    static let kappa = 0.552_284_749_8
    static let wheelRings = ["ABCDEF", "GHIJKLMNO", "PQRSTUVWXYZ"]

    static func point(_ c: LassoPoint, _ r: Double, _ angle: Double) -> LassoPoint {
        LassoPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle))
    }

    static func circle(_ c: LassoPoint, _ r: Double) -> BezierPath {
        let anchors = (0..<4).map { i -> BezierAnchor in
            let a = Double(i) * .pi / 2
            let p = point(c, r, a)
            let tx = -sin(a) * kappa * r, ty = cos(a) * kappa * r
            return BezierAnchor(point: p, inHandle: LassoPoint(x: p.x - tx, y: p.y - ty),
                                outHandle: LassoPoint(x: p.x + tx, y: p.y + ty), smooth: true)
        }
        return BezierPath(anchors: anchors, closed: true)
    }

    static func line(_ a: LassoPoint, _ b: LassoPoint) -> BezierPath {
        BezierPath(anchors: [BezierAnchor(point: a), BezierAnchor(point: b)], closed: false)
    }

    /// Corners of a regular polygon, the first at the top.
    static func corners(_ c: LassoPoint, _ r: Double, _ n: Int) -> [LassoPoint] {
        (0..<n).map { point(c, r, -.pi / 2 + 2 * .pi * Double($0) / Double(n)) }
    }

    static func polygon(_ c: LassoPoint, _ r: Double, sides: Int) -> BezierPath {
        BezierPath(anchors: corners(c, r, max(3, sides)).map { BezierAnchor(point: $0) }, closed: true)
    }

    /// The star polygon {points/step}: one line through every step-th corner, or several
    /// polygons when they share a factor, as {6/2} is two triangles.
    static func star(_ c: LassoPoint, _ r: Double, points: Int, step: Int) -> [BezierPath] {
        guard points >= 5, step >= 2, step * 2 < points else { return [polygon(c, r, sides: points)] }
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let shared = gcd(points, step), corners = corners(c, r, points)
        return (0..<shared).map { start in
            BezierPath(anchors: (0..<(points / shared)).map { BezierAnchor(point: corners[(start + $0 * step) % points]) }, closed: true)
        }
    }

    /// Circle centres of the flower of life within `rings` of the middle, on a hexagonal lattice.
    static func lattice(_ c: LassoPoint, _ r: Double, rings: Int) -> [LassoPoint] {
        var out: [LassoPoint] = []
        for q in -rings...rings {
            for s in -rings...rings {
                let t = -q - s
                guard abs(t) <= rings else { continue }
                out.append(LassoPoint(x: c.x + r * (Double(q) + Double(s) / 2), y: c.y + r * Double(s) * sqrt(3) / 2))
            }
        }
        return out.sorted { hypot($0.x - c.x, $0.y - c.y) < hypot($1.x - c.x, $1.y - c.y) }
    }

    /// A letter's number for a square of `cells` cells: A is 1 to Z 26, and a number larger
    /// than the square is reduced by adding its digits until it fits.
    static func number(_ letter: Character, cells: Int) -> Int? {
        let folded = String(letter).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).uppercased()
        guard folded.count == 1, let scalar = folded.unicodeScalars.first, (65...90).contains(Int(scalar.value)) else { return nil }
        var n = Int(scalar.value) - 64
        while n > cells && n >= 10 { n = String(n).compactMap(\.wholeNumberValue).reduce(0, +) }
        return n <= cells ? n : nil
    }

    /// The sigil through points: a line from each to the next, a small circle where it starts
    /// and a bar across where it ends. Repeated neighbours are drawn once.
    static func sigil(through points: [LassoPoint], mark: Double) -> [BezierPath] {
        var route: [LassoPoint] = []
        for p in points where route.last.map({ hypot($0.x - p.x, $0.y - p.y) > 1e-6 }) ?? true { route.append(p) }
        guard let first = route.first else { return [] }
        var out = [circle(first, mark)]
        guard route.count >= 2 else { return out }
        out.append(BezierPath(anchors: route.prefix(BezierPath.maxAnchors).map { BezierAnchor(point: $0) }, closed: false))
        let a = route[route.count - 2], b = route[route.count - 1]
        let length = hypot(b.x - a.x, b.y - a.y)
        let nx = -(b.y - a.y) / length * mark * 1.6, ny = (b.x - a.x) / length * mark * 1.6
        out.append(line(LassoPoint(x: b.x - nx, y: b.y - ny), LassoPoint(x: b.x + nx, y: b.y + ny)))
        return out
    }

    /// Where a letter sits on the letter wheel of this radius.
    static func wheelPoint(_ letter: Character, _ c: LassoPoint, _ r: Double) -> LassoPoint? {
        let folded = String(letter).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).uppercased()
        for (ring, letters) in wheelRings.enumerated() {
            guard let i = letters.firstIndex(where: { String($0) == folded }) else { continue }
            let k = letters.distance(from: letters.startIndex, to: i)
            return point(c, r * wheelRadius(ring), -.pi / 2 + 2 * .pi * Double(k) / Double(letters.count))
        }
        return nil
    }

    private static func wheelRadius(_ ring: Int) -> Double { [0.27, 0.56, 0.85][ring] }

    /// The figure centred at `c`, fitting within `radius` of it.
    static func drawing(_ options: SacredOptions, center c: LassoPoint, radius R: Double) -> SacredDrawing {
        var d = SacredDrawing()
        let sides = min(SacredOptions.sideRange.upperBound, max(SacredOptions.sideRange.lowerBound, options.sides))
        let word = String(options.word.prefix(SacredOptions.maxWordLength))
        switch options.figure {
        case .polygon:
            d.paths = [polygon(c, R, sides: sides)]
            if options.circled { d.paths.append(circle(c, R)) }
        case .star:
            d.paths = star(c, R, points: max(5, sides), step: options.step)
            if options.circled { d.paths.append(circle(c, R)) }
        case .vesica:
            let r = R * 2 / 3
            d.paths = [circle(LassoPoint(x: c.x - r / 2, y: c.y), r), circle(LassoPoint(x: c.x + r / 2, y: c.y), r)]
        case .seed:
            let r = R / 2
            d.paths = lattice(c, r, rings: 1).map { circle($0, r) } + [circle(c, R)]
        case .flower:
            let r = R / 3
            d.paths = lattice(c, r, rings: 2).map { circle($0, r) } + [circle(c, R)]
        case .square:
            let n = options.planet.order, cell = 2 * R / Double(n)
            let left = c.x - R, top = c.y - R
            func centre(_ row: Int, _ column: Int) -> LassoPoint {
                LassoPoint(x: left + (Double(column) + 0.5) * cell, y: top + (Double(row) + 0.5) * cell)
            }
            if options.showGuide {
                d.paths.append(BezierPath(anchors: [LassoPoint(x: left, y: top), LassoPoint(x: c.x + R, y: top),
                                                    LassoPoint(x: c.x + R, y: c.y + R), LassoPoint(x: left, y: c.y + R)]
                                            .map { BezierAnchor(point: $0) }, closed: true))
                for k in 1..<n {
                    let at = Double(k) * cell
                    d.paths.append(line(LassoPoint(x: left + at, y: top), LassoPoint(x: left + at, y: c.y + R)))
                    d.paths.append(line(LassoPoint(x: left, y: top + at), LassoPoint(x: c.x + R, y: top + at)))
                }
                for (r, row) in options.planet.numbers.enumerated() {
                    for (k, number) in row.enumerated() {
                        d.labels.append(SacredLabel(text: String(number), center: centre(r, k), size: cell * 0.42))
                    }
                }
            }
            let cells = word.compactMap { number($0, cells: n * n) }.compactMap { options.planet.cell(of: $0) }
            d.paths += sigil(through: cells.map { centre($0.row, $0.column) }, mark: cell * 0.14)
        case .wheel:
            if options.showGuide {
                d.paths += [0.12, 0.415, 0.705, 1.0].map { circle(c, R * $0) }
                for (ring, letters) in wheelRings.enumerated() {
                    for letter in letters {
                        guard let p = wheelPoint(letter, c, R) else { continue }
                        d.labels.append(SacredLabel(text: String(letter), center: p, size: R * (ring == 0 ? 0.13 : 0.12)))
                    }
                }
            }
            d.paths += sigil(through: word.compactMap { wheelPoint($0, c, R) }, mark: R * 0.035)
        }
        return d
    }
}
