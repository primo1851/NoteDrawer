import Foundation

struct CalligraphyRuling: Codable, Equatable {
    var visible = true
    var nibWidth = 3.0
    var xHeight = 5.0
    var ascender = 2.0
    var descender = 2.0
    var gap = 3.0
    var slant = 5.0
    var margin = 24.0
    var opacity = 0.35
    /// A ladder of nib widths at the start of each line, as scribes mark it.
    var ladder: Bool? = nil
    /// Whether the guides resize to the Parallel pen in use. Nil follows, as false does not.
    var followsPen: Bool? = nil

    /// The guides sized in widths of a flat nib `penWidth` points wide, when they follow the
    /// pen and are not that size already; nil when nothing should change.
    func matching(penWidth: Double) -> CalligraphyRuling? {
        guard followsPen != false, penWidth.isFinite else { return nil }
        let width = min(20, max(1, (penWidth * 100).rounded() / 100))
        guard abs(width - nibWidth) > 0.01 else { return nil }
        var next = self
        next.nibWidth = width
        return next
    }

    var valid: Bool {
        (1...20).contains(nibWidth) && (2...10).contains(xHeight) &&
        (0...6).contains(ascender) && (0...6).contains(descender) &&
        (1...10).contains(gap) && (-30...30).contains(slant) &&
        (0...72).contains(margin) && (0.1...0.8).contains(opacity)
    }
    var linePitch: Double { nibWidth * (ascender + xHeight + descender + gap) }

    /// Squares one nib wide stacked up from the baseline, alternating sides, to the x-height.
    func ladderSegments(baseline: Double, left: Double) -> [GuideSegment] {
        var result: [GuideSegment] = []
        let steps = Int(xHeight.rounded(.down))
        for step in 0..<steps {
            let x = left + (step % 2 == 0 ? 0 : nibWidth)
            let bottom = baseline - Double(step) * nibWidth, top = bottom - nibWidth
            result.append(GuideSegment(kind: .light, x0: x, y0: top, x1: x + nibWidth, y1: top))
            result.append(GuideSegment(kind: .light, x0: x + nibWidth, y0: top, x1: x + nibWidth, y1: bottom))
            result.append(GuideSegment(kind: .light, x0: x, y0: bottom, x1: x + nibWidth, y1: bottom))
            result.append(GuideSegment(kind: .light, x0: x, y0: top, x1: x, y1: bottom))
        }
        return result
    }
}

/// Starting proportions in nib widths. The writer's nib and paper settings stay independent.
enum PracticeHand: String, CaseIterable {
    case textura = "Textura"
    case rotunda = "Rotunda"
    case fraktur = "Fraktur"
    case uncial = "Uncial"
    case carolingian = "Carolingian minuscule"

    func applying(to ruling: CalligraphyRuling) -> CalligraphyRuling {
        var result = ruling
        let proportions: (height: Double, ascender: Double, descender: Double)
        switch self {
        case .textura: proportions = (5, 2, 2)
        case .rotunda: proportions = (4.5, 2, 2)
        case .fraktur: proportions = (5, 3, 2)
        case .uncial: proportions = (4, 1, 1)
        case .carolingian: proportions = (4, 3, 3)
        }
        result.xHeight = proportions.height
        result.ascender = proportions.ascender
        result.descender = proportions.descender
        result.slant = 0
        return result
    }
}

/// One guide line in page points. The canvas and every export draw the same segments.
struct GuideSegment: Equatable {
    enum Kind: Equatable { case baseline, light }
    var kind: Kind
    var x0: Double, y0: Double, x1: Double, y1: Double
}

extension CalligraphyRuling {
    /// The top of each writing line that fits a page this tall.
    private func lineTops(height: Double) -> [Double] {
        let bottom = height - margin
        let lineHeight = (ascender + xHeight + descender) * nibWidth
        guard valid, bottom > margin, bottom - lineHeight >= margin else { return [] }
        return Array(stride(from: margin, through: bottom - lineHeight, by: linePitch))
    }

    /// Where letters stand on each writing line, from the top of the page.
    func baselines(height: Double) -> [Double] {
        lineTops(height: height).map { $0 + (ascender + xHeight) * nibWidth }
    }

    /// Guide lines for a page: per writing line a baseline, the x-height line, ascender and
    /// descender lines where those exist, and slant lines. Geometry ignores `visible`, so
    /// hiding guides on screen never changes what "Include calligraphy guides" exports.
    func segments(width: Double, height: Double) -> [GuideSegment] {
        let right = width - margin
        guard valid, right > margin else { return [] }
        var result: [GuideSegment] = []
        let lineHeight = (ascender + xHeight + descender) * nibWidth
        let offset = lineHeight * tan(slant * .pi / 180)
        for top in lineTops(height: height) {
            let base = top + (ascender + xHeight) * nibWidth
            let waist = top + ascender * nibWidth
            result.append(GuideSegment(kind: .baseline, x0: margin, y0: base, x1: right, y1: base))
            result.append(GuideSegment(kind: .light, x0: margin, y0: waist, x1: right, y1: waist))
            if ascender > 0 { result.append(GuideSegment(kind: .light, x0: margin, y0: top, x1: right, y1: top)) }
            if descender > 0 { result.append(GuideSegment(kind: .light, x0: margin, y0: top + lineHeight, x1: right, y1: top + lineHeight)) }
            for x in stride(from: margin + max(0, -offset), through: right - max(0, offset), by: max(24, 8 * nibWidth)) {
                result.append(GuideSegment(kind: .light, x0: x, y0: top + lineHeight, x1: x + offset, y1: top))
            }
            if ladder == true, right - margin >= 2 * nibWidth {
                result += ladderSegments(baseline: base, left: margin)
            }
        }
        return result
    }
}
