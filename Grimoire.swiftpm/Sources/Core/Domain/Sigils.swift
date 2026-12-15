import Foundation

// Shortcut strokes and sigils (E7). In command mode one Pencil stroke is read as a symbol rather
// than ink: a few built-in shapes run everyday commands, and sigils the person draws and names run
// the action they choose. Recognition is a template matcher in the style of the $1 unistroke
// recognizer: strokes are resampled, turned to a common angle, scaled and compared point by point.

struct SigilPoint: Codable, Equatable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// Built-in shapes and what they do.
enum ShortcutStroke: String, CaseIterable, Identifiable {
    case box, arrow, circle, crescent, line, zigzag
    var id: String { rawValue }
    var title: String {
        switch self {
        case .box: return "Checkbox"
        case .arrow: return "Link a page"
        case .circle: return "Select"
        case .crescent: return "Today's moon"
        case .line: return "New section"
        case .zigzag: return "Undo"
        }
    }
    var shape: String {
        switch self {
        case .box: return "a square"
        case .arrow: return "an arrow"
        case .circle: return "a loop around something"
        case .crescent: return "a crescent moon"
        case .line: return "a straight line"
        case .zigzag: return "a zigzag"
        }
    }
    var symbol: String {
        switch self {
        case .box: return "checkmark.square"
        case .arrow: return "arrow.right"
        case .circle: return "lasso"
        case .crescent: return "moon"
        case .line: return "minus"
        case .zigzag: return "arrow.uturn.backward"
        }
    }

    /// Example strokes, drawn in both directions where people commonly draw either.
    var templates: [[SigilPoint]] {
        func arc(_ cx: Double, _ cy: Double, _ r: Double, from a: Double, to b: Double, steps: Int = 48) -> [SigilPoint] {
            (0...steps).map { i in
                let t = a + (b - a) * Double(i) / Double(steps)
                return SigilPoint(cx + r * cos(t), cy + r * sin(t))
            }
        }
        switch self {
        case .box:
            let square = [SigilPoint(0, 0), SigilPoint(100, 0), SigilPoint(100, 100), SigilPoint(0, 100), SigilPoint(0, 0)]
            return [square, Array(square.reversed())]
        case .arrow:
            return [[SigilPoint(0, 50), SigilPoint(100, 50), SigilPoint(75, 30), SigilPoint(100, 50), SigilPoint(75, 70)],
                    [SigilPoint(0, 50), SigilPoint(100, 50), SigilPoint(75, 70), SigilPoint(100, 50), SigilPoint(75, 30)]]
        case .circle:
            let clockwise = arc(50, 50, 50, from: -.pi / 2, to: 1.5 * .pi)
            return [clockwise, Array(clockwise.reversed())]
        case .crescent:
            // An outer arc and a shallower inner arc back to the start, opening to the right or the left.
            let right = arc(50, 50, 50, from: -.pi / 3, to: -5 * .pi / 3, steps: 40)
                + arc(80, 50, 36, from: -5 * .pi / 3 + 0.6, to: -.pi / 3 - 0.6, steps: 24).reversed()
            let left = right.map { SigilPoint(100 - $0.x, $0.y) }
            return [right, Array(right.reversed()), left, Array(left.reversed())]
        case .line:
            return [[SigilPoint(0, 0), SigilPoint(100, 0)]]
        case .zigzag:
            let z = [SigilPoint(0, 0), SigilPoint(25, 60), SigilPoint(50, 0), SigilPoint(75, 60), SigilPoint(100, 0)]
            let z3 = [SigilPoint(0, 0), SigilPoint(20, 50), SigilPoint(40, 0), SigilPoint(60, 50), SigilPoint(80, 0), SigilPoint(100, 50)]
            return [z, Array(z.reversed()), z3, Array(z3.reversed())]
        }
    }
}

/// What a person's own sigil does.
enum SigilAction: Codable, Equatable {
    /// Adds a page made from this template after the current one.
    case template(UUID)
    /// Opens this page, such as an index page.
    case page(PageAddress)
    /// Runs one of the squeeze shortcuts, by its name.
    case shortcut(String)
}

struct Sigil: Codable, Equatable, Identifiable {
    static let maxSamples = 5
    var id = UUID()
    var name: String
    /// Two or three drawings of the symbol, in any coordinates.
    var samples: [[SigilPoint]]
    var action: SigilAction
    var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && name.count <= 60
            && (1...Self.maxSamples).contains(samples.count)
            && samples.allSatisfy { StrokeMatcher.usable($0) && $0.count <= 4000 }
    }
}

struct SigilLibrary {
    static let maxSigils = 50
    let file: URL
    init(notebooks: URL) { file = notebooks.appendingPathComponent("sigils.json") }
    func load() -> [Sigil] {
        guard let data = try? Data(contentsOf: file), data.count < 8_000_000,
              let sigils = try? JSONDecoder().decode([Sigil].self, from: data) else { return [] }
        return sigils.filter(\.valid)
    }
    func save(_ sigils: [Sigil]) throws {
        guard sigils.count <= Self.maxSigils, sigils.allSatisfy(\.valid) else { throw DomainError.invalid }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(sigils).write(to: file, options: .atomic)
    }
}

enum StrokeMatch: Equatable {
    case builtIn(ShortcutStroke)
    case sigil(UUID)
}

enum StrokeMatcher {
    static let points = 64
    static let square = 250.0
    /// Below this a stroke is not treated as any symbol; set on the Pencil practice screen.
    static var threshold: Double { PencilSensitivity.current.shapeThreshold }

    /// Long enough and large enough to be a symbol rather than a dot.
    static func usable(_ stroke: [SigilPoint]) -> Bool {
        guard stroke.count >= 2, stroke.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return false }
        let xs = stroke.map(\.x), ys = stroke.map(\.y)
        return max(xs.max()! - xs.min()!, ys.max()! - ys.min()!) >= 8
    }

    static func pathLength(_ p: [SigilPoint]) -> Double {
        zip(p, p.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    static func resample(_ stroke: [SigilPoint], count: Int = points) -> [SigilPoint] {
        let interval = pathLength(stroke) / Double(count - 1)
        guard interval > 0 else { return Array(repeating: stroke[0], count: count) }
        var source = stroke
        var out = [source[0]]
        var carried = 0.0
        var i = 1
        while i < source.count {
            let a = source[i - 1], b = source[i]
            let d = hypot(b.x - a.x, b.y - a.y)
            if carried + d >= interval, d > 0 {
                let t = (interval - carried) / d
                let q = SigilPoint(a.x + t * (b.x - a.x), a.y + t * (b.y - a.y))
                out.append(q)
                source.insert(q, at: i)
                carried = 0
            } else {
                carried += d
            }
            i += 1
        }
        while out.count < count { out.append(source[source.count - 1]) }
        return Array(out.prefix(count))
    }

    static func centroid(_ p: [SigilPoint]) -> SigilPoint {
        SigilPoint(p.reduce(0) { $0 + $1.x } / Double(p.count), p.reduce(0) { $0 + $1.y } / Double(p.count))
    }

    static func rotate(_ p: [SigilPoint], by angle: Double) -> [SigilPoint] {
        let c = centroid(p), cs = cos(angle), sn = sin(angle)
        return p.map { q in
            SigilPoint((q.x - c.x) * cs - (q.y - c.y) * sn + c.x, (q.x - c.x) * sn + (q.y - c.y) * cs + c.y)
        }
    }

    /// Resampled, turned so the first point lies at angle zero from the centre, scaled into a square
    /// (keeping proportions for long thin strokes such as a line) and centred on the origin.
    static func normalized(_ stroke: [SigilPoint]) -> [SigilPoint] {
        var p = resample(stroke)
        let c = centroid(p)
        p = rotate(p, by: -atan2(p[0].y - c.y, p[0].x - c.x))
        let xs = p.map(\.x), ys = p.map(\.y)
        let w = xs.max()! - xs.min()!, h = ys.max()! - ys.min()!
        let thin = min(w, h) / max(w, h, 1e-9) < 0.3
        let sx = square / max(thin ? max(w, h) : w, 1e-9), sy = square / max(thin ? max(w, h) : h, 1e-9)
        p = p.map { SigilPoint($0.x * sx, $0.y * sy) }
        let m = centroid(p)
        return p.map { SigilPoint($0.x - m.x, $0.y - m.y) }
    }

    static func distance(_ a: [SigilPoint], _ b: [SigilPoint]) -> Double {
        zip(a, b).reduce(0) { $0 + hypot($1.0.x - $1.1.x, $1.0.y - $1.1.y) } / Double(min(a.count, b.count))
    }

    /// The closest the candidate comes to the template over small turns, by golden-section search.
    static func bestDistance(_ candidate: [SigilPoint], _ template: [SigilPoint]) -> Double {
        let phi = 0.5 * (-1 + sqrt(5.0))
        var a = -Double.pi / 4, b = Double.pi / 4
        var x1 = phi * a + (1 - phi) * b, x2 = (1 - phi) * a + phi * b
        var f1 = distance(rotate(candidate, by: x1), template), f2 = distance(rotate(candidate, by: x2), template)
        while abs(b - a) > Double.pi / 90 {
            if f1 < f2 { b = x2; x2 = x1; f2 = f1; x1 = phi * a + (1 - phi) * b; f1 = distance(rotate(candidate, by: x1), template) }
            else { a = x1; x1 = x2; f1 = f2; x2 = (1 - phi) * a + phi * b; f2 = distance(rotate(candidate, by: x2), template) }
        }
        return min(f1, f2)
    }

    /// 1 for a perfect match, falling towards 0.
    static func score(_ candidate: [SigilPoint], _ template: [SigilPoint]) -> Double {
        max(0, 1 - bestDistance(candidate, template) / (0.5 * sqrt(2 * square * square)))
    }

    private static let builtInTemplates: [(ShortcutStroke, [SigilPoint])] =
        ShortcutStroke.allCases.flatMap { kind in kind.templates.map { (kind, normalized($0)) } }

    /// The best match for a stroke, or nil when nothing is close enough. A person's own sigils win a
    /// near tie, so a sigil drawn like a built-in shape still does what they chose.
    static func match(_ stroke: [SigilPoint], sigils: [Sigil] = [], builtIns: Bool = true) -> (match: StrokeMatch, score: Double)? {
        guard let best = closest(stroke, sigils: sigils, builtIns: builtIns), best.score >= threshold else { return nil }
        return best
    }

    /// The nearest shape whatever its score (E10), so practice can show a near miss.
    static func closest(_ stroke: [SigilPoint], sigils: [Sigil] = [], builtIns: Bool = true) -> (match: StrokeMatch, score: Double)? {
        guard usable(stroke) else { return nil }
        let candidate = normalized(stroke)
        var best: (StrokeMatch, Double)?
        for sigil in sigils {
            for sample in sigil.samples where usable(sample) {
                let s = score(candidate, normalized(sample)) + 0.02
                if s > (best?.1 ?? 0) { best = (.sigil(sigil.id), s) }
            }
        }
        if builtIns {
            for (kind, template) in builtInTemplates {
                let s = score(candidate, template)
                if s > (best?.1 ?? 0) { best = (.builtIn(kind), s) }
            }
        }
        guard let best else { return nil }
        return (best.0, min(1, best.1))
    }

    /// Where a symbol was drawn, for placing what it adds.
    static func bounds(_ stroke: [SigilPoint]) -> (minX: Double, minY: Double, maxX: Double, maxY: Double)? {
        guard !stroke.isEmpty else { return nil }
        let xs = stroke.map(\.x), ys = stroke.map(\.y)
        return (xs.min()!, ys.min()!, xs.max()!, ys.max()!)
    }
}
