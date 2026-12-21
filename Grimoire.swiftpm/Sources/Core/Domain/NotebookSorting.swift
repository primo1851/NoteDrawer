import Foundation

/// "Sort your notebooks" (KAN-122): the notebooks that have no space yet, and the space chosen for
/// each. It is offered once, after an update that brings spaces to a library already in use, and
/// stays in Edit spaces after that. Nothing is filed until the choices are saved.
struct NotebookSorting: Identifiable, Equatable {
    static let offeredKey = "grimoire.gallery.sortOffered"

    struct Entry: Identifiable, Equatable {
        let id: UUID
        let title: String
        let pageCount: Int
        let hasBook: Bool

        var detail: String {
            let pages = pageCount == 1 ? "1 page" : "\(pageCount) pages"
            return hasBook ? pages + " · notes beside a book" : pages
        }
    }

    let id = UUID()
    /// Most recently opened first, then the others by title.
    let entries: [Entry]
    private(set) var choices: [UUID: LibrarySpace] = [:]

    /// `stored` is this iPad's labels. A notebook that carries its own space, as one restored from
    /// a backup does, is already sorted. One whose space was removed here is not.
    init(notebooks: [NotebookSummary], stored: String, list: SpaceList, recent: [String]) {
        let labeled = LibrarySpace.decode(stored, in: list)
        var order: [UUID: Int] = [:]
        for (index, id) in recent.compactMap(UUID.init(uuidString:)).enumerated() where order[id] == nil { order[id] = index }
        entries = notebooks
            .filter { labeled[$0.id] == nil && $0.space.flatMap(list.space) == nil }
            .map { Entry(id: $0.id, title: $0.title, pageCount: $0.pageCount, hasBook: $0.bookID != nil) }
            .sorted { a, b in
                switch (order[a.id], order[b.id]) {
                case let (x?, y?): return x < y
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil):
                    let titles = a.title.localizedCaseInsensitiveCompare(b.title)
                    return titles == .orderedSame ? a.id.uuidString < b.id.uuidString : titles == .orderedAscending
                }
            }
    }

    static func == (a: Self, b: Self) -> Bool { a.entries == b.entries && a.choices == b.choices }

    /// Notebooks left without a choice. They stay under All.
    var remaining: Int { entries.count - choices.count }

    var progress: String {
        choices.isEmpty ? "None sorted yet" : "\(choices.count) of \(entries.count) sorted"
    }

    mutating func choose(_ space: LibrarySpace?, for id: UUID) {
        guard entries.contains(where: { $0.id == id }) else { return }
        choices[id] = space
    }

    /// Fills in the notebooks not chosen yet and leaves the rest alone.
    mutating func putRest(in space: LibrarySpace) {
        for entry in entries where choices[entry.id] == nil { choices[entry.id] = space }
    }

    /// Whether to show it by itself. A new library has nothing to sort: it holds only the notebook
    /// it starts with, and the welcome card has not been closed.
    static func offers(alreadyOffered: Bool, welcomed: Bool, notebooks: Int) -> Bool {
        !alreadyOffered && (welcomed || notebooks > 1)
    }
}
