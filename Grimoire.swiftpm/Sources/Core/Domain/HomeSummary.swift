import Foundation

/// What Home knows about one notebook once it has loaded (KAN-130).
struct HomeNotebook: Equatable {
    let id: UUID
    var title: String
    /// The selected page, counted from 1.
    var pageNumber: Int?
    var pageCount: Int
    var bookID: UUID?
    var bookTitle: String?
    var chapter: String?
    /// Whether the book's file is on this iPad, so Resume study can open it.
    var bookAvailable: Bool
    /// How far through the book, 0...1.
    var progress: Double?
    var hasCustomCover = false

    /// The featured notebook's book is read whole, so it counts only if it loaded; any other
    /// book counts when its file is on this iPad.
    static func bookIsAvailable(featured: Bool, loaded: Bool, fileExists: Bool) -> Bool {
        featured ? loaded : fileExists
    }
}

/// Home's Continue card: resume a book with its notebook, continue writing, or nothing yet.
enum HomeContinue: Equatable {
    case study(notebook: UUID, title: String, detail: String?, with: String)
    case write(notebook: UUID, title: String, with: String)
    case none

    static func make(_ notebook: HomeNotebook?) -> HomeContinue {
        guard let n = notebook else { return .none }
        let page = n.pageNumber.map { ", page \($0)" } ?? ""
        if n.bookID != nil && n.bookAvailable {
            return .study(notebook: n.id, title: n.bookTitle ?? n.title, detail: n.chapter, with: "with \(n.title)\(page)")
        }
        return .write(notebook: n.id, title: n.title, with: page)
    }

    /// "Last time: dry the mugwort", the line written on leaving the notebook, if any.
    static func lastTime(_ note: StopNote?) -> String? {
        guard let text = note?.text.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return "Last time: " + text
    }
}

enum HomeTile {
    /// "Book · 41% read", "Book" or "Notebook".
    static func subtitle(_ n: HomeNotebook) -> String {
        guard n.bookID != nil else { return "Notebook" }
        guard let progress = n.progress else { return "Book" }
        return "Book · \(Int((progress * 100).rounded()))% read"
    }
}

enum HomePinned {
    /// The pinned notebooks still in the library and in the chosen space (nil is All): the
    /// recently opened first, then in stored order (the list is kept sorted by id). `stored` is
    /// the comma list shared with the Library (`grimoire.gallery.favorites`).
    static func ids(stored: String, recent: [String], available: [UUID], spaces: [UUID: LibrarySpace] = [:],
                    in space: LibrarySpace? = nil, limit: Int = 8) -> [UUID] {
        let present = Set(available)
        var pinned: [UUID] = []
        for part in stored.split(separator: ",") {
            if let id = UUID(uuidString: part.trimmingCharacters(in: .whitespaces)), present.contains(id),
               space == nil || spaces[id] == space, !pinned.contains(id) {
                pinned.append(id)
            }
        }
        let recentIDs = recent.compactMap(UUID.init(uuidString:))
        let first = recentIDs.filter { pinned.contains($0) }
        var ordered: [UUID] = []
        for id in first + pinned where !ordered.contains(id) { ordered.append(id) }
        return Array(ordered.prefix(limit))
    }

    static func contains(_ id: UUID, in stored: String) -> Bool { list(stored).contains(id.uuidString) }

    /// The stored list with a notebook pinned, or unpinned if it was.
    static func toggled(_ id: UUID, in stored: String) -> String {
        var pinned = list(stored)
        if !pinned.insert(id.uuidString).inserted { pinned.remove(id.uuidString) }
        return pinned.sorted().joined(separator: ",")
    }

    /// What the empty card says; `space` is the chosen space's name, nil for All.
    static func emptyText(space: String?) -> String {
        guard let space else { return "Touch and hold a notebook to pin it here." }
        return "Nothing pinned in \(space). Touch and hold a notebook to pin it here."
    }

    private static func list(_ stored: String) -> Set<String> { Set(stored.split(separator: ",").map(String.init)) }
}

/// A page on the current desk, as Home lists it under Pinned.
struct HomeDeskPage: Equatable, Identifiable {
    let address: PageAddress
    let notebook: String
    let page: String
    var id: PageAddress { address }
    /// "Herbal notes · Page 3".
    var title: String { "\(notebook) · \(page)" }
}

extension HomeDeskPage {
    /// A page of a notebook in memory, or nil when it is gone. A page never named goes by its
    /// number, as in the calendar.
    init?(_ pageID: UUID, in document: DomainDocument) {
        guard let index = document.pages.firstIndex(where: { $0.id == pageID }) else { return nil }
        self.init(address: PageAddress(notebookID: document.id, pageID: pageID), notebook: document.title,
                  page: DatedPage.title(document.pages[index].name, number: index + 1))
    }
}

enum HomeDesk {
    static let limit = 6

    /// The desk's pages in the chosen space (nil is All), the front of the desk first, without
    /// those whose notebook is gone.
    static func addresses(_ desk: PersonalDesk, available: [UUID], spaces: [UUID: LibrarySpace],
                          in space: LibrarySpace?) -> [PageAddress] {
        let present = Set(available)
        return desk.items.reversed().map(\.id).filter { address in
            present.contains(address.notebookID) && (space == nil || spaces[address.notebookID] == space)
        }
    }

    /// The first pages that can still be found; it stops looking once it has enough.
    static func pages(_ addresses: [PageAddress], limit: Int = limit,
                      find: (PageAddress) -> HomeDeskPage?) -> [HomeDeskPage] {
        var found: [HomeDeskPage] = []
        for address in addresses {
            guard found.count < limit else { break }
            if let page = find(address) { found.append(page) }
        }
        return found
    }
}
