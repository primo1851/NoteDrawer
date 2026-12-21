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
    /// The pinned notebooks still in the library: the recently opened first, then in stored
    /// order (the Library stores the list sorted by id). `stored` is the Library's comma list (`grimoire.gallery.favorites`).
    static func ids(stored: String, recent: [String], available: [UUID], limit: Int = 8) -> [UUID] {
        let present = Set(available)
        var pinned: [UUID] = []
        for part in stored.split(separator: ",") {
            if let id = UUID(uuidString: part.trimmingCharacters(in: .whitespaces)), present.contains(id), !pinned.contains(id) {
                pinned.append(id)
            }
        }
        let recentIDs = recent.compactMap(UUID.init(uuidString:))
        let first = recentIDs.filter { pinned.contains($0) }
        var ordered: [UUID] = []
        for id in first + pinned where !ordered.contains(id) { ordered.append(id) }
        return Array(ordered.prefix(limit))
    }
}
