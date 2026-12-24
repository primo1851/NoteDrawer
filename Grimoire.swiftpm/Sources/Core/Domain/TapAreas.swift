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

/// What tapping an area does.
enum TapAreaHit: Equatable {
    case goTo(UUID)
    case web(String)
    /// The checkbox area to tick or clear.
    case toggle(UUID)
    case missingPage
}

extension TapAreas {
    /// The area at a point: the topmost one there (the last drawn), or else the nearest within `slop`.
    static func area(x: Double, y: Double, in areas: [PageTapArea], slop: Double = 0) -> PageTapArea? {
        func distance(_ a: PageTapArea) -> Double {
            let dx = max(a.x - x, 0, x - (a.x + a.width)), dy = max(a.y - y, 0, y - (a.y + a.height))
            return (dx * dx + dy * dy).squareRoot()
        }
        if let direct = areas.last(where: { distance($0) == 0 }) { return direct }
        guard slop > 0 else { return nil }
        return areas.map { (area: $0, distance: distance($0)) }.filter { $0.distance <= slop }
            .min { $0.distance < $1.distance }?.area
    }

    static func result(of area: PageTapArea, in document: DomainDocument) -> TapAreaHit {
        switch area.action {
        case .page(let id): return document.pages.contains { $0.id == id } ? .goTo(id) : .missingPage
        case .web(let text): return .web(text)
        case .checkbox: return .toggle(area.id)
        }
    }

    static func hit(x: Double, y: Double, on page: DomainPage, in document: DomainDocument) -> TapAreaHit? {
        area(x: x, y: y, in: page.tapAreas ?? []).map { result(of: $0, in: document) }
    }

    /// What VoiceOver reads for an area.
    static func name(of area: PageTapArea, in document: DomainDocument) -> String {
        switch area.action {
        case .page(let id):
            guard let page = document.pages.first(where: { $0.id == id }) else { return "Linked page is gone" }
            return "Go to " + (area.label ?? page.name)
        case .web(let text): return "Open " + (area.label ?? place(text))
        case .checkbox(let done):
            return "Checkbox" + (area.label.map { ": " + $0 } ?? "") + (done ? ", done" : ", not done")
        }
    }

    /// Asked before an address leaves the app.
    static func question(for web: String) -> String {
        URL(string: web)?.scheme?.lowercased() == "mailto"
            ? "Write an email to \(place(web))?" : "Open \(place(web)) in Safari?"
    }

    /// The site or the person an address goes to.
    private static func place(_ web: String) -> String {
        guard let parts = URLComponents(string: web) else { return web }
        if let host = parts.host, !host.isEmpty { return host }
        return parts.path.isEmpty ? web : parts.path
    }

    /// The three points of a tick in the middle of an area, 70% of its shorter side.
    static func tickPath(for area: PageTapArea) -> [(x: Double, y: Double)] {
        let side = min(area.width, area.height) * 0.7
        let left = area.x + (area.width - side) / 2, top = area.y + (area.height - side) / 2
        return [(left, top + side * 0.55), (left + side * 0.36, top + side), (left + side, top)]
    }
}
