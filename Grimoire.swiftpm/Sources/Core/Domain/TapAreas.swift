import Foundation

/// A rectangle on a page that does something when tapped: go to a page, open a website, or tick.
/// Coordinates are page points with the origin at the top left, like the rest of the page.
struct PageTapArea: Codable, Equatable, Identifiable {
    enum Action: Codable, Equatable {
        case page(UUID)
        case web(String)
        case checkbox(done: Bool)
    }
    var id = UUID()
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var action: Action
    var label: String? = nil

    /// The same area with an identity of its own, for another page.
    func copied() -> PageTapArea {
        var a = self
        a.id = UUID()
        return a
    }

    /// Whether both take up the same rectangle.
    func covers(_ other: PageTapArea) -> Bool {
        x == other.x && y == other.y && width == other.width && height == other.height
    }
}

enum TapAreas {
    static let maxPerPage = 500
    static let maxLabel = 200
    static let maxWeb = 2000
    static let schemes = ["http", "https", "mailto"]

    /// Only http, https and mailto addresses of reasonable length may be opened from a page.
    static func allowedWeb(_ text: String) -> Bool {
        guard text.count <= maxWeb, let url = URL(string: text),
              let scheme = url.scheme?.lowercased() else { return false }
        return schemes.contains(scheme)
    }

    /// Nil or empty is valid. Each area must be finite, have a size, touch the page, and carry a safe action.
    static func valid(_ areas: [PageTapArea]?, pageWidth: Double, pageHeight: Double) -> Bool {
        guard let areas else { return true }
        guard areas.count <= maxPerPage else { return false }
        return areas.allSatisfy { area in
            guard area.x.isFinite, area.y.isFinite, area.width.isFinite, area.height.isFinite,
                  area.width > 0, area.height > 0,
                  area.x < pageWidth, area.y < pageHeight,
                  area.x + area.width > 0, area.y + area.height > 0,
                  (area.label?.count ?? 0) <= maxLabel else { return false }
            if case .web(let text) = area.action { return allowedWeb(text) }
            return true
        }
    }
}

extension DomainPage {
    /// True when the area goes to a page that is no longer in the notebook.
    func missingTarget(_ area: PageTapArea, in document: DomainDocument) -> Bool {
        guard case .page(let target) = area.action else { return false }
        return !document.pages.contains { $0.id == target }
    }

    /// The page with that checkbox ticked or cleared; nil when it has no such checkbox.
    func togglingArea(_ id: UUID) -> DomainPage? {
        guard let i = tapAreas?.firstIndex(where: { $0.id == id }),
              case .checkbox(let done)? = tapAreas?[i].action else { return nil }
        var next = self
        next.tapAreas?[i].action = .checkbox(done: !done)
        return next
    }
}
