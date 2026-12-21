import Foundation

/// Moving a loose sheet, a one-page notebook made on a desk, into another notebook. The page is
/// added and read back first; only then do links and desks follow, and the sheet goes last. If
/// anything stops halfway, the sheet is still there.
enum SheetTransfer {
    /// A sheet is a notebook with a single page and no book.
    static func isLoose(pages: Int, bookID: UUID?) -> Bool { pages == 1 && bookID == nil }

    /// The sheet's page as it joins `destination`, or nil when the sheet no longer has it. It keeps
    /// its ID unless that is taken there, and an unnamed page takes the sheet's name.
    static func arriving(_ address: PageAddress, from sheet: DomainDocument, in destination: DomainDocument) -> DomainPage? {
        guard sheet.id == address.notebookID, let source = sheet.pages.first(where: { $0.id == address.pageID }) else { return nil }
        var page = destination.pages.contains { $0.id == source.id } ? source.duplicated() : source
        let name = source.name.trimmingCharacters(in: .whitespacesAndNewlines)
        page.name = name.isEmpty || name == "Page" ? sheet.title : source.name
        page.sectionID = nil
        page.paperFinish = source.paperFinish ?? sheet.paperFinish
        page.grainPercent = source.grainPercent ?? sheet.grainPercent
        return relinked(page, from: address, to: PageAddress(notebookID: destination.id, pageID: page.id)) ?? page
    }

    /// Whether the page is in the saved notebook as it was sent. Its creation date and paper
    /// finish may have been filled in on arrival.
    static func arrived(_ page: DomainPage, in saved: DomainDocument) -> Bool {
        guard var found = saved.pages.first(where: { $0.id == page.id }) else { return false }
        found.created = page.created
        if page.paperFinish == nil { found.paperFinish = nil }
        if page.grainPercent == nil { found.grainPercent = nil }
        return found == page
    }

    /// Whether undoing a move loses nothing: the page is still in the notebook as it arrived. Links
    /// it has to itself may already lead back to the sheet.
    static func canReturn(_ page: DomainPage, from new: PageAddress, to old: PageAddress, in document: DomainDocument) -> Bool {
        arrived(page, in: document) || arrived(relinked(page, from: new, to: old) ?? page, in: document)
    }

    /// The pages of a notebook whose links to `old` now lead to `new`; empty when it has none.
    static func relinked(_ document: DomainDocument, from old: PageAddress, to new: PageAddress) -> [DomainPage] {
        document.pages.compactMap { relinked($0, from: old, to: new) }
    }

    private static func relinked(_ page: DomainPage, from old: PageAddress, to new: PageAddress) -> DomainPage? {
        let links = page.links ?? [], objects = page.objectLinks ?? []
        guard links.contains(old) || objects.contains(where: { $0.page == old }) else { return nil }
        var changed = page
        var seen = Set<PageAddress>()
        changed.links = page.links?.map { $0 == old ? new : $0 }.filter { seen.insert($0).inserted }
        changed.objectLinks = page.objectLinks?.map { link in
            var link = link
            if link.page == old { link.page = new }
            return link
        }
        return changed
    }
}
