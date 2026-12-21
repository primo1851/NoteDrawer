import Foundation

/// A snapshot of the gallery labels, independent of open tabs, desks and folders.
/// A book follows its reading notebooks. Quoting it does not add it to another space.
struct LibraryScope: Hashable {
    static let all = LibraryScope(spaceName: "", spaceData: "{}", list: SpaceList())
    let space: LibrarySpace?
    private var members: Set<UUID>

    /// `spaceName` is the chosen space's key as stored; "" is All.
    init(spaceName: String, spaceData: String, list: SpaceList) {
        let selected = list.space(spaceName)
        space = selected
        members = selected.map { space in
            Set(LibrarySpace.decode(spaceData, in: list).compactMap { $0.value == space ? $0.key : nil })
        } ?? []
    }

    var includesCorrespondences: Bool { space == nil || space == .grimoire }

    func includes(_ id: UUID) -> Bool { space == nil || members.contains(id) }

    /// The same space plus the notebook being written in, so searching from a page never
    /// leaves that page out. All Library already covers it.
    func including(_ id: UUID?) -> LibraryScope {
        guard space != nil, let id else { return self }
        var copy = self
        copy.members.insert(id)
        return copy
    }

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

    /// Renames apply to the whole library, and so do suggestions dismissed in All Library.
    /// A suggestion dismissed inside a space is hidden only there.
    func registry(from stored: ThemeRegistry) -> ThemeRegistry {
        guard let space else { return stored }
        var copy = stored
        copy.dismissed = stored.dismissed + (stored.dismissedBySpace?[space.key] ?? [])
        return copy
    }
}
