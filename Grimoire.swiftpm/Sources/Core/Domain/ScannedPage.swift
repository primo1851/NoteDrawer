import Foundation

// Pages of paper notebooks brought into Grimoire (ADR 015). The picture is the page's PDF background,
// so everything that draws, saves and exports PDF pages works on it. The mark sets it apart from a
// page of an imported book.

/// Marks a page as a scan of paper. The ID names the picture, so a copy of the page keeps it.
struct PageScan: Codable, Equatable {
    var id = UUID()
}

extension DomainDocument {
    /// The page whose paper a new page after `page` takes. A scan has a picture instead of paper, so
    /// the nearest page before it that isn't a scan answers for it; nil when there is none.
    func paperSource(for page: DomainPage) -> DomainPage? {
        guard page.scan != nil else { return page }
        guard let index = pages.firstIndex(where: { $0.id == page.id }) else { return nil }
        return pages[..<index].last { $0.scan == nil }
    }
}
