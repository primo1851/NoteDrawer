import Foundation

private func scratch() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString)", isDirectory: true) }
private func scanned(_ bytes: Data) -> DomainPage {
    var page = DomainPage()
    page.pdfBackground = bytes
    return page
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
