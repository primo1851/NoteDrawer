import Foundation

/// A snapshot of the gallery labels, independent of open tabs, desks and folders.
/// A book follows its reading notebooks. Quoting it does not add it to another space.
struct LibraryScope: Hashable {
    static let all = LibraryScope(spaceName: "", spaceData: "{}")
    let space: LibrarySpace?
    private let members: Set<UUID>

    init(spaceName: String, spaceData: String) {
        let selected = LibrarySpace(rawValue: spaceName)
        space = selected
        members = selected.map { space in
            Set(LibrarySpace.decode(spaceData).compactMap { $0.value == space ? $0.key : nil })
        } ?? []
    }

    var includesCorrespondences: Bool { space == nil || space == .grimoire }

    func includes(_ id: UUID) -> Bool { space == nil || members.contains(id) }

    /// Filter before opening packages so unreadable notebooks outside this space
    /// do not influence counts. Include unattached books only in All Library.
    func visit(notebooks root: URL, current: DomainDocument, others: [UUID],
               notebook: (DomainDocument) -> Void,
               book: (ReflowBook, BookState) -> Void) -> Int {
        var unreadable = 0
        var attached = Set<UUID>()
        func add(_ doc: DomainDocument) {
            if let id = doc.bookID { attached.insert(id) }
            notebook(doc)
        }
        if includes(current.id) { add(current) }
        for id in others where id != current.id && includes(id) {
            do {
                let doc = try DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire")).load()
                guard doc.id == id else { unreadable += 1; continue }
                add(doc)
            } catch { unreadable += 1 }
        }
        let books = BookLibrary(notebooks: root)
        for id in books.ids() where space == nil || attached.contains(id) {
            guard let loaded = books.load(id), loaded.id == id else { unreadable += 1; continue }
            book(loaded, books.state(id))
        }
        return unreadable
    }

    /// Renames apply to the whole library. Suggestions keep a separate dismissal
    /// history in each space, including the original history for All Library.
    func registry(from stored: ThemeRegistry) -> ThemeRegistry {
        guard let space else { return stored }
        var copy = stored
        copy.dismissed = stored.dismissedBySpace?[space.rawValue] ?? []
        return copy
    }
}
