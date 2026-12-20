import Foundation

/// KAN-82: highlight links name the highlight and the book file's hash; old links still open.
func deepLinkTest() {
    let book = UUID(), mark = UUID()
    let hash = String(repeating: "ab", count: 32)
    let start = BookPosition(chapter: 2, block: 5, offset: 10), end = BookPosition(chapter: 2, block: 5, offset: 40)

    // New links carry everything and read back exactly.
    let url = BookLocator.url(book: book, start: start, end: end, annotation: mark, sha256: hash.uppercased())
    guard case .book(let id, let loc, let annotation, let sha256)? = AppRoute(url: url) else { preconditionFailure("\(url)") }
    precondition(id == book && annotation == mark && sha256 == hash, "\(url)")
    precondition(BookLocator.link(book: book, loc: loc, annotation: annotation) == BookLink(bookID: book, start: start, end: end, annotation: mark))
    precondition(url.absoluteString.hasPrefix("grimoire://book/\(book.uuidString)?loc="), "the old part stays first")

    // Old links, made before KAN-82, still parse the same way.
    let old = URL(string: "grimoire://book/\(book.uuidString)?loc=\(BookLocator.encode(start: start, end: end))")!
    guard case .book(let oldID, let oldLoc, let none, let noHash)? = AppRoute(url: old) else { preconditionFailure() }
    precondition(oldID == book && none == nil && noHash == nil && BookLocator.decode(oldLoc ?? "")! == (start, end))

    // A link may name the book by its hash alone; a bad hash or annotation is ignored or refused.
    guard case .book(nil, nil, nil, hash?)? = AppRoute(url: URL(string: "grimoire://book/\(hash)")!) else { preconditionFailure() }
    precondition(AppRoute(url: URL(string: "grimoire://book/not-a-hash")!) == nil)
    guard case .book(book?, _, nil, nil)? = AppRoute(url: URL(string: "grimoire://book/\(book.uuidString)?annotation=x&sha256=12")!) else { preconditionFailure() }
    precondition(AppRoute(url: AppRoute.book(id: nil, loc: nil, sha256: hash).url) == .book(id: nil, loc: nil, sha256: hash))

    // The book a link means: by id, or else the copy imported again from the same file.
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("deeplink-\(UUID().uuidString)")
    let library = BookLibrary(folder: folder)
    let again = UUID()
    try! FileManager.default.createDirectory(at: library.directory(again), withIntermediateDirectories: true)
    try! Data("{}".utf8).write(to: library.directory(again).appendingPathComponent("book.json"))
    try! library.saveIdentity(BookIdentity(sha256: hash, title: "T", author: nil), for: again)
    precondition(BookLocator.resolve(id: book, sha256: hash, in: library) == again, "a re-imported book is found by its hash")
    precondition(BookLocator.resolve(id: again, sha256: nil, in: library) == again)
    precondition(BookLocator.resolve(id: book, sha256: nil, in: library) == nil)
    precondition(BookLocator.resolve(id: nil, sha256: String(repeating: "cd", count: 32), in: library) == nil)
    try? FileManager.default.removeItem(at: folder)

    // The highlight is found where it is now, not where the link was written.
    let moved = BookPosition(chapter: 3, block: 1, offset: 0), movedEnd = BookPosition(chapter: 3, block: 1, offset: 30)
    var current = BookAnnotation(id: mark, style: .highlight, colorHex: "#F3E2A6", start: moved, end: movedEnd, excerpt: "x", created: Date())
    let link = BookLink(bookID: book, start: start, end: end, annotation: mark)
    let found = BookLocator.target(link, in: [current])
    precondition(found.start == moved && found.end == movedEnd && found.mark?.id == mark)
    current.anchor = .orphaned
    precondition(BookLocator.target(link, in: [current]).start == start && BookLocator.target(link, in: [current]).mark == nil)
    precondition(BookLocator.target(link, in: []).start == start)

    // Exports put the highlight and the hash in each link.
    let markdown = String(decoding: BookHighlightsExport.data(.markdown, book: sampleBookForLinks(book), marks: [
        BookAnnotation(id: mark, style: .highlight, colorHex: "#F3E2A6", start: BookPosition(chapter: 0, block: 0, offset: 0),
                       end: BookPosition(chapter: 0, block: 0, offset: 4), excerpt: "Some", created: Date())], sha256: hash), as: UTF8.self)
    precondition(markdown.contains("annotation=\(mark.uuidString)") && markdown.contains("sha256=\(hash)"), markdown)
    print("PASS: highlight links name the highlight and the book's hash, and old links still open")
}

private func sampleBookForLinks(_ id: UUID) -> ReflowBook {
    var book = ReflowBook(title: "Sample", source: .epub, chapters: [
        BookChapter(title: "One", blocks: [BookBlock(kind: .paragraph, runs: [BookRun(text: "Some words here.")])])])
    book.id = id
    return book
}
