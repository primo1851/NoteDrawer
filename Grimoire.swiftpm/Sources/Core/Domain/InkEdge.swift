import Foundation

/// How paper changes the edge of ink (KAN-151). Vellum and sized paper hold a line crisp. On
/// softer paper a little of the ink creeps along the fibers, so the line has a faint, uneven rim.
/// The line itself, and the stroke that is saved, are the same on every paper.
extension PaperFinish {
    /// How far ink creeps past the pen's line, in points, on average.
    var creep: Double {
        switch self {
        case .smooth, .parchment: return 0
        case .cotton: return 0.32
        case .laid: return 0.24
        case .kraft: return 0.42
        }
    }
    /// How strong the rim is next to the line.
    var creepStrength: Double {
        switch self {
        case .smooth, .parchment: return 0
        case .cotton: return 0.24
        case .laid: return 0.2
        case .kraft: return 0.3
        }
    }
    /// How this spot of the paper draws ink, from 0.5 to 1.5. It belongs to the paper: strokes
    /// that cross the same fibers creep alike.
    static func draw(x: Double, y: Double) -> Double {
        guard x.isFinite, y.isFinite, abs(x) < 1e9, abs(y) < 1e9 else { return 1 }
        // Fibers about a point long.
        var hash = UInt64(bitPattern: Int64((x / 1.1).rounded(.down))) &* 0x9E37_79B9_7F4A_7C15
        hash ^= UInt64(bitPattern: Int64((y / 1.1).rounded(.down))) &* 0xC2B2_AE3D_27D4_EB4F
        hash ^= hash >> 29; hash = hash &* 0xBF58_476D_1CE4_E5B9; hash ^= hash >> 32
        return 0.5 + Double(hash % 1024) / 1023
    }
}

extension DomainPage {
    /// The paper ink lies on. A scanned sheet or a book's page covers the finish and keeps ink crisp.
    var inkPaper: PaperFinish {
        paperBackground == nil && pdfBackground == nil ? PaperFinish(stored: paperFinish) : .smooth
    }
}

extension VectorInkStroke {
    /// Whether this is liquid ink. Imported tips and highlighters have a profile but no pen.
    private var soaksIn: Bool { brushProfile == nil || (brushProfile?.pen != nil && brushProfile?.pen != .pencil) }

    /// The stroke as far as its ink creeps on `paper`, to fill under it, or nil where the edge is
    /// crisp. Graphite and highlighters don't creep, nor does a nib that is running dry.
    func crept(_ points: [VectorInkSample], on paper: PaperFinish) -> (stroke: VectorInkStroke, points: [VectorInkSample])? {
        guard paper.creep > 0, soaksIn, !isTrace, brushProfile?.nib?.streaks != true, !points.isEmpty else { return nil }
        var wide = self
        if let nib = brushProfile?.nib {
            // The rim is as wide along the thin side of a broad nib as along the other.
            let radius = points.reduce(0) { $0 + $1.radius } / Double(points.count)
            wide.brushProfile?.nib?.thickness = min(1, (radius * nib.thickness + paper.creep) / (radius + paper.creep))
        }
        return (wide, points.map { point in
            var point = point
            point.radius += paper.creep * PaperFinish.draw(x: point.x, y: point.y)
            return point
        })
    }

    /// The opacities of the rim and of the line over it, for a line that should fill with `base`.
    /// The line covers the rim, so together they are exactly as strong as the line alone.
    static func creepOpacities(base: Double, ink: Double, paper: PaperFinish) -> (rim: Double, line: Double) {
        let rim = min(base, ink * paper.creepStrength)
        guard rim < 0.999 else { return (rim, base) }
        return (rim, min(1, max(0, 1 - (1 - base) / (1 - rim))))
    }
}
