import Foundation

// The Calendar's pages: which notebook each is in and how a day lists them. Apart from
// MoonCalendar.swift because the widget compiles that file without the notebook types.

extension DatedPage {
    init(address: PageAddress, notebookTitle: String, name: String, number: Int, created: Date) {
        self.init(notebookID: address.notebookID, pageID: address.pageID, notebookTitle: notebookTitle,
                  name: name, number: number, created: created)
    }

    var address: PageAddress { PageAddress(notebookID: notebookID, pageID: pageID) }

    /// The dated pages of a notebook, in page order. Pages from before dates were kept have none.
    static func all(in document: DomainDocument) -> [DatedPage] {
        document.pages.enumerated().compactMap { index, page in
            page.created.map {
                DatedPage(address: PageAddress(notebookID: document.id, pageID: page.id), notebookTitle: document.title,
                          name: page.name, number: index + 1, created: $0)
            }
        }
    }
}

/// One notebook's pages for a day of the calendar.
struct CalendarNotebook: Equatable, Identifiable {
    var id: UUID
    var title: String
    var pages: [DatedPage]
}

extension MoonCalendar {
    /// A day's pages by notebook: the open one first, then the rest by title, each in the order made.
    static func notebooks(_ pages: [DatedPage], open: UUID) -> [CalendarNotebook] {
        let groups: [UUID: [DatedPage]] = Dictionary(grouping: pages, by: { $0.notebookID })
        let shelves: [CalendarNotebook] = groups.map { entry -> CalendarNotebook in
            let made: [DatedPage] = entry.value.sorted { (a: DatedPage, b: DatedPage) -> Bool in
                a.created == b.created ? a.number < b.number : a.created < b.created
            }
            return CalendarNotebook(id: entry.key, title: entry.value[0].notebookTitle, pages: made)
        }
        return shelves.sorted { (a: CalendarNotebook, b: CalendarNotebook) -> Bool in
            if a.id == open { return b.id != open }
            if b.id == open { return false }
            let order = a.title.localizedStandardCompare(b.title)
            return order == .orderedSame ? a.id.uuidString < b.id.uuidString : order == .orderedAscending
        }
    }
}
