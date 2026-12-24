import Foundation

private func scratch() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString)", isDirectory: true) }
private func scanned(_ bytes: Data) -> DomainPage {
    try! ScanFiling.page(pdf: bytes, item: ScanItem(version: .init(file: "a.jpg", width: 1480, height: 2100)))
}

func pageStorageTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root.appendingPathComponent("n.grimoire"))
    let pdfs = root.appendingPathComponent("n.grimoire/pdf-assets")
    var doc = DomainDocument()
    doc.pages = (0..<100).map { i in var p = DomainPage(); p.pdfBackground = Data(repeating: UInt8(i), count: 1_000_000); return p } + [DomainPage()]
    doc.revision = 1
    try package.save(doc)
    // Comparing with the state before a stroke doesn't read the images: same storage is the same image.
    var history = try DomainHistory(document: doc)
    let last = doc.pages[100].id
    func time(_ f: () throws -> Void) rethrows -> UInt64 { let t = DispatchTime.now().uptimeNanoseconds; for _ in 0..<10 { try f() }; return DispatchTime.now().uptimeNanoseconds - t }
    var other = doc; other.pages[100].layers.append(DomainLayer(name: "Ink", kind: .ink))
    let bytes = time { precondition(other != doc) }, strokes = try time { try history.execute([.addLayer(last, DomainLayer(name: "Ink", kind: .ink))]) }
    precondition(strokes * 3 < bytes, "a stroke must not compare every scan")
    var copy = doc.pages[3]; copy.pdfBackground = Data(repeating: 3, count: 1_000_000)
    precondition(copy.matches(doc.pages[3]) && doc.matches(doc) && !other.matches(doc))
    copy.pdfBackground?[999_999] = 0
    precondition(!copy.matches(doc.pages[3]))
    // Saving a stroke doesn't read another page's image: a changed file would get a second one beside it.
    // One that went missing is written again, because its bytes are still in memory.
    func image(_ page: Int) -> URL { pdfs.appendingPathComponent(doc.pages[page].id.uuidString + ".pdf") }
    try Data("changed".utf8).write(to: image(3))
    try FileManager.default.removeItem(at: image(4))
    try package.save(history.document)
    precondition(try! FileManager.default.contentsOfDirectory(atPath: pdfs.path).count == 100)
    precondition(try! Data(contentsOf: image(4)) == doc.pages[4].pdfBackground)
    print("PASS: a stroke and its save leave the images of other pages alone, with 100 of them in the notebook")
}

func deletedScanSpaceTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    var doc = DomainDocument()
    var paper = DomainPage(); paper.paperBackground = Data(repeating: 9, count: 5_000)
    doc.pages = [scanned(Data(repeating: 1, count: 10_000)), scanned(Data(repeating: 2, count: 20_000)), paper]
    doc.revision = 1
    try package.save(doc)
    precondition(package.usage().current > 35_000 && package.usage().history == 0)
    var history = try DomainHistory(document: doc)
    try history.execute([.removePages([doc.pages[1].id])])
    try package.save(history.document)
    precondition(package.usage().history >= 20_000)
    // Version history still opens the deleted scan until the history is cleared.
    precondition(try! package.readRevision(1).pages[1].pdfBackground?.count == 20_000)
    let later = Date().addingTimeInterval(3600)
    precondition(try! package.removeOldRevisions(now: later) >= 20_000)
    precondition(package.usage().history == 0)
    let left = try package.load()
    precondition(left.pages[0].pdfBackground?.count == 10_000 && left.pages[1].paperBackground?.count == 5_000)
    // While any version left can't be read, no picture is removed.
    history = try DomainHistory(document: left)
    try history.execute([.removePages([left.pages[0].id])])
    try package.save(history.document)
    try Data("broken".utf8).write(to: root.appendingPathComponent("revisions/99.json"))
    try package.removeOldRevisions(now: later)
    precondition(try! FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("pdf-assets").path).count == 1)
    print("PASS: clearing the history frees the scans of deleted pages and keeps every image still in use")
}

func scanRulesTest() throws {
    let bytes = Data(repeating: 7, count: 3_000)
    var dotted = DomainPage(); dotted.paperStyle = "Dotted"; dotted.paperSpacing = 14
    let scan = scanned(bytes)
    var doc = DomainDocument(); doc.pages = [dotted, scan, scanned(bytes)]; doc.selectedPageID = scan.id
    // Notebook paper, setups and templates pass scans by.
    var history = try DomainHistory(document: doc)
    try history.execute([.setNotebookPaper(Data([1, 2]))])
    precondition(history.document.pages.map { $0.paperBackground?.count } == [2, nil, nil])
    try history.execute([.setNotebookPaper(nil)])
    precondition(history.document.pages[1] == scan)
    var written = scan
    let setup = ManuscriptSetup(name: "Blackletter", page: dotted, pen: nil, color: nil)
    setup.apply(to: &written)
    precondition(written.paperStyle == nil && written.layers.count == 2 && written.pdfBackground == bytes)
    precondition(PageTemplate(name: "T", collection: "Work", from: scan).page.scan == nil)
    var template = PageTemplate(name: "T", collection: "Work", from: dotted)
    var fromTemplate = scan; fromTemplate.templateID = template.id; template.page.paperBackground = Data([1])
    let context = TemplateContext(date: Date(), dateText: "", timeText: "", weekdayText: "", pageNumber: 1, notebook: "")
    let updated = template.updating(fromTemplate, context: context)
    precondition(updated.paperStyle == nil && updated.paperBackground == nil && updated.scan == scan.scan)
    // It can't be made longer, and says why. The mark doesn't make its handwriting count as changed.
    do { _ = try scan.extended(by: 100, imageSizes: [:]); preconditionFailure("it grew") } catch { precondition(error as? EndlessPage.Refusal == .scannedPage) }
    var unmarked = scan; unmarked.scan = nil
    precondition(try! scan.recognitionBytes() == unmarked.recognitionBytes())
    // A new page after scans takes the last real paper, or the notebook's defaults.
    precondition(doc.newPage(following: doc.pages[2], layers: []).page.paperStyle == "Dotted")
    precondition(doc.newPage(following: doc.pages[2], layers: []).page.scan == nil)
    var only = DomainDocument(); only.pages = [scan]; only.newPageFormat = NotebookPageFormat(size: .a5)
    let after = only.newPage(following: scan, layers: []).page
    precondition(after.paperStyle == nil && after.pdfBackground == nil && NotebookPageFormat.matching(after)?.size == .a5)
    // Scans among a book's pages don't shift its page numbers.
    var printed = DomainPage(); printed.pdfBackground = Data([1])
    var book = DomainDocument(); book.pages = [scan, printed]
    precondition(NotebookBook.pdfPages(book) == [printed.id] && NotebookBook.sourcePage(of: printed.id, in: book) == 1)
    precondition(NotebookBook.sourcePage(of: scan.id, in: book) == nil && NotebookBook.pdfPages(only).isEmpty)
    // A page saved before scans existed reads and writes the same.
    let old = try JSONEncoder().encode(DomainPage())
    precondition(!String(decoding: old, as: UTF8.self).contains("\"scan\""))
    // Saved, reloaded, backed up and restored.
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let library = root.appendingPathComponent("a"), second = root.appendingPathComponent("b"), backup = root.appendingPathComponent("backup")
    for url in [library, second] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    doc.revision = 1
    try DomainPackage(root: library.appendingPathComponent(doc.id.uuidString + ".grimoire")).save(doc)
    try PortableBackup.make(at: backup, notebooks: library, archives: root.appendingPathComponent("x"), brushes: root.appendingPathComponent("y"))
    _ = try PortableBackup.restore(from: backup, notebooks: second, archives: root.appendingPathComponent("x"), brushes: root.appendingPathComponent("y"))
    let restored = try DomainPackage(root: second.appendingPathComponent(doc.id.uuidString + ".grimoire")).load()
    precondition(restored.pages[1].scan == scan.scan && restored.pages[1].pdfBackground == bytes)
    print("PASS: scans survive notebook paper, setups, templates, save, backup and restore, and don't count as book pages")
}

func scanItemTest() throws {
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }
    let mm = 72 / 25.4
    var tall = ScanItem(version: .init(file: "a.jpg", width: 3000, height: 4200))
    precondition(near(tall.pageSize.width, 148 * mm) && near(tall.pageSize.height, 207.2 * mm))
    precondition(tall.pixels.width == 1748 && tall.pixels.height == 2447, "300 dots per inch at most")
    precondition(!tall.canSplit && tall.split() == [tall])
    tall.paper = .a4; precondition(near(tall.pageSize.width, 210 * mm))
    tall.paper = .letter; precondition(near(tall.pageSize.width, 612))
    let small = ScanItem(version: .init(file: "a.jpg", width: 740, height: 1050))
    precondition(small.pixels.width == 740 && small.pixels.height == 1050, "never enlarged")
    // A PDF page keeps its own size until a paper is chosen.
    var pdf = ScanItem(kind: .pdf, version: .init(file: "a.pdf", width: 595, height: 842), paper: .file)
    precondition(pdf.pageSize == (595, 842))
    pdf.paper = .a5; precondition(near(pdf.pageSize.width, 148 * mm))
    // An open notebook: left page first, whichever way the photo lies.
    var spread = ScanItem(version: .init(file: "s.jpg", width: 4200, height: 3000))
    precondition(near(spread.pageSize.height, 148 * mm) && spread.canSplit)
    let halves = spread.split()
    precondition(halves.map(\.crop) == [.init(width: 0.5), .init(x: 0.5, width: 0.5)] && Set(halves.map(\.id)).count == 2)
    precondition(halves[0].shown == (2100, 3000) && near(halves[0].pageSize.width, 148 * mm) && !halves[0].canSplit)
    spread.version = .init(file: "s.jpg", width: 3000, height: 4200)
    spread.turn()
    precondition(spread.shown == (4200, 3000) && spread.split()[0].crop == .init(y: 0.5, height: 0.5), "turned clockwise, the foot is on the left")
    spread.turn(); spread.turn()
    precondition(spread.split()[0].crop == .init(height: 0.5))
    var turned = halves[1]; for _ in 0..<4 { turned.turn() }
    precondition(turned == halves[1])
    // The whole photo and back; a split is undone, because it was of the other picture.
    var photo = ScanItem(version: .init(file: "straight.jpg", width: 1000, height: 1400), whole: .init(file: "whole.jpg", width: 4000, height: 3000))
    photo.useWhole(true); precondition(photo.shown == (4000, 3000) && photo.source.file == "whole.jpg")
    photo = photo.split()[1]; photo.useWhole(false)
    precondition(photo.shown == (1000, 1400) && photo.crop == .init())
    // A strip far too long for a page is refused instead of breaking the notebook.
    let strip = ScanItem(version: .init(file: "r.jpg", width: 1, height: 9000))
    precondition((try? ScanFiling.page(pdf: Data([1]), item: strip)) == nil)
    print("PASS: scanned pages: paper size without stretching, 300 dpi at most, turning, splitting and the whole photo")
}
