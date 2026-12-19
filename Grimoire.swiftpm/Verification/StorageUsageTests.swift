import Foundation

func storageUsageTest() {
    // KAN-27: sizes add up, clearing history keeps each notebook's current version, and the
    // Recently Deleted folder empties.
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("storage-usage-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    try! fm.createDirectory(at: root, withIntermediateDirectories: true)
    var saved: [DomainDocument] = []
    for n in 0..<2 {
        var doc = DomainDocument()
        doc.title = "Notebook \(n)"
        doc.pages = (0..<3).map { i in
            var page = DomainPage(); page.name = "Page \(i)"; page.layers = [.vectorInk()]; return page
        }
        doc.coverImage = Data(repeating: UInt8(n), count: 500)
        let package = DomainPackage(root: root.appendingPathComponent(doc.id.uuidString + ".grimoire"))
        for revision in 0..<5 {
            doc.revision = revision
            doc.pages[revision % 3].name = "Page edited \(revision)"
            if revision == 3 { doc.coverImage = Data(repeating: 9, count: 700) }
            try! package.save(doc)
        }
        saved.append(doc)
    }
    let books = BookLibrary(notebooks: root).folder.appendingPathComponent(UUID().uuidString)
    try! fm.createDirectory(at: books, withIntermediateDirectories: true)
    try! Data(repeating: 1, count: 4000).write(to: books.appendingPathComponent("book.json"))
    var deleted = DomainDocument(); deleted.title = "Deleted"
    try! DomainPackage(root: root.appendingPathComponent(deleted.id.uuidString + ".grimoire")).save(deleted)
    try! NotebookTrash(notebooks: root).moveToTrash(deleted.id)
    try! Data(repeating: 2, count: 300).write(to: root.appendingPathComponent("index.json"))

    let before = StorageUsage.measure(library: root)
    precondition(before.total == DiagnosticSummary.bytes(under: root), "categories add up to the library")
    precondition(before.books == 4000 && before.other == 300 && before.recentlyDeleted > 0)
    precondition(before.history > 0 && before.notebooks > 0)

    // Files just written stay: a save in another window may not have referenced them yet.
    precondition(StorageUsage.clearHistory(library: root).freed == 0)
    let later = Date().addingTimeInterval(3600)
    let cleared = StorageUsage.clearHistory(library: root, now: later)
    precondition(cleared.skipped == 0 && cleared.freed == before.history)
    let after = StorageUsage.measure(library: root)
    precondition(after.history == 0 && after.notebooks == before.notebooks && after.total == before.total - cleared.freed)
    for doc in saved {
        let package = DomainPackage(root: root.appendingPathComponent(doc.id.uuidString + ".grimoire"))
        precondition(try! package.load() == doc, "every notebook still opens, unchanged")
        precondition(package.availableRevisions() == [4])
        precondition(try! package.removeOrphanPageFiles() == 0)
    }
    // A notebook that cannot be read keeps all its files.
    let broken = root.appendingPathComponent(UUID().uuidString + ".grimoire")
    try! fm.createDirectory(at: broken.appendingPathComponent("revisions"), withIntermediateDirectories: true)
    try! Data("{}".utf8).write(to: broken.appendingPathComponent("revisions/0.json"))
    precondition(StorageUsage.clearHistory(library: root, now: later).skipped == 1)
    precondition(fm.fileExists(atPath: broken.appendingPathComponent("revisions/0.json").path))

    precondition(try! NotebookTrash(notebooks: root).empty() == 1)
    precondition(StorageUsage.measure(library: root).recentlyDeleted == 0)
    print("PASS: storage usage: categories add up, clearing history keeps current versions, Recently Deleted empties")
}
