import Foundation

/// KAN-169: the printed words of PDFs written on are found by search, and each page is read once.
func printedTextTest() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("printed-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let notebooks = root.appendingPathComponent("notebooks"), store = PrintedTextStore(root: root.appendingPathComponent("cache"))
    // A stand-in for a PDF page: the text it prints is its bytes, and "scan" prints none.
    func pdf(_ text: String) -> Data { Data(text.utf8) }
    var reads = 0
    let extract: (Data) -> String? = { data in
        reads += 1
        let text = String(decoding: data, as: UTF8.self)
        return text == "scan" ? nil : text
    }
    var doc = DomainDocument(); doc.title = "Handout"
    doc.pages = ["Mugwort grows by the river", "scan", "Vervain #tea and mug-\nwort"].enumerated().map { n, text in
        var p = DomainPage(); p.name = "Page \(n + 1)"; p.pdfBackground = pdf(text); return p
    }
    var own = DomainPage(); own.name = "My notes"; doc.pages.append(own)
    let package = DomainPackage(root: notebooks.appendingPathComponent(doc.id.uuidString + ".grimoire"))
    try FileManager.default.createDirectory(at: notebooks, withIntermediateDirectories: true)
    try package.save(doc)

    func read(stop: () -> Bool) -> Int { try! store.read(doc, stop: stop, extract: extract) }
    func build() -> (items: [SearchItem], unreadable: Int, readers: [UUID: Set<UUID>], unread: [PageAddress], unreadPrint: [UUID]) {
        UnifiedCorpus.build(notebooks: notebooks, current: DomainDocument(), others: [doc.id], printed: store) { _ in nil }
    }
    // Pages only: the starter correspondences have a Mugwort of their own.
    func titles(_ query: String, _ items: [SearchItem]) -> [String] {
        SearchIndex(items.filter { $0.kind == .page }).search(SearchQuery(query)).map(\.item.title).sorted()
    }
    // A PDF imported earlier: search opens at once and says what is still to read.
    var built = build()
    precondition(built.unreadPrint == [doc.id] && titles("mugwort", built.items).isEmpty && reads == 0)

    // Reading can be stopped, and keeps the pages it did.
    precondition(read { reads == 1 } == 1 && reads == 1)
    built = build()
    precondition(built.unreadPrint == [doc.id] && titles("river", built.items) == ["Page 1"])
    precondition(read { false } == 2 && reads == 3)
    built = build()
    precondition(built.unreadPrint.isEmpty, "a scan with no text is read once and skipped")
    precondition(titles("mugwort", built.items) == ["Page 1", "Page 3"], "a word split at a line's end is one word: \(titles("mugwort", built.items))")
    precondition(read { false } == 0 && reads == 3, "nothing is read twice")

    // The result opens the page and says the word is printed, not handwritten.
    let hit = SearchIndex(built.items).search(SearchQuery("river"))[0]
    guard case .page(let address, let layer) = hit.item.target else { preconditionFailure() }
    precondition(address == PageAddress(notebookID: doc.id, pageID: doc.pages[0].id) && layer == nil)
    precondition(hit.printed && !hit.alternativeOnly && hit.line == nil && hit.snippet == "Mugwort grows by the river", hit.snippet)
    precondition(built.items.allSatisfy { $0.themes.isEmpty }, "a printed #word is no theme")
    // My own words on the page count first.
    var both = doc; var note = DomainLayer(name: "Note", kind: .text); note.payload = Data("mugwort, dried".utf8)
    both.pages[0].layers.append(note)
    let mine = SearchIndex(UnifiedCorpus.items(notebook: both, recognition: [:], printed: store.texts(of: both))).search(SearchQuery("mugwort"))
    precondition(mine.first { $0.item.title == "Page 1" }.map { !$0.printed && $0.snippet == "mugwort, dried" } == true)

    // A page whose PDF was replaced is read again; the others are not.
    doc.pages[0].pdfBackground = pdf("Yarrow stalks"); doc.revision += 1
    try package.save(doc)
    precondition(store.unread(in: doc) == [doc.pages[0].id])
    precondition(read { false } == 1 && reads == 4)
    built = build()
    precondition(titles("yarrow", built.items) == ["Page 1"] && titles("river", built.items).isEmpty)

    // Text as a PDF gives it: joined letters, split words and very long pages.
    precondition(PrintedText.clean("the \u{FB01}re of trans\u{00AD}\nformation\n\n  Mother-\nRight ") == "the fire of transformation Mother- Right",
                 PrintedText.clean("the \u{FB01}re of trans\u{00AD}\nformation\n\n  Mother-\nRight "))
    precondition(PrintedText.clean(String(repeating: "ab ", count: 20_000)).count <= PrintedText.maxLength)

    // The kept text of a deleted notebook goes, and a damaged file is only read again.
    let gone = DomainDocument()
    store.prune(keeping: [gone.id])
    precondition(store.unread(in: doc).count == 3, "pruned")
    _ = try store.read(doc, stop: { false }, extract: extract)
    let file = try FileManager.default.contentsOfDirectory(at: store.root, includingPropertiesForKeys: nil)[0]
    try Data("not json".utf8).write(to: file)
    precondition(store.texts(of: doc).isEmpty && store.unread(in: doc).count == 3)
    print("PASS: KAN-169 printed PDF text: found, marked as printed, read once a page, stoppable, scans skipped, split words joined")
}
