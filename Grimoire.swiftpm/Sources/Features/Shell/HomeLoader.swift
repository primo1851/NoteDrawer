import Foundation

/// What Home shows once it has loaded.
struct HomeContents {
    var notebooks: [UUID: HomeNotebook] = [:]
    var deskPages: [HomeDeskPage] = []
}

/// Fills Home's notebooks (KAN-130) off the main thread: open notebooks from memory, closed ones
/// from their summaries, and their books' progress. Only the featured notebook's book is read
/// whole, for its title and chapter, as the Library's Continue does. `desk` lists the current
/// desk's pages, front first; the ones shown get their names.
@MainActor enum HomeLoader {
    static func load(model: WorkspaceModel, ids: [UUID], featured: UUID?, desk: [PageAddress]) async -> HomeContents {
        let open = Dictionary(ids.compactMap { id in model.openDocument(id).map { (id, NotebookSummary($0)) } },
                              uniquingKeysWith: { first, _ in first })
        let packages = ids.filter { open[$0] == nil }.map { ($0, model.package($0)) }
        let books = BookLibrary(notebooks: model.root)
        let deskNotebooks = Set(desk.map(\.notebookID))
        let openDocuments = Dictionary(uniqueKeysWithValues: deskNotebooks.compactMap { id in model.openDocument(id).map { (id, $0) } })
        let deskPackages = Dictionary(uniqueKeysWithValues: deskNotebooks.map { ($0, model.package($0)) })
        return await Task.detached(priority: .userInitiated) { () -> HomeContents in
            var summaries = open
            for (id, package) in packages {
                guard !Task.isCancelled else { return HomeContents() }
                if let summary = try? package.summary() { summaries[id] = summary }
            }
            let featuredBook = featured.flatMap { summaries[$0]?.bookID }
            var result: [UUID: HomeNotebook] = [:]
            for id in ids {
                guard let summary = summaries[id] else { continue }
                var notebook = HomeNotebook(id: id, title: summary.title, pageNumber: summary.selectedPageNumber,
                                            pageCount: summary.pageCount, bookID: summary.bookID, bookTitle: nil,
                                            chapter: nil, bookAvailable: false, progress: nil,
                                            hasCustomCover: summary.hasCustomCover)
                if let bookID = summary.bookID {
                    let state = books.state(bookID)
                    notebook.progress = state.progress
                    let isFeatured = id == featured && bookID == featuredBook
                    let book = isFeatured ? books.load(bookID) : nil
                    if let book {
                        let source = StudyResumeSummary(book: book, state: state)
                        notebook.bookTitle = source.title
                        notebook.chapter = source.chapter
                    }
                    // A featured book that will not load continues the writing instead.
                    notebook.bookAvailable = HomeNotebook.bookIsAvailable(
                        featured: isFeatured, loaded: book != nil,
                        fileExists: !isFeatured && FileManager.default.fileExists(
                            atPath: books.directory(bookID).appendingPathComponent("book.json").path))
                }
                result[id] = notebook
            }
            let pages = HomeDesk.pages(desk) { address in
                if let document = openDocuments[address.notebookID] { return HomeDeskPage(address.pageID, in: document) }
                return try? deskPackages[address.notebookID]?.deskPage(address.pageID)
            }
            return HomeContents(notebooks: result, deskPages: pages)
        }.value
    }
}
