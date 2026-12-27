import Foundation

/// Writing on the other side of a leaf, faint through the paper (KAN-150). It is a picture behind
/// the page and never part of it, so reading, search and selection don't see it.
enum ShowThrough {
    /// How strongly the other side shows, from 0 to 1: less on thick paper than on thin.
    static func strength(on paper: PaperFinish) -> Double {
        switch paper {
        case .laid: return 0.12
        case .parchment: return 0.1
        case .smooth: return 0.09
        case .cotton: return 0.06
        case .kraft: return 0.05
        }
    }
    /// The longer side of its picture in pixels. Small on purpose: paper blurs what is behind it,
    /// and a small picture is quick to draw.
    static let pictureSize = 700
}

extension DomainDocument {
    /// The page on the back of this one, when the notebook lets writing show through: the first two
    /// pages are the two sides of the first leaf, and so on. Endless pages have no back, and sides
    /// of different sizes can't be the same leaf.
    func otherSide(of id: UUID) -> DomainPage? {
        guard showsThrough == true, let index = pages.firstIndex(where: { $0.id == id }) else { return nil }
        let other = index ^ 1
        guard pages.indices.contains(other) else { return nil }
        let page = pages[index], back = pages[other]
        guard page.kind == .fixed, back.kind == .fixed,
              abs(page.width - back.width) < 1, abs(page.height - back.height) < 1,
              LayerTree.rows(back.layers).contains(where: { $0.layer.payload != nil }) else { return nil }
        return back
    }
    /// Every page that has something showing through, with the page behind it.
    var otherSides: [UUID: DomainPage] {
        guard showsThrough == true else { return [:] }
        return pages.reduce(into: [:]) { $0[$1.id] = otherSide(of: $1.id) }
    }
}
