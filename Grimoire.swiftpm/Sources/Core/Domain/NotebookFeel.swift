import Foundation

/// The paper a notebook is made of: its tint and the grain drawn behind the lines.
enum PaperFinish: String, CaseIterable, Identifiable {
    case smooth = "Smooth", cotton = "Cotton", laid = "Laid", parchment = "Parchment", kraft = "Kraft"
    var id: String { rawValue }

    init(stored: String?) { self = stored.flatMap(PaperFinish.init(rawValue:)) ?? .smooth }

    /// Base colour, sRGB 0...1. Smooth keeps the colour Grimoire has always used.
    var tint: (red: Double, green: Double, blue: Double) {
        switch self {
        case .smooth: return (0.96, 0.94, 0.89)
        case .cotton: return (0.975, 0.966, 0.945)
        case .laid: return (0.952, 0.928, 0.862)
        case .parchment: return (0.935, 0.885, 0.775)
        case .kraft: return (0.79, 0.68, 0.53)
        }
    }

    var detail: String {
        switch self {
        case .smooth: return "Warm white with a faint tooth"
        case .cotton: return "Bright, soft cotton fibres"
        case .laid: return "Cream with fine laid and chain lines"
        case .parchment: return "Mottled, like old vellum"
        case .kraft: return "Brown paper with visible fibres"
        }
    }
}

enum GrainStrength: Int, CaseIterable {
    case flat = 0, light = 50, standard = 100, strong = 150

    init(stored: Int?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .standard
    }
}

/// A seamless grain tile for a finish: brightness multipliers around 1, row by row.
/// Deterministic, so a page looks the same on screen, in thumbnails and in exports.
enum PaperGrain {
    static let tileSize = 256

    private struct Random {
        var state: UInt64
        mutating func next() -> Double {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
    }

    /// Periodic value noise: `cells` lattice cells across the tile, wrapping at the edges.
    private static func noise(size: Int, cells: Int, seed: UInt64) -> [Double] {
        var random = Random(state: seed)
        let lattice = (0..<(cells * cells)).map { _ in random.next() * 2 - 1 }
        var out = [Double](repeating: 0, count: size * size)
        for y in 0..<size {
            let fy = Double(y) * Double(cells) / Double(size)
            let y0 = Int(fy) % cells, y1 = (y0 + 1) % cells
            var ty = fy - Double(Int(fy)); ty = ty * ty * (3 - 2 * ty)
            for x in 0..<size {
                let fx = Double(x) * Double(cells) / Double(size)
                let x0 = Int(fx) % cells, x1 = (x0 + 1) % cells
                var tx = fx - Double(Int(fx)); tx = tx * tx * (3 - 2 * tx)
                let top = lattice[y0 * cells + x0] * (1 - tx) + lattice[y0 * cells + x1] * tx
                let bottom = lattice[y1 * cells + x0] * (1 - tx) + lattice[y1 * cells + x1] * tx
                out[y * size + x] = top * (1 - ty) + bottom * ty
            }
        }
        return out
    }

    static func tile(_ finish: PaperFinish, size: Int = tileSize, strength: GrainStrength = .standard) -> [Float] {
        let size = max(16, size)
        if strength == .flat { return Array(repeating: 1, count: size * size) }
        let seed = UInt64(PaperFinish.allCases.firstIndex(of: finish) ?? 0) &* 7919 &+ 1
        let fine = noise(size: size, cells: size / 2, seed: seed)
        let medium = noise(size: size, cells: max(4, size / 16), seed: seed &+ 11)
        let broad = noise(size: size, cells: 4, seed: seed &+ 23)
        let amounts: [Double]
        switch finish {
        case .smooth: amounts = [0.010, 0.004, 0]
        case .cotton: amounts = [0.016, 0.010, 0.004]
        case .laid: amounts = [0.012, 0.006, 0.006]
        case .parchment: amounts = [0.012, 0.018, 0.030]
        case .kraft: amounts = [0.026, 0.016, 0.012]
        }
        var values = [Double](repeating: 1, count: size * size)
        for index in values.indices {
            values[index] += fine[index] * amounts[0] + medium[index] * amounts[1] + broad[index] * amounts[2]
        }
        if finish == .laid {
            for y in 0..<size {
                // Laid lines every 4 pixels, chain lines every half tile; both wrap exactly.
                let laid = y % 4 == 0 ? -0.018 : (y % 4 == 2 ? 0.006 : 0)
                for x in 0..<size {
                    let chain = (x % (size / 2)) < 2 ? -0.02 : 0
                    values[y * size + x] += laid + chain
                }
            }
        }
        if finish == .cotton || finish == .kraft || finish == .parchment {
            var random = Random(state: seed &+ 97)
            let count = finish == .kraft ? size / 2 : size / 5
            let strength = finish == .kraft ? 0.06 : 0.03
            for _ in 0..<count {
                var x = random.next() * Double(size), y = random.next() * Double(size)
                var angle = random.next() * 2 * Double.pi
                let length = 6 + random.next() * 22
                // Cotton fibres are lighter than the sheet; kraft and parchment fibres darker.
                let sign = finish == .cotton ? 1.0 : -1.0
                var step = 0.0
                while step < length {
                    let px = ((Int(x.rounded()) % size) + size) % size, py = ((Int(y.rounded()) % size) + size) % size
                    values[py * size + px] += sign * strength * (1 - step / length * 0.5)
                    x += cos(angle); y += sin(angle); angle += (random.next() - 0.5) * 0.3; step += 1
                }
            }
        }
        let gain = Double(strength.rawValue) / 100
        return values.map { value in
            let original = min(1.08, max(0.86, value))
            return Float(1 + (original - 1) * gain)
        }
    }
}

/// Geometry of a page lifted by one corner and folded back, in page coordinates
/// (origin top-left). The fold line is the perpendicular bisector of the corner and the
/// finger, as when a real sheet is turned by its corner.
enum PageCurl {
    struct Point: Equatable { var x: Double; var y: Double }
    enum Corner: Equatable { case topRight, bottomRight, topLeft, bottomLeft
        var forward: Bool { self == .topRight || self == .bottomRight }
        var top: Bool { self == .topRight || self == .topLeft }
    }
    struct Shape {
        /// The part of the page still lying flat.
        var kept: [Point]
        /// Where the page has lifted away, showing the page beneath.
        var revealed: [Point]
        /// The back of the lifted part, folded over the flat part.
        var flap: [Point]
        var foldStart: Point?
        var foldEnd: Point?
    }

    static func cornerPoint(_ corner: Corner, width: Double, height: Double) -> Point {
        Point(x: corner.forward ? width : 0, y: corner.top ? 0 : height)
    }

    /// Keeps the sheet from stretching: the finger stays within reach of the spine's two ends.
    static func clamp(_ pointer: Point, corner: Corner, width: Double, height: Double) -> Point {
        let spineX = corner.forward ? 0.0 : width
        let near = Point(x: spineX, y: corner.top ? 0 : height)
        let far = Point(x: spineX, y: corner.top ? height : 0)
        var p = pointer
        func limit(_ center: Point, _ radius: Double) {
            let dx = p.x - center.x, dy = p.y - center.y, distance = sqrt(dx * dx + dy * dy)
            if distance > radius, distance > 0 { p = Point(x: center.x + dx / distance * radius, y: center.y + dy / distance * radius) }
        }
        for _ in 0..<3 {
            limit(near, width)
            limit(far, sqrt(width * width + height * height))
        }
        return p
    }

    /// 0 when the page lies flat, 1 when it has been turned over completely.
    static func progress(_ pointer: Point, corner: Corner, width: Double) -> Double {
        let travelled = corner.forward ? width - pointer.x : pointer.x
        return min(1, max(0, travelled / (2 * width)))
    }

    static func shape(width: Double, height: Double, corner: Corner, pointer: Point) -> Shape {
        let page = [Point(x: 0, y: 0), Point(x: width, y: 0), Point(x: width, y: height), Point(x: 0, y: height)]
        let c = cornerPoint(corner, width: width, height: height)
        let dx = c.x - pointer.x, dy = c.y - pointer.y, length = sqrt(dx * dx + dy * dy)
        guard length > 0.5, width > 0, height > 0 else { return Shape(kept: page, revealed: [], flap: []) }
        let n = Point(x: dx / length, y: dy / length)
        let m = Point(x: (c.x + pointer.x) / 2, y: (c.y + pointer.y) / 2)
        func side(_ p: Point) -> Double { (p.x - m.x) * n.x + (p.y - m.y) * n.y }
        let kept = clip(page, side: side, keepPositive: false)
        let revealed = clip(page, side: side, keepPositive: true)
        let flap = revealed.map { p -> Point in
            let d = side(p)
            return Point(x: p.x - 2 * d * n.x, y: p.y - 2 * d * n.y)
        }
        let onFold = kept.filter { abs(side($0)) < 1e-6 }
        return Shape(kept: kept, revealed: revealed, flap: flap, foldStart: onFold.first, foldEnd: onFold.count > 1 ? onFold.last : nil)
    }

    /// Sutherland–Hodgman clipping of a convex polygon against one half-plane.
    static func clip(_ polygon: [Point], side: (Point) -> Double, keepPositive: Bool) -> [Point] {
        guard !polygon.isEmpty else { return [] }
        func inside(_ value: Double) -> Bool { keepPositive ? value > 0 : value <= 0 }
        var out: [Point] = []
        for index in polygon.indices {
            let a = polygon[index], b = polygon[(index + 1) % polygon.count]
            let sa = side(a), sb = side(b)
            if inside(sa) { out.append(a) }
            if inside(sa) != inside(sb), sa != sb {
                let t = sa / (sa - sb)
                out.append(Point(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        return out
    }

    static func area(_ polygon: [Point]) -> Double {
        guard polygon.count > 2 else { return 0 }
        var sum = 0.0
        for index in polygon.indices {
            let a = polygon[index], b = polygon[(index + 1) % polygon.count]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }
}
