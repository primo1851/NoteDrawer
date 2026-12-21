import Foundation

func notebookExportCompatibilityTest() {
    let stroke = VectorInkStroke(samples: [.init(x: 24, y: 32, radius: 3), .init(x: 90, y: 80, radius: 4)],
                                 rgba: [0, 0.25, 1, 0.75])
    let ink = try! JSONEncoder().encode(VectorInkArtwork(strokes: [stroke]))
    // The basic PaintView.Dab wire format is shared with the iPad renderer.
    let paint = Data(#"[{"center":[45,70],"radius":18,"alpha":0.7,"texture":0,"seed":1}]"#.utf8)
    let start = BookPosition(chapter: 1, block: 2, offset: 3)
    let end = BookPosition(chapter: 1, block: 2, offset: 15)
    let link = BookLink(bookID: UUID(), start: start, end: end, annotation: UUID())
    let quote = DomainLayer(name: "Quote", kind: .text, payload: Data("First\r\nSecond".utf8), bookLink: link)
    let secret = DomainLayer(name: "Private", kind: .text, payload: Data("Hidden".utf8))
    var page = DomainPage(name: "Study", width: 360, height: 504, printDPI: 150)
    page.layers = [
        DomainLayer(name: "Paint", kind: .raster, opacity: 0.5, payload: paint),
        DomainLayer(name: "Ink", kind: .vectorInk, payload: ink),
        DomainLayer(name: "Caption", kind: .text, payload: Data("![test](remote) 📚".utf8)),
        DomainLayer(name: "Sources", kind: .group, children: [quote]),
        DomainLayer(name: "Drafts", kind: .group, visible: false, children: [secret])
    ]
    let doc = DomainDocument(title: "Mixed media", pages: [page], selectedPageID: page.id)
    try! doc.validate()
    let editable = try! JSONEncoder().encode(doc)
    let decoded = try! JSONDecoder().decode(DomainDocument.self, from: editable)
    precondition(decoded == doc)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).grimoire")
    defer { try? FileManager.default.removeItem(at: folder) }
    let package = DomainPackage(root: folder)
    try! package.save(decoded)
    let restored = try! package.load()
    precondition(restored == doc)
    let proof = restored.pages[0]
    precondition(proof.rasterPixels == PagePixels(width: 750, height: 1050))
    let svg = String(decoding: try! VectorInkSVG.data(proof), as: UTF8.self)
    precondition(svg.contains("stroke-\(stroke.id)") && svg.contains("fill-opacity=\"0.75000\""))
    let md = NotebookMarkdown.text(page: proof, notebook: doc.id)
    precondition(md.contains("![Page artwork](assets/page.png)") && md.contains("> First\n> Second"))
    precondition(md.contains(AppRoute.page(notebook: doc.id, page: page.id).url.absoluteString))
    let passage = md.components(separatedBy: "[Open passage in Grimoire](").last!.prefix { $0 != ")" }
    guard let url = URL(string: String(passage)), case let .book(book?, locator, annotation, _)? = AppRoute(url: url) else {
        preconditionFailure("Missing passage URL")
    }
    precondition(BookLocator.link(book: book, loc: locator, annotation: annotation) == link)
    precondition(md.contains(#"\!\[test\]\(remote\) 📚"#) && !md.contains("Hidden"))
    var masked = proof
    masked.layers[3].clippedToBelow = true
    precondition(!NotebookMarkdown.text(page: masked, notebook: doc.id).contains("First"))
    precondition(try! package.load() == doc)
    print("PASS: mixed-media notebook round trip, ink SVG and linked Markdown")
}
