import SwiftUI

// Opening what search and themes find (KAN-112, KAN-114), and changing themes across the library.
extension DomainWorkspace {
    /// Opens a search result at its place. Pages open at once; books and tables wait for the
    /// search sheet to close, so two sheets are never asked for together.
    func openSearchResult(_ hit: SearchResult) -> Bool {
        switch hit.item.target {
        case .page(let address, let layer):
            guard model.open(address.notebookID) else { return false }
            model.execute([.selectPage(address.pageID)])
            selected = layer
            if let line = hit.line { revealLine(line, on: address) }
            return true
        case .book(let link), .highlight(let link):
            afterSearch = { openBookHit(readingNotebook(for: link.bookID), link) }
            return true
        case .correspondence(let table, let entry):
            afterSearch = { correspondenceTable = table; correspondenceEntry = entry; showingCorrespondences = true }
            return true
        }
    }

    /// Brings a recognized line of handwriting into view on its page.
    func revealLine(_ line: RecognizedLine, on address: PageAddress) {
        DispatchQueue.main.async {
            guard model.document.id == address.notebookID, page.id == address.pageID,
                  let layer = page.layers.first(where: { $0.visible && [.ink, .vectorInk, .raster].contains($0.kind) }) ?? page.layers.first,
                  let bounds = VectorBounds([LassoPoint(x: line.x, y: line.y), LassoPoint(x: line.x + line.width, y: line.y + line.height)], padding: 8)
            else { return }
            objectFocus = CanvasObjectFocus(pageID: page.id, layerID: layer.id, bounds: bounds)
        }
    }

    /// Opens a page, book or highlight from a theme, once the themes sheet has closed.
    func openThemeItem(_ ref: ThemeRef) {
        afterSearch = {
            switch ref {
            case .page(let address):
                guard model.open(address.notebookID) else { statusAlert = true; return }
                library = false
                model.execute([.selectPage(address.pageID)])
            case .book(let id):
                let start = BookLibrary(notebooks: model.root).state(id).position ?? BookPosition(chapter: 0, block: 0, offset: 0)
                openBookHit(readingNotebook(for: id), BookLink(bookID: id, start: start, end: start))
            case .highlight(let book, let annotation):
                guard let mark = BookLibrary(notebooks: model.root).state(book).annotations.first(where: { $0.id == annotation }) else {
                    model.status = "This highlight is no longer in the book."
                    statusAlert = true
                    return
                }
                openBookHit(readingNotebook(for: book), BookLink(bookID: book, start: mark.start, end: mark.end, annotation: annotation))
            }
        }
        showingThemes = false
    }
}

extension Notification.Name {
    /// The themes in a book's saved state changed outside its reader; `userInfo["book"]` is its id (KAN-168).
    static let grimoireBookThemesChanged = Notification.Name("grimoire.book.themesChanged")
}

extension WorkspaceModel {
    struct ThemeChangeResult {
        var pages = TemplateUpdateResult()
        var books = 0
        var failed = 0
        var total: Int { pages.pages + books }
    }

    /// Changes the themes of pages, books and highlights. `refs` nil changes every one that
    /// carries `only`, as a rename or merge does. Pages change through the one page-edit path,
    /// copied first where they are saved on disk; books' reading state is rewritten in place, and
    /// a reader with the book open is told, so its next save keeps the change.
    func changeThemes(of refs: [ThemeRef]?, only: String? = nil,
                      _ change: @escaping @Sendable ([String]?) -> [String]?) async -> ThemeChangeResult {
        var result = ThemeChangeResult()
        var pages: [UUID: Set<UUID>] = [:]
        var bookLevel = Set<UUID>()
        var marks: [UUID: Set<UUID>] = [:]
        for ref in refs ?? [] {
            switch ref {
            case .page(let a): pages[a.notebookID, default: []].insert(a.pageID)
            case .book(let b): bookLevel.insert(b)
            case .highlight(let b, let h): marks[b, default: []].insert(h)
            }
        }
        let wanted = pages
        let everywhere = refs == nil
        func applies(_ themes: [String]?) -> Bool { only.map { Themes.contains(themes, $0) } ?? true }
        if everywhere || !pages.isEmpty {
            result.pages = await changePagesEverywhere(in: everywhere ? nil : Set(pages.keys)) { document in
                document.pages.compactMap { page in
                    guard everywhere || wanted[document.id]?.contains(page.id) == true,
                          only.map({ Themes.contains(page.tags, $0) }) ?? true else { return nil }
                    var next = page
                    next.tags = change(page.tags)
                    return next.tags == page.tags ? nil : next
                }
            }
        }
        let library = BookLibrary(notebooks: root)
        let bookIDs = everywhere ? library.ids() : Array(bookLevel.union(marks.keys))
        for id in bookIDs {
            var state = library.state(id)
            let before = state
            if everywhere || bookLevel.contains(id), applies(state.themes) { state.themes = change(state.themes) }
            for i in state.annotations.indices where everywhere || marks[id]?.contains(state.annotations[i].id) == true {
                if applies(state.annotations[i].themes) { state.annotations[i].themes = change(state.annotations[i].themes) }
            }
            if everywhere, var orphans = state.orphans {
                // A highlight waiting for its passage follows a rename too.
                for i in orphans.indices where applies(orphans[i].themes) { orphans[i].themes = change(orphans[i].themes) }
                state.orphans = orphans
            }
            guard state != before else { continue }
            do {
                try library.saveState(state, for: id)
                result.books += 1
                NotificationCenter.default.post(name: .grimoireBookThemesChanged, object: nil, userInfo: ["book": id])
            } catch { result.failed += 1 }
        }
        return result
    }

    /// Renames a theme everywhere, or merges it into another theme of that name. The rename is
    /// remembered, so a #theme written by hand follows it.
    func renameTheme(_ old: String, to new: String) async -> ThemeChangeResult {
        let store = ThemeStore(notebooks: root)
        var registry = store.load()
        registry.rename(old, to: new)
        try? store.save(registry)
        return await changeThemes(of: nil, only: old) { Themes.renaming(old, to: new, in: $0) }
    }

    func dismissSuggestion(_ name: String, in space: LibrarySpace?) {
        let store = ThemeStore(notebooks: root)
        var registry = store.load()
        registry.dismiss(name, in: space)
        try? store.save(registry)
    }
}
