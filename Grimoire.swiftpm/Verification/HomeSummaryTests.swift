import Foundation

/// Home's Continue, Recent subtitles and Pinned list (KAN-130), from plain notebook data.
func homeSummaryTest() throws {
    let notebook = UUID(), book = UUID()
    var herbal = HomeNotebook(id: notebook, title: "Herbal notes", pageNumber: 34, pageCount: 40,
                              bookID: book, bookTitle: "Culpeper's Complete Herbal", chapter: "Of Mugwort",
                              bookAvailable: true, progress: 0.41)
    precondition(HomeContinue.make(herbal) == .study(notebook: notebook, title: "Culpeper's Complete Herbal",
                                                     detail: "Of Mugwort", with: "with Herbal notes, page 34"))
    // A book whose file is gone, or never came down, continues the writing instead.
    herbal.bookAvailable = false
    precondition(HomeContinue.make(herbal) == .write(notebook: notebook, title: "Herbal notes", with: ", page 34"))
    var plain = HomeNotebook(id: notebook, title: "Moon journal", pageNumber: nil, pageCount: 0,
                             bookID: nil, bookTitle: nil, chapter: nil, bookAvailable: false, progress: nil)
    precondition(HomeContinue.make(plain) == .write(notebook: notebook, title: "Moon journal", with: ""))
    precondition(HomeContinue.make(nil) == .none)
    // A book with no title yet uses the notebook's.
    plain.bookID = book
    plain.bookAvailable = true
    precondition(HomeContinue.make(plain) == .study(notebook: notebook, title: "Moon journal", detail: nil, with: "with Moon journal"))

    herbal.bookAvailable = true
    precondition(HomeTile.subtitle(herbal) == "Book · 41% read")
    herbal.progress = nil
    precondition(HomeTile.subtitle(herbal) == "Book")
    plain.bookID = nil
    precondition(HomeTile.subtitle(plain) == "Notebook")

    let a = UUID(), b = UUID(), c = UUID(), gone = UUID()
    let stored = [a, gone, b, c].map(\.uuidString).joined(separator: ",")
    precondition(HomePinned.ids(stored: stored, recent: [c.uuidString], available: [a, b, c]) == [c, a, b])
    precondition(HomePinned.ids(stored: "", recent: [], available: [a]) == [])
    precondition(HomePinned.ids(stored: "nonsense, ,\(a.uuidString)", recent: [], available: [a]) == [a])
    let many = (0..<12).map { _ in UUID() }
    precondition(HomePinned.ids(stored: many.map(\.uuidString).joined(separator: ","), recent: [], available: many) == Array(many.prefix(8)))
    precondition(HomePinned.ids(stored: "\(a.uuidString),\(a.uuidString)", recent: [], available: [a]) == [a])
    // The featured book is read whole: a file that will not load is not available, whatever is on disk.
    precondition(!HomeNotebook.bookIsAvailable(featured: true, loaded: false, fileExists: true))
    precondition(HomeNotebook.bookIsAvailable(featured: true, loaded: true, fileExists: true))
    precondition(HomeNotebook.bookIsAvailable(featured: false, loaded: false, fileExists: true))
    precondition(!HomeNotebook.bookIsAvailable(featured: false, loaded: false, fileExists: false))
    print("PASS: Home summaries: Continue study or writing, tile subtitles and the Pinned list")
}
