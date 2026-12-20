import Foundation

// Phase 1 reading hardening: marks tied to their words and surroundings, found again after the
// text changes or orphaned, never attached to lookalike text.

private func para(_ text: String) -> BookBlock { BookBlock(kind: .paragraph, runs: [BookRun(text: text)]) }
private func pos(_ c: Int, _ b: Int, _ o: Int) -> BookPosition { BookPosition(chapter: c, block: b, offset: o) }

private func mark(_ book: ReflowBook, _ start: BookPosition, _ end: BookPosition, color: String = "#F3E2A6") -> BookAnnotation {
    let context = BookAnchoring.context(start: start, end: end, in: book)
    return BookAnnotation(style: .highlight, colorHex: color, start: start, end: end,
                          excerpt: book.excerpt(from: start, to: end), created: Date(timeIntervalSince1970: 1_700_000_000),
                          prefix: context?.prefix, suffix: context?.suffix)
}

func bookAnchoringTest() {
    // Chapter text: blocks joined by line breaks, positions both ways.
    let book = ReflowBook(title: "Anchors", author: "A. Writer", source: .epub, chapters: [
        BookChapter(title: "One", blocks: [para("The cat sat on the mat."), para("Then the cat sat on the mat again, said the owl.")]),
        BookChapter(title: "Two", blocks: [para("Night fell over the quiet harbour and the boats rocked gently in the swell."),
                                           para("A lamp was lit in the tower.")]),
    ])
    let text = ChapterText(book.chapters[0])
    precondition(text.starts == [0, 24])
    precondition(text.flat(pos(0, 1, 5)) == 29 && text.position(29, chapter: 0) == pos(0, 1, 5))
    precondition(text.position(23, chapter: 0) == pos(0, 0, 23), "the line break counts as the end of the block before")

    // Context is kept, and an unchanged book keeps every mark where it was.
    let second = mark(book, pos(0, 1, 9), pos(0, 1, 27)) // "cat sat on the mat" in the second paragraph
    precondition(second.excerpt == "cat sat on the mat" && second.prefix == "he cat sat on the mat.\nThen the ")
    let unchanged = BookAnchoring.reanchor([second], in: book)
    precondition(unchanged.kept == [second] && unchanged.orphans.isEmpty && unchanged.fuzzy == 0)

    // Text inserted before: the exact words are found, and the surroundings pick the second of
    // two identical passages.
    var edited = book
    edited.chapters[0].blocks.insert(para("A new opening line."), at: 0)
    let moved = BookAnchoring.reanchor([second], in: edited)
    precondition(moved.kept.count == 1 && moved.kept[0].anchor == nil)
    precondition(moved.kept[0].start == pos(0, 2, 9) && moved.kept[0].end == pos(0, 2, 27), "\(moved.kept[0].start)")

    // A word changed inside the passage: found between its surroundings, marked fuzzy.
    let harbour = mark(book, pos(1, 0, 0), pos(1, 0, 75))
    var reworded = book
    reworded.chapters[1].blocks[0] = para("Night fell over the quiet harbor and the boats rocked gently in the swell.")
    let fuzzy = BookAnchoring.reanchor([harbour], in: reworded)
    precondition(fuzzy.kept.count == 1 && fuzzy.kept[0].anchor == .fuzzy && fuzzy.fuzzy == 1)
    precondition(fuzzy.kept[0].excerpt == "Night fell over the quiet harbor and the boats rocked gently in the swell.")
    // Found again later, the corrected words now match exactly; it stays flagged as changed.
    let again = BookAnchoring.reanchor(fuzzy.kept, in: reworded)
    precondition(again.kept[0].anchor == .fuzzy && again.kept[0].start == fuzzy.kept[0].start)

    // Surroundings changed too: the words alone are found with fewer changes allowed.
    var rewritten = book
    rewritten.chapters[1].blocks = [para("Prologue."), para("Night fell over the quiet harbour and the boat rocked gently in the swell. Then morning.")]
    let alone = BookAnchoring.reanchor([harbour], in: rewritten)
    precondition(alone.kept.count == 1 && alone.kept[0].anchor == .fuzzy && alone.kept[0].start.block == 1)

    // Passage gone or rewritten past recognition: orphaned, never attached to lookalike text.
    var gone = book
    gone.chapters[1].blocks[0] = para("Day broke over a noisy port where ships lay still.")
    let orphaned = BookAnchoring.reanchor([harbour], in: gone)
    precondition(orphaned.kept.isEmpty && orphaned.orphans.count == 1 && orphaned.orphans[0].anchor == .orphaned)
    precondition(orphaned.orphans[0].excerpt == harbour.excerpt, "an orphan keeps its words")

    // Older marks without context get it from the book they were made in.
    var plain = second
    plain.prefix = nil; plain.suffix = nil
    precondition(BookAnchoring.withContext([plain], in: book)[0].prefix == second.prefix)
    let fromOld = BookAnchoring.reanchor([plain], from: book, in: edited)
    precondition(fromOld.kept[0].start == pos(0, 2, 9))

    // The earlier tests' legacy cases: a list item's old bullet, a symbol that became a picture.
    var listed = ReflowBook(title: "L", source: .epub, chapters: [BookChapter(title: "A", blocks: [para("x")])])
    var rose = BookBlock(kind: .listItem, runs: [BookRun(text: "Rose of the world")]); rose.marker = "•"
    listed.chapters[0].blocks = [rose]
    let bullet = BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: pos(0, 0, 2), end: pos(0, 0, 13),
                                excerpt: "• Rose of the", created: Date())
    let unbulleted = BookAnchoring.reanchor([bullet], in: listed)
    precondition(unbulleted.kept.first?.start == pos(0, 0, 0) && unbulleted.kept.first?.end == pos(0, 0, 11))
    let reread = ReflowBook(title: "PDF", source: .pdf, chapters: [BookChapter(title: "A", blocks: [
        para("Intro line."), para("the sign \u{FFFC} of Mars rules the house")])])
    let symbol = BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: pos(0, 0, 0), end: pos(0, 0, 30),
                                excerpt: "the sign \u{E001} of Mars rules the house", created: Date())
    let symbolMoved = BookAnchoring.reanchor([symbol], in: reread)
    precondition(symbolMoved.kept.first?.start == pos(0, 1, 0) && symbolMoved.kept.first?.anchor == .fuzzy)

    // Edit distance and best stretch.
    precondition(BookAnchoring.distance(Array("kitten"), Array("sitting")) == 3)
    let best = BookAnchoring.bestSubstring(Array("harbour"), in: Array("the quiet harbor and"), from: 0, to: 20)
    precondition(best?.start == 10 && best?.end == 16 && best?.distance == 1, "\(String(describing: best))")

    // Many marks across a long book re-anchor quickly after an edit near the start.
    var long = ReflowBook(title: "Long", source: .epub, chapters: (0..<20).map { c in
        BookChapter(title: "Chapter \(c)", blocks: (0..<60).map { b in
            para("Chapter \(c) paragraph \(b): the river ran past the mill, and the miller counted sacks numbered \(c * 1000 + b).")
        })
    })
    var many: [BookAnnotation] = []
    for c in 0..<20 { for b in stride(from: 0, to: 60, by: 1) where many.count < 1000 { many.append(mark(long, pos(c, b, 15), pos(c, b, 60))) } }
    long.chapters[0].blocks.insert(para("Inserted foreword."), at: 0)
    let clock = Date()
    let relinked = BookAnchoring.reanchor(many, in: long)
    let seconds = Date().timeIntervalSince(clock)
    precondition(relinked.orphans.isEmpty && relinked.kept.count == many.count, "\(relinked.orphans.count) orphaned")
    precondition(relinked.kept.allSatisfy { long.excerpt(from: $0.start, to: $0.end) == $0.excerpt })
    print("PASS: anchoring: context, position, exact with context, fuzzy between context, words alone, orphans, \(many.count) marks in \(String(format: "%.2f", seconds)) s")
}

func bookHighlightsExportTest() throws {
    var book = ReflowBook(title: "Herbal: \"Notes\"", author: "A. Herbalist", source: .pdf, chapters: [
        BookChapter(title: "Mugwort", blocks: [para("Mugwort is gathered at the full moon."), para("Dreams follow.")]),
        BookChapter(title: "", blocks: [para("Rosemary for remembrance, =SUM(A1) and more.")]),
    ])
    book.chapters[1].blocks[0].sourcePage = 12
    var first = mark(book, pos(0, 0, 0), pos(0, 0, 7))
    first.note = "Gather it **before** dawn.\nSecond line."
    first.modified = Date(timeIntervalSince1970: 1_700_000_500)
    var quote = mark(book, pos(1, 0, 0), pos(1, 0, 8), color: BookMarkColors.quote)
    quote.anchor = .fuzzy
    var under = mark(book, pos(0, 1, 0), pos(0, 1, 6))
    under.style = .underline
    var lost = mark(book, pos(0, 0, 8), pos(0, 0, 10))
    lost.excerpt = "words that are gone"
    lost.anchor = .orphaned
    let marks = [quote, first, under]
    let day = Date(timeIntervalSince1970: 1_765_000_000)

    // Markdown: front matter, chapters in reading order, notes, links back, no boilerplate.
    let md = BookHighlightsExport.markdown(book: book, marks: marks, orphans: [lost], obsidian: false, exported: day)
    precondition(md.hasPrefix("---\ntitle: \"Herbal: \\\"Notes\\\"\"\nauthor: \"A. Herbalist\"\ngrimoire_id: \(book.id.uuidString)\nsource: pdf\nhighlights: 3\n"), md)
    precondition(md.contains("## Mugwort\n\n> Mugwort\n\nGather it **before** dawn.\nSecond line.\n\n[Open in Grimoire](grimoire://book/"))
    precondition(md.contains("## Chapter 2\n\n> Rosemary\n\n[Open in Grimoire]") && md.contains("· p. 12 · Quote · text changed since marked"))
    precondition(md.contains("> Dreams\n\n[Open in Grimoire]") && md.contains("Underline"))
    precondition(md.contains("## Unanchored") && md.contains("> words that are gone"))
    precondition(!md.contains("Excerpt from") && md.range(of: "## Mugwort")!.lowerBound < md.range(of: "## Chapter 2")!.lowerBound)
    let obsidian = BookHighlightsExport.markdown(book: book, marks: marks, obsidian: true, exported: day)
    precondition(obsidian.contains(" ^h-" + BookHighlightsExport.shortID(first.id) + "\n") && obsidian.contains("tags: [book, highlights]"))

    // The deep link opens the passage.
    let link = BookLocator.url(book: book.id, start: first.start, end: first.end)
    guard case .book(let id?, let loc, _, _)? = AppRoute(url: link) else { preconditionFailure("\(link)") }
    precondition(BookLocator.link(book: id, loc: loc) == BookLink(bookID: book.id, start: first.start, end: first.end))
    precondition(BookLocator.decode("not-a-locator") == nil)
    guard case .book(let bareID?, let bareLoc, _, _)? = AppRoute(url: URL(string: "grimoire://book/\(book.id.uuidString)")!) else { preconditionFailure() }
    precondition(bareLoc == nil && BookLocator.link(book: bareID, loc: bareLoc).start == pos(0, 0, 0))

    // CSV: quoted cells, formulas defused, every mark including orphans.
    let csv = BookHighlightsExport.csv(book: book, marks: marks, orphans: [lost])
    let rows = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
    precondition(rows[0] == "Title,Author,Chapter,Page,Kind,Colour,Highlight,Note,Created,Status,Link")
    precondition(rows.count >= 5 && csv.contains("\"Herbal: \"\"Notes\"\"\"") && csv.contains(",Quote,Quote,") && csv.contains(",orphaned,"))
    precondition(BookHighlightsExport.cell("=SUM(A1)") == "'=SUM(A1)" && BookHighlightsExport.cell("a,b") == "\"a,b\"")

    // JSON (W3C Web Annotation) round trip is lossless, to the millisecond.
    let json = BookHighlightsExport.json(book: book, marks: marks, orphans: [lost], exported: day)
    let text = String(decoding: json, as: UTF8.self)
    precondition(text.contains("\"@context\" : \"http://www.w3.org/ns/anno.jsonld\"") && text.contains("\"TextQuoteSelector\""))
    let read = try BookHighlightsExport.read(json)
    precondition(read.bookID == book.id && read.title == book.title && read.marks.count == 4)
    func ms(_ d: Date?) -> Int? { d.map { Int(($0.timeIntervalSince1970 * 1000).rounded()) } }
    for original in marks + [lost] {
        guard let back = read.marks.first(where: { $0.id == original.id }) else { preconditionFailure("lost \(original.id)") }
        var a = original, b = back
        precondition(ms(a.created) == ms(b.created) && ms(a.modified) == ms(b.modified), "\(String(describing: ms(a.created))) \(String(describing: ms(b.created))) \(String(describing: ms(a.modified))) \(String(describing: ms(b.modified)))")
        a.created = b.created; a.modified = b.modified
        precondition(a == b, "\(a) != \(b)")
    }
    do { _ = try BookHighlightsExport.read(Data("{}".utf8)); preconditionFailure("junk accepted") } catch {}

    // Importing into a fresh state finds each mark again; re-importing replaces rather than duplicates.
    var fresh = BookState()
    let merged = BookHighlightsExport.merge(read.marks, into: fresh, book: book)
    precondition(merged.added == 3 && merged.orphaned == 1 && merged.state.annotations.count == 3 && merged.state.orphans?.count == 1)
    fresh = merged.state
    let again = BookHighlightsExport.merge(read.marks, into: fresh, book: book)
    precondition(again.state.annotations.count == 3 && again.state.orphans?.count == 1)
    // Into an edited copy of the book: found by words and surroundings.
    var edited = book
    edited.chapters[0].blocks.insert(para("A foreword."), at: 0)
    let moved = BookHighlightsExport.merge(read.marks, into: BookState(), book: edited)
    precondition(moved.state.annotations.first { $0.id == first.id }?.start == pos(0, 1, 0))

    // Colours: at least five to choose, named for VoiceOver.
    precondition(BookMarkColors.all.count >= 5 && BookMarkColors.name("#f3e2a6") == "Yellow" && BookMarkColors.name(BookMarkColors.quote) == "Quote")
    precondition(BookTypography.Theme.allCases.contains(.black) && BookTypography(theme: .black).dark == true)
    print("PASS: highlights export: Markdown with front matter and links, Obsidian block IDs, CSV, W3C JSON lossless round trip, import merge, deep links, colours, true black")
}

func bookDuplicatesTest() throws {
    precondition(BookDuplicates.normalized("  Cafe\u{301}: The  Novel! ") == "cafe the novel")
    precondition(BookDuplicates.similar("The Name of the Rose", "Umberto Eco", "The Name of the Rose.", "Umberto Eco"))
    precondition(BookDuplicates.similar("Moby Dick", nil, "Moby-Dik", "H. Melville"))
    precondition(!BookDuplicates.similar("Moby Dick", "Herman Melville", "Moby Dick", "Jane Austen"))
    precondition(!BookDuplicates.similar("Emma", nil, "Emily", nil) && BookDuplicates.similar("Emma", nil, "EMMA", nil))
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let library = BookLibrary(folder: root)
    let book = ReflowBook(title: "Herbal", author: "A. Herbalist", source: .epub, chapters: [BookChapter(title: "A", blocks: [para("Text.")])])
    try library.save(book, images: [:])
    try library.saveIdentity(BookIdentity(sha256: "abc123", title: book.title, author: book.author), for: book.id)
    precondition(library.book(withHash: "ABC123") == book.id && library.book(withHash: "other") == nil)
    precondition(library.similarBook(title: "herbal", author: "A Herbalist") == book.id)
    precondition(library.similarBook(title: "Bestiary", author: nil) == nil)
    precondition(library.similarBook(title: "Herbal", author: nil, excluding: book.id) == nil)
    // Orphans are stored with the book's state.
    var state = BookState()
    var orphan = BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: pos(0, 0, 0), end: pos(0, 0, 1), excerpt: "gone", created: Date())
    orphan.anchor = .orphaned
    state.orphans = [orphan]
    try library.saveState(state, for: book.id)
    precondition(library.state(book.id).orphans == [orphan])
    print("PASS: duplicate books: file hash, similar title and author, orphans saved with the book")
}

func pdfGeometryTest() {
    // A PDF with a broken crop box or image placement reports impossible numbers; the reflow
    // drops those pictures and lines instead of crashing the import.
    func figure(x: Double = 50, y: Double = 100, width: Double = 200) -> PDFFigure {
        PDFFigure(name: "f.png", page: 0, x: x, y: y, width: width, height: 150, pageWidth: 600, pageHeight: 800)
    }
    let figures = [figure(x: .nan), figure(y: .infinity), figure(width: 1e300), figure()]
    let lines = [PDFTextLine(text: "Hello", size: 12, x: 72, y: 300, width: 100, page: 0, pageWidth: 600, pageHeight: 800),
                 PDFTextLine(text: "Lost", size: 12, x: 72, y: .nan, width: 100, page: 0, pageWidth: 600, pageHeight: 800)]
    let kept = PDFReflow.keptFigures(figures, lines: lines)
    precondition(kept.count == 1 && kept[0].x == 50, "only the sound picture is kept: \(kept)")
    let chapters = PDFReflow.chapters(from: lines, figures: figures, title: "Odd")
    let text = chapters.flatMap(\.blocks).map(\.text).joined(separator: " ")
    precondition(text.contains("Hello") && !text.contains("Lost"), text)
    print("PASS: pdf geometry: odd numbers are dropped, text kept")
}

func unreadablePagesTest() {
    // A PDF with an unreadable page can still be imported without it; the person is told which pages were left out.
    precondition(UnreadablePages.note([]) == nil)
    precondition(UnreadablePages.note([7]) == "Page 7 could not be read and was left out.")
    precondition(UnreadablePages.note([3, 7]) == "Pages 3 and 7 could not be read and were left out.")
    precondition(UnreadablePages.note([2, 5, 9]) == "Pages 2, 5 and 9 could not be read and were left out.")
    precondition(UnreadablePages.note(Array(1...8)) == "Pages 1, 2, 3, 4, 5 and 3 more could not be read and were left out.")
    // Skipping is offered only while some page is still readable.
    precondition(UnreadablePages.canSkip(skipped: [4], total: 10))
    precondition(!UnreadablePages.canSkip(skipped: [1, 2], total: 2))
    precondition(!UnreadablePages.canSkip(skipped: [], total: 0))
    print("PASS: unreadable PDF pages are named and can be skipped")
}

func exportDestinationTest() {
    // After an export the toast names where it went, in the words the Files app uses.
    func url(_ path: String) -> URL { URL(fileURLWithPath: path) }
    precondition(ExportNaming.exportedMessage(to: url("/private/var/mobile/Containers/Shared/AppGroup/X/File Provider Storage/Notes/Herbarium.pdf")) == "Exported to Notes")
    precondition(ExportNaming.exportedMessage(to: url("/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Herbarium.pdf")) == "Exported to iCloud Drive")
    precondition(ExportNaming.exportedMessage(to: url("/private/var/mobile/Containers/Data/Application/X/Documents/Herbarium.pdf")) == "Exported to Grimoire")
    precondition(ExportNaming.exportedMessage(to: url("/private/var/mobile/Containers/Shared/AppGroup/X/File Provider Storage/Herbarium.pdf")) == "Exported to On My iPad")
    precondition(ExportNaming.exportedMessage(to: nil) == "Exported")
    print("PASS: the export toast names the destination folder")
}
