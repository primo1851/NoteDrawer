import Foundation

/// KAN-72: page numbers that do not depend on the type. A location every 1,500 characters stays
/// the same at any font size or margin, and an EPUB's printed page list is read from its
/// navigation document, or else from its NCX, to the character where each page begins.
func pageListTest() {
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Verification/Fixtures/PageList")
    func load(_ name: String) -> ReflowBook {
        let data = try! Data(contentsOf: folder.appendingPathComponent(name))
        let zip = try! ZipIndex(data)
        return try! EPUBImport.book(title: "Fallback", names: zip.names) { try zip.read($0) { _, _ in nil } }.book
    }
    for name in ["nav-page-list.epub", "ncx-page-list.epub"] {
        let book = load(name)
        let list = book.pageList ?? []
        // The link to a missing file is dropped; the rest keep their order.
        precondition(list.map(\.label) == ["1", "2", "iii"], "\(name): \(list.map(\.label))")
        precondition(list[0].position == BookPosition(chapter: 0, block: 1, offset: 0), "\(name): \(list[0].position)")
        let second = list[1].position
        let paragraph = book.chapters[0].blocks[1].text
        precondition(second.chapter == 0 && second.block == 1 && paragraph.dropFirst(second.offset).hasPrefix("Nothing moved"), "\(name): \(second) in \(paragraph)")
        precondition(list[2].position == BookPosition(chapter: 1, block: 0, offset: 0))
        precondition(book.printedPage(at: BookPosition(chapter: 0, block: 0, offset: 3)) == nil, "before the first page")
        precondition(book.printedPage(at: BookPosition(chapter: 0, block: 1, offset: 5)) == "1")
        precondition(book.printedPage(at: BookPosition(chapter: 0, block: 2, offset: 0)) == "2")
        precondition(book.printedPage(at: BookPosition(chapter: 1, block: 1, offset: 9)) == "iii")
        precondition(book.printedPageStart("III") == list[2].position)
        precondition(book.valid)
    }

    // Cleaning: whitespace folded, empty and overlong labels dropped, nothing going backwards.
    let at = { (b: Int) in BookPosition(chapter: 0, block: b, offset: 0) }
    let cleaned = BookPageLabel.cleaned([
        BookPageLabel(label: " 4 \n", position: at(1)), BookPageLabel(label: "", position: at(2)),
        BookPageLabel(label: String(repeating: "x", count: 40), position: at(3)), BookPageLabel(label: "2", position: at(0)),
        BookPageLabel(label: "5", position: at(1)), BookPageLabel(label: "6", position: at(4)),
    ])
    precondition(cleaned.map(\.label) == ["5", "6"], "\(cleaned.map(\.label))")

    // A book saved before page lists still opens.
    var plain = load("nav-page-list.epub")
    plain.pageList = nil
    let encoded = try! JSONEncoder().encode(plain)
    precondition(!String(data: encoded, encoding: .utf8)!.contains("pageList"))
    precondition(try! JSONDecoder().decode(ReflowBook.self, from: encoded) == plain)

    // Locations: the same at any type size, since they count characters, not screen pages.
    let book = BookBenchmarkFixture.book(chapters: 3, blocks: 40)
    let progress = BookProgress(book)
    precondition(progress.locations == (progress.total + 1499) / 1500)
    let place = BookPosition(chapter: 1, block: 17, offset: 30)
    var small = BookTypography(); small.size = 14; small.margin = 24
    var large = BookTypography(); large.size = 28; large.margin = 80
    let keys = [small, large].map { BookPageMap.key(book: book, typography: $0, textWidth: 600, pageWidth: 700, pageHeight: 900, columns: 1) }
    precondition(keys[0] != keys[1], "the screen pages do change")
    let location = progress.location(at: place, in: book)
    precondition(location == progress.characters(at: place, in: book) / 1500 + 1 && location > 1)
    precondition(BookProgress(book).location(at: place, in: book) == location)
    for n in [1, 2, location, progress.locations] {
        let start = progress.position(ofLocation: n, in: book)
        precondition(progress.location(at: start, in: book) == n, "location \(n) starts at \(start), which reads as \(progress.location(at: start, in: book))")
    }
    precondition(progress.location(at: BookPosition(chapter: 0, block: 0, offset: 0), in: book) == 1)
    print("pageListTest passed")
}

/// KAN-170: Go to page takes the screen's page or the printed book's, whichever is asked for.
func goToPrintedPageTest() {
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Verification/Fixtures/PageList")
    let zip = try! ZipIndex(Data(contentsOf: folder.appendingPathComponent("nav-page-list.epub")))
    let book = try! EPUBImport.book(title: "Fallback", names: zip.names) { try zip.read($0) { _, _ in nil } }.book
    var plain = book; plain.pageList = nil
    var empty = book; empty.pageList = []

    // What is offered: the screen page once counted, and the printed one where the book lists it.
    precondition(PageNumbering.offered(by: book, screenPages: true) == [.screen, .printed])
    precondition(PageNumbering.offered(by: book, screenPages: false) == [.printed], "scrolling still reaches a printed page")
    precondition(PageNumbering.offered(by: plain, screenPages: true) == [.screen], "a book without printed pages is as it was")
    precondition(PageNumbering.offered(by: plain, screenPages: false).isEmpty && PageNumbering.offered(by: empty, screenPages: false).isEmpty)
    // The last choice is kept while the book offers it.
    precondition(PageNumbering.choice("printed", from: [.screen, .printed]) == .printed)
    precondition(PageNumbering.choice("printed", from: [.screen]) == .screen && PageNumbering.choice("screen", from: [.printed]) == .printed)
    precondition(PageNumbering.choice("", from: [.screen, .printed]) == .screen && PageNumbering.choice("screen", from: []) == nil)

    // The number typed: a printed page by its label, Roman numerals in either case.
    let list = book.pageList!
    precondition(book.printedPageStart(" iii ") == list[2].position && book.printedPageStart("III") == list[2].position)
    precondition(book.printedPageStart("2") == list[1].position && book.printedPageStart("3") == nil)
    precondition(book.printedPageStart("") == nil && plain.printedPageStart("1") == nil)
    // A label that says "page" is found by its number, and a full-width or "p." number too.
    var worded = book
    worded.pageList = [BookPageLabel(label: "Page xii", position: list[0].position), BookPageLabel(label: "p. 7", position: list[1].position)]
    precondition(worded.printedPageStart("XII") == list[0].position && worded.printedPageStart("7") == list[1].position)
    precondition(book.printedPageStart("p. 2") == list[1].position && book.printedPageStart("page iii") == list[2].position)
    // How far the numbers go, beside the field.
    precondition(book.printedPageSpan == "1 to iii" && plain.printedPageSpan == nil && empty.printedPageSpan == nil, book.printedPageSpan ?? "none")
    var single = book; single.pageList = [list[0]]
    precondition(single.printedPageSpan == "1")
    print("PASS: KAN-170 Go to page: the screen's page or the printed book's, Roman numerals too, paged or scrolling")
}
