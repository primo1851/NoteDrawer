import Foundation

/// Fills Home's notebooks (KAN-130) off the main thread: open notebooks from memory, closed ones
/// from their summaries, and their books' progress. Only the featured notebook's book is read
/// whole, for its title and chapter, as the Library's Continue does.
@MainActor enum HomeLoader {
    static func load(model: WorkspaceModel, ids: [UUID], featured: UUID?) async -> [UUID: HomeNotebook] {
        let open = Dictionary(ids.compactMap { id in model.openDocument(id).map { (id, NotebookSummary($0)) } },
                              uniquingKeysWith: { first, _ in first })
        let packages = ids.filter { open[$0] == nil }.map { ($0, model.package($0)) }
        let books = BookLibrary(notebooks: model.root)
        return await Task.detached(priority: .userInitiated) { () -> [UUID: HomeNotebook] in
            var summaries = open
            for (id, package) in packages {
                guard !Task.isCancelled else { return [:] }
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
            return result
        }.value
    }
}
