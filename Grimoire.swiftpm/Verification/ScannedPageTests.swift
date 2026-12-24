import Foundation

private func scratch() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString)", isDirectory: true) }
private func scanned(_ bytes: Data) -> DomainPage {
    try! ScanFiling.page(pdf: bytes, item: ScanItem(version: .init(file: "a.jpg", width: 1480, height: 2100)))
}

/// A picture in memory that nothing may read: touching a single byte ends the run on the spot.
private func sealedPicture(_ count: Int) -> Data {
    let memory = mmap(nil, count, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0)!
    precondition(memory != MAP_FAILED)
    return Data(bytesNoCopy: memory, count: count, deallocator: .custom { memory, count in munmap(memory, count) })
}

func pageStorageTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root.appendingPathComponent("n.grimoire"))
    let pdfs = root.appendingPathComponent("n.grimoire/pdf-assets")
    var doc = DomainDocument()
    doc.pages = (0..<100).map { i in var p = DomainPage(); p.pdfBackground = Data(repeating: UInt8(i), count: 1_000_000); return p } + [DomainPage()]
    doc.revision = 1
    try package.save(doc)
    // A stroke, undo and redo don't read the images of other pages: same storage is the same image.
    var sealed = DomainDocument()
    sealed.pages = [DomainPage(), DomainPage(), DomainPage()]
    sealed.pages[0].pdfBackground = sealedPicture(1_000_000)
    sealed.pages[1].paperBackground = sealedPicture(1_000_000)
    var strokes = try DomainHistory(document: sealed)
    try strokes.execute([.addLayer(sealed.pages[2].id, DomainLayer(name: "Ink", kind: .ink))])
    strokes.undo(); strokes.redo()
    precondition(strokes.document.pages[2].layers.count == sealed.pages[2].layers.count + 1)
    var history = try DomainHistory(document: doc)
    let last = doc.pages[100].id
    try history.execute([.addLayer(last, DomainLayer(name: "Ink", kind: .ink))])
    var other = doc; other.pages[100].layers.append(DomainLayer(name: "Ink", kind: .ink))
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

func missingPaperTest() throws {
    // A paper image that went missing is written again by the next save, as a page's picture is.
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    let paper = Data(repeating: 9, count: 5_000), folder = root.appendingPathComponent("paper-assets")
    var doc = DomainDocument()
    doc.pages = [DomainPage(), DomainPage(), DomainPage()]
    doc.pages[0].paperBackground = paper; doc.pages[1].paperBackground = paper
    doc.revision = 1
    try package.save(doc)
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    precondition(files.count == 1)
    try FileManager.default.removeItem(at: folder.appendingPathComponent(files[0]))
    var history = try DomainHistory(document: doc)
    try history.execute([.addLayer(doc.pages[2].id, DomainLayer(name: "Ink", kind: .ink))])
    try package.save(history.document)
    precondition(try! FileManager.default.contentsOfDirectory(atPath: folder.path) == files)
    precondition(try! package.readRevision(history.document.revision).pages[1].paperBackground == paper)
    print("PASS: a paper image that went missing is written again while it is still in memory")
}

func pdfFitTest() {
    // The canvas draws a page into a picture larger than it, so the page has to grow to fill it.
    let a5 = CGSize(width: 420, height: 595)
    var fit = PDFGeometry.fit(a5, in: CGSize(width: 1680, height: 2380))
    precondition(fit.scale == 4 && fit.x == 0 && fit.y == 0)
    fit = PDFGeometry.fit(a5, in: CGSize(width: 210, height: 297.5))
    precondition(fit.scale == 0.5 && fit.x == 0 && fit.y == 0)
    // Another shape keeps its proportions, in the middle.
    fit = PDFGeometry.fit(CGSize(width: 100, height: 100), in: CGSize(width: 400, height: 200))
    precondition(fit.scale == 2 && fit.x == 100 && fit.y == 0)
    fit = PDFGeometry.fit(.zero, in: a5)
    precondition(fit.scale == 1 && fit.x == 0 && fit.y == 0)
    print("PASS: a PDF page fills the area it is drawn in, larger or smaller")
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
    // Where each corner of the picture lands when it is drawn: (0, 0) is its top left, and y goes down.
    func lands(_ item: ScanItem, _ x: Double, _ y: Double) -> [Double] {
        let p = item.placement(width: 200, height: 100)
        return [p.a * x + p.c * y + p.tx, p.b * x + p.d * y + p.ty].map { ($0 * 1000).rounded() / 1000 }
    }
    var drawn = ScanItem(version: .init(file: "a.jpg", width: 200, height: 100))
    precondition(lands(drawn, 0, 0) == [0, 0] && lands(drawn, 1, 1) == [200, 100])
    drawn.turn(); precondition(lands(drawn, 0, 0) == [200, 0] && lands(drawn, 0, 1) == [0, 0], "clockwise: the top left goes to the top right")
    drawn.turn(); precondition(lands(drawn, 0, 0) == [200, 100] && lands(drawn, 1, 1) == [0, 0])
    drawn.turn(); precondition(lands(drawn, 0, 0) == [0, 100] && lands(drawn, 1, 0) == [0, 0])
    let left = ScanItem(version: .init(file: "a.jpg", width: 1, height: 2), turns: 1).split()[0]
    precondition(lands(left, 0, 1) == [0, 0] && lands(left, 0, 0.5) == [200, 0] && lands(left, 1, 1) == [0, 100], "a half fills the page alone")
    // A strip far too long for a page is refused instead of breaking the notebook.
    let strip = ScanItem(version: .init(file: "r.jpg", width: 1, height: 9000))
    precondition((try? ScanFiling.page(pdf: Data([1]), item: strip)) == nil)
    print("PASS: scanned pages: paper size without stretching, 300 dpi at most, turning, splitting and the whole photo")
}

func scanFilingTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let tray = ScanTray(notebooks: root)
    precondition(tray.load() == ScanBatch(), "nothing waiting")
    let here = UUID(), moon = UUID()
    var batch = ScanBatch()
    for i in 0..<4 {
        let file = try tray.store(Data([UInt8(i)]), ext: "jpg")
        batch.items.append(ScanItem(version: .init(file: file, width: 1480, height: 2100), destination: .notebook(i < 2 ? here : moon)))
    }
    try tray.save(batch)
    // The app closed: everything is still there.
    precondition(ScanTray(notebooks: root).load() == batch)
    // A picture that went missing leaves the list; the others stay.
    try FileManager.default.removeItem(at: tray.url(batch.items[3].version.file))
    precondition(tray.load().items == Array(batch.items.prefix(3)))
    batch = tray.load()
    // Deleting a page deletes its picture; the picture of a split page stays while either half does.
    var spread = ScanItem(version: .init(file: try tray.store(Data([9]), ext: "jpg"), width: 2, height: 1), destination: .new("Herbs"))
    let halves = spread.split(); spread = halves[1]
    batch.items += halves; batch.items.remove(at: 3); try tray.save(batch)
    precondition(FileManager.default.fileExists(atPath: tray.url(spread.version.file).path))
    let gone = batch.items.remove(at: 0); try tray.save(batch)
    precondition(!FileManager.default.fileExists(atPath: tray.url(gone.version.file).path))
    // A picture still coming in isn't in the list yet, and stays. After a crash, the next opening clears it away.
    let coming = try tray.store(Data([5]), ext: "jpg"); try tray.save(batch)
    precondition(FileManager.default.fileExists(atPath: tray.url(coming).path))
    tray.clean()
    precondition(!FileManager.default.fileExists(atPath: tray.url(coming).path) && tray.load() == batch)
    // A damaged entry leaves the list instead of closing the app each time it is shown.
    var damaged = batch; damaged.items[0].turns = 7; damaged.items[1].version.width = 0
    try tray.save(damaged); precondition(tray.load().items.count == batch.items.count - 2); try tray.save(batch)
    // Notebooks in the order they first appear; a page with nowhere to go stops the lot.
    precondition(ScanFiling.groups(batch.items) == [.init(destination: .notebook(here), items: [batch.items[0].id]),
        .init(destination: .notebook(moon), items: [batch.items[1].id]), .init(destination: .new("Herbs"), items: [spread.id])])
    var lost = batch.items; lost[1].destination = nil
    precondition(ScanFiling.groups(lost) == nil)
    // A notebook deleted meanwhile: its pages ask for another, the rest keep theirs.
    var orphaned = batch; orphaned.releaseMissing(existing: [moon])
    precondition(orphaned.items.map { $0.destination == nil } == [true, false, false])
    // Added pages wait until the next scan, so Undo can put them back.
    batch.finish([batch.items[0].id]); try tray.save(batch)
    precondition(batch.items.count == 2 && tray.load() == batch)
    let part = batch.added[0]
    var some = batch; some.putBack([part.id])
    precondition(some.items.first == part && some.items.count == batch.items.count + 1 && some.added.isEmpty, "only those that left a notebook wait again")
    batch.putBack(Set(batch.added.map(\.id))); precondition(batch.items.count == 3 && batch.added.isEmpty)

    // In the open notebook: after the open page, in order, in its section, as one step.
    let section = NotebookSection(name: "Autumn")
    var doc = DomainDocument(); var first = DomainPage(); first.sectionID = section.id
    doc.sections = [section]; doc.pages = [first, DomainPage()]
    let pages = [scanned(Data([1])), scanned(Data([2]))]
    var history = try DomainHistory(document: doc)
    try history.execute(ScanFiling.commands(pages, in: doc, after: first.id))
    precondition(history.document.pages.map(\.id) == [first.id, pages[0].id, pages[1].id, doc.pages[1].id])
    precondition(history.document.pages[2].sectionID == section.id && history.document.selectedPageID == pages[0].id)
    precondition(ScanFiling.arrived(pages.map(\.id), in: history.document) && !ScanFiling.arrived(pages.map(\.id), in: doc) && !ScanFiling.arrived([pages[0].id], in: nil))
    history.undo(); precondition(history.document.pages == doc.pages)
    // In any other: at the end, without turning its page.
    try history.execute(ScanFiling.commands(pages, in: doc, after: nil))
    precondition(history.document.pages.suffix(2).map(\.id) == pages.map(\.id) && history.document.selectedPageID == doc.selectedPageID)

    precondition(ScanFiling.message([(nil, 1)]) == "Added 1 page here")
    precondition(ScanFiling.message([(nil, 2), ("Moon journal", 2)]) == "Added 2 pages here and 2 to Moon journal")
    precondition(ScanFiling.message([("Moon journal", 3), ("Herbs", 1), (nil, 2)]) == "Added 3 pages to Moon journal, 1 to Herbs and 2 here")
    print("PASS: scans wait on disk, go to the notebook of their topic in order, and can be put back")
}

/// Task 7: what the review screen does to the pages that wait.
func scanReviewTest() throws {
    let here = UUID(), moon = UUID(), gone = UUID()
    func picture(_ name: String, _ destination: ScanDestination? = nil) -> ScanItem {
        ScanItem(version: .init(file: name, width: 2, height: 3), destination: destination)
    }
    var pdf = ScanItem(kind: .pdf, version: .init(file: "p.pdf", width: 300, height: 400), paper: .file)
    pdf.destination = .notebook(moon)
    var batch = ScanBatch(items: [picture("a"), picture("b", .notebook(gone)), picture("c", .new("Moon")), pdf])
    let ids = batch.items.map(\.id)

    // Opened from a notebook: pages with nowhere to go take it. One whose notebook is gone asks again.
    batch.open(from: here, existing: [here, moon])
    precondition(batch.items.map(\.destination) == [.notebook(here), nil, .new("Moon"), .notebook(moon)])
    batch.open(from: nil, existing: [here, moon])
    precondition(batch.items[1].destination == nil, "from the Library nothing is chosen for you")
    batch.send([ids[1]], to: .notebook(here))
    precondition(batch.items[1].destination == .notebook(here) && batch.items[2].destination == .new("Moon"))

    // Paper size: mixed until it is chosen for all, and "As in the file" is only for PDF pages.
    precondition(batch.paper(of: Set(ids)) == nil && batch.paper(of: Set(ids[0...2])) == .a5 && batch.paper(of: [ids[3]]) == .file)
    precondition(batch.hasPDF(in: Set(ids)) && !batch.hasPDF(in: Set(ids[0...2])))
    batch.setPaper(.a4, for: Set(ids))
    precondition(batch.items.allSatisfy { $0.paper == .a4 })
    batch.setPaper(.file, for: Set(ids))
    precondition(batch.items.map(\.paper) == [.a4, .a4, .a4, .file], "a picture has no size in a file")
    precondition(ScanPaper.a5.format == NotebookPageFormat(size: .a5) && ScanPaper.letter.format == NotebookPageFormat(size: .letter))
    precondition(ScanPaper.a4.format == NotebookPageFormat(size: .a4) && ScanPaper.file.format == nil)

    // Order: one step at a time, and several dropped on another take its place, keeping their own order.
    batch.move(ids[0], by: -1)
    precondition(batch.items.map(\.id) == ids, "the first page can't go earlier")
    batch.move(ids[0], by: 1)
    precondition(batch.items.map(\.id) == [ids[1], ids[0], ids[2], ids[3]])
    batch.move([ids[3]], to: ids[2])
    precondition(batch.items.map(\.id) == [ids[1], ids[0], ids[3], ids[2]], "dropped on a page before it: goes ahead of it")
    batch.move([ids[0], ids[1]], to: ids[2])
    precondition(batch.items.map(\.id) == [ids[3], ids[2], ids[1], ids[0]], "dropped on the last page: goes to the end")
    batch.move([ids[1], ids[0]], to: ids[3])
    precondition(batch.items.map(\.id) == [ids[1], ids[0], ids[3], ids[2]])
    batch.move([ids[2]], to: ids[2])
    batch.move(ids[1], by: 1)
    precondition(batch.items.map(\.id) == [ids[0], ids[1], ids[3], ids[2]])
    precondition(batch.numbers(of: [ids[2], ids[1]]) == [2, 4])

    // Split: both halves stay chosen, in place, and each keeps where it goes. Others are left as they are.
    batch.items[1].version = .init(file: "b", width: 6, height: 4)
    let halves = batch.split([ids[0], ids[1]])
    precondition(batch.items.count == 5 && batch.items[1].crop.x == 0 && batch.items[2].crop.x == 0.5)
    precondition(batch.items[2].destination == .notebook(here))
    precondition(halves == [ids[0], batch.items[1].id, batch.items[2].id])
    batch.remove(halves)
    precondition(batch.items.map(\.id) == [ids[3], ids[2]])

    // The hundredth page is the last.
    precondition(batch.room == 98 && ScanBatch(items: (0..<100).map { picture("\($0)") }).room == 0)
    precondition(ScanBatch(items: (0..<120).map { picture("\($0)") }).room == 0)

    // A camera scan exists nowhere else, so all of it comes in. Photos and files can be brought in again.
    let full = ScanBatch(items: (0..<100).map { picture("\($0)") })
    precondition(!full.takesMore(fromCamera: false) && full.takesMore(fromCamera: true) && batch.takesMore(fromCamera: false))
    precondition(ScanBatch.fullNote.contains("left out"))

    precondition(ScanFiling.pageList([3]) == "Page 3" && ScanFiling.pageList([2, 3]) == "Pages 2 and 3")
    precondition(ScanFiling.tooLong([3]) == "Page 3 is too long or narrow for a notebook page. Photograph it in parts instead.")
    precondition(ScanFiling.tooLong([1, 3, 5]) == "Pages 1, 3 and 5 are too long or narrow for a notebook page. Photograph them in parts instead.")
    precondition(ScanFiling.stayed(["Moon"]) == "The pages in “Moon” couldn't be taken out, so they stay there.")
    precondition(ScanFiling.stayed(["Moon", "Herbs"]) == "The pages in “Moon” and “Herbs” couldn't be taken out, so they stay there.")
    print("PASS: the review screen: where pages go, paper size, order, splitting and the hundredth page")
}
