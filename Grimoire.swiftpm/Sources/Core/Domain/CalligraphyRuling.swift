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

    var valid: Bool {
        (1...12).contains(nibWidth) && (2...10).contains(xHeight) &&
        (0...6).contains(ascender) && (0...6).contains(descender) &&
        (1...10).contains(gap) && (-30...30).contains(slant) &&
        (0...72).contains(margin) && (0.1...0.8).contains(opacity)
    }
    var linePitch: Double { nibWidth * (ascender + xHeight + descender + gap) }
}

/// Starting proportions in nib widths. The writer's nib and paper settings stay independent.
enum PracticeHand: String, CaseIterable {
    case textura = "Textura"
    case uncial = "Uncial"
    case carolingian = "Carolingian minuscule"

    func applying(to ruling: CalligraphyRuling) -> CalligraphyRuling {
        var result = ruling
        let proportions: (height: Double, ascender: Double, descender: Double)
        switch self {
        case .textura: proportions = (5, 2, 2)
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
