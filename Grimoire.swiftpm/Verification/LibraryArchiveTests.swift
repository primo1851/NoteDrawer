import Foundation

private func scratch(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("grimoire-\(name)-\(UUID().uuidString)", isDirectory: true)
}

private func files(in folder: URL) -> [String] {
    ((try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? []).filter {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path, isDirectory: &isFolder) && !isFolder.boolValue
    }.sorted()
}

/// A ZIP with its files stored as they are, as another program would write it.
private func zip(_ entries: [(name: String, data: Data)]) -> Data {
    /// Each number with how many bytes it takes, lowest first.
    func bytes(_ fields: [(Int, Int)]) -> Data {
        var data = Data()
        for (value, count) in fields { for n in 0..<count { data.append(UInt8((value >> (8 * n)) & 255)) } }
        return data
    }
    var out = Data(), central = Data()
    for entry in entries {
        let name = Data(entry.name.utf8), size = entry.data.count, offset = out.count
        out.append(bytes([(0x04034b50, 4), (20, 2), (0x800, 2), (0, 10), (size, 4), (size, 4), (name.count, 2), (0, 2)]))
        out.append(name)
        out.append(entry.data)
        central.append(bytes([(0x02014b50, 4), (20, 2), (20, 2), (0x800, 2), (0, 10), (size, 4), (size, 4), (name.count, 2), (0, 12), (offset, 4)]))
        central.append(name)
    }
    let start = out.count
    out.append(central)
    out.append(bytes([(0x06054b50, 4), (0, 4), (entries.count, 2), (entries.count, 2), (central.count, 4), (start, 4), (0, 2)]))
    return out
}

/// KAN-59: an EPUB's own file is kept with its book, like a PDF's, and travels in backups.
func originalFilesTest() throws {
    let root = scratch("originals"), fm = FileManager.default
    defer { try? fm.removeItem(at: root) }
    let library = BookLibrary(notebooks: root.appendingPathComponent("Notebooks"))
    let chapter = BookChapter(title: "One", blocks: [BookBlock(kind: .paragraph, runs: [BookRun(text: "Mugwort")])])
    let epub = ReflowBook(title: "Culpeper", source: .epub, chapters: [chapter])
    let pdf = ReflowBook(title: "Herbal", source: .pdf, chapters: [chapter])
    try library.save(epub, images: [:])
    precondition(library.original(epub.id) == nil, "books from before 1.1 have none")
    try library.save(epub, images: [:], original: Data("epub".utf8))
    try library.save(pdf, images: [:], original: Data("%PDF".utf8))
    precondition(library.original(epub.id)?.lastPathComponent == "original.epub")
    precondition(library.original(pdf.id)?.lastPathComponent == "original.pdf" && library.original(pdf.id) == library.originalURL(pdf.id))
    // Reading a book again without a file keeps the one it has.
    try library.save(epub, images: [:])
    precondition(library.original(epub.id) != nil)

    let empty = root.appendingPathComponent("Empty"), backup = root.appendingPathComponent("Backup"), restored = root.appendingPathComponent("Restored")
    try PortableBackup.make(at: backup, notebooks: root.appendingPathComponent("Notebooks"), archives: empty, brushes: empty)
    _ = try PortableBackup.restore(from: backup, notebooks: restored, archives: empty, brushes: empty)
    let back = BookLibrary(notebooks: restored)
    precondition(try! Data(contentsOf: back.original(epub.id)!) == Data("epub".utf8), "backups carry the EPUB")
    precondition(try! Data(contentsOf: back.original(pdf.id)!) == Data("%PDF".utf8))
    print("PASS: a book's own EPUB or PDF is kept with it and goes into backups")
}

/// KAN-59: everything in the library in one folder that other apps can read.
func libraryArchiveTest() throws {
    let root = scratch("archive"), fm = FileManager.default
    defer { try? fm.removeItem(at: root) }
    let notebooks = root.appendingPathComponent("Notebooks", isDirectory: true)
    func save(_ document: DomainDocument) throws {
        try DomainPackage(root: notebooks.appendingPathComponent(document.id.uuidString + ".grimoire")).save(document)
    }
    // Two notebooks whose titles differ only in case, and one with a title no disk would take.
    var herbal = DomainDocument(title: "Herbal"), lower = DomainDocument(title: "herbal")
    var odd = DomainDocument(title: "Moon/Sun: \"notes\"?")
    // Notebooks are read in the order of their ids. This one is damaged later, so it goes last:
    // stopping after the first notebook must find a whole one.
    odd.id = UUID(uuidString: "FFFFFFFF-FFFF-4FFF-8FFF-FFFFFFFFFFFF")!
    herbal.space = "Grimoire"
    lower.pages.append(DomainPage())
    let library = BookLibrary(notebooks: notebooks)
    let chapter = BookChapter(title: "Mugwort", blocks: [BookBlock(kind: .paragraph, runs: [BookRun(text: "Gathered at the full moon.")])])
    let marked = ReflowBook(title: "Culpeper", author: "Nicholas", source: .epub, chapters: [chapter])
    let plain = ReflowBook(title: "Lunar tables", source: .pdf, chapters: [chapter])
    herbal.bookID = marked.id
    for document in [herbal, lower, odd] { try save(document) }
    try library.save(marked, images: ["plate.png": Data([1, 2, 3])])
    try library.save(plain, images: [:], original: Data("%PDF-1.4".utf8))
    try library.saveIdentity(BookIdentity(sha256: "ab12", title: marked.title), for: marked.id)
    let mark = BookAnnotation(style: .highlight, colorHex: BookMarkColors.hexes[0], start: BookPosition(chapter: 0, block: 0, offset: 0),
                              end: BookPosition(chapter: 0, block: 0, offset: 8), excerpt: "Gathered", created: Date(timeIntervalSince1970: 1_790_000_000), note: "When?")
    var state = BookState()
    state.annotations = [mark]
    try library.saveState(state, for: marked.id)

    let now = Date(timeIntervalSince1970: 1_798_000_000)
    let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4])
    var ink = DomainLayer(name: "Ink", kind: .vectorInk)
    ink.payload = try JSONEncoder().encode(VectorInkArtwork(strokes: [VectorInkStroke(samples: [VectorInkSample(x: 5, y: 5, radius: 2)], rgba: [0, 0, 0, 1])]))
    try AssetLibrary(notebooks: notebooks).save([
        ReusableAsset(name: "Leaf", layer: DomainLayer(name: "Leaf", kind: .image, payload: png)),
        ReusableAsset(name: "Flourish", layer: ink),
        ReusableAsset(name: "Words", layer: DomainLayer(name: "Words", kind: .text, payload: Data("Hello".utf8)))])
    var table = CorrespondenceTable(name: "Herbs", columns: ["Planet", "Use"])
    let address = PageAddress(notebookID: herbal.id, pageID: herbal.pages[0].id)
    table.entries = [CorrespondenceEntry(name: "Mugwort", values: ["planet": "Moon", "Use": "Dreams, sleep"], pages: [address])]
    try CorrespondenceLibrary(notebooks: notebooks).save([table])

    let folder = root.appendingPathComponent(LibraryArchive.name(for: now, calendar: Calendar(identifier: .gregorian)), isDirectory: true)
    var manifest = try LibraryArchive.write(to: folder, notebooks: notebooks, now: now)
    precondition(manifest.leftOut.isEmpty, "\(manifest.leftOut)")

    // Notebooks: each under its title, with no two names alike on a disk that ignores case.
    precondition(manifest.notebooks.count == 3 && Set(manifest.notebooks.map { $0.file.lowercased() }).count == 3)
    let first = manifest.notebooks.first { $0.id == herbal.id }!, second = manifest.notebooks.first { $0.id == lower.id }!
    precondition(Set([first.file.lowercased(), second.file.lowercased()]) == ["notebooks/herbal.json", "notebooks/herbal (2).json"])
    precondition(first.space == "Grimoire" && first.book == marked.id && second.pages == 2)
    precondition(manifest.notebooks.first { $0.id == odd.id }?.file == "Notebooks/Moon-Sun- notes.json")
    let copy = try JSONDecoder().decode(DomainDocument.self, from: Data(contentsOf: folder.appendingPathComponent(first.file)))
    precondition(copy.id == herbal.id && copy.pages == herbal.pages, "a notebook in the archive is whole")

    // Books: the file when Grimoire has it, and the marks to read and to import again.
    precondition(manifest.books.map(\.title) == ["Culpeper", "Lunar tables"])
    precondition(manifest.books[0].original == nil && manifest.booksWithoutFile == ["Culpeper"], "an EPUB from before 1.1")
    precondition(manifest.books[1].original == "Books/Lunar tables.pdf" && manifest.books[1].markdown == nil && manifest.books[1].highlights == 0)
    precondition(try! Data(contentsOf: folder.appendingPathComponent("Books/Lunar tables.pdf")) == Data("%PDF-1.4".utf8))
    precondition(manifest.books[0].sha256 == "ab12" && manifest.books[0].author == "Nicholas" && manifest.books[0].highlights == 1)
    let text = try String(contentsOf: folder.appendingPathComponent(manifest.books[0].markdown!), encoding: .utf8)
    precondition(text.contains("> Gathered") && text.contains("When?"), text)
    let read = try BookHighlightsExport.read(Data(contentsOf: folder.appendingPathComponent(manifest.books[0].annotations!)))
    precondition(read.bookID == marked.id && read.marks == [mark], "the annotations can be imported again")

    // Assets and tables: files other apps open, and everything as Grimoire keeps it.
    precondition(manifest.assets.map(\.file) == ["Assets/Leaf.png", "Assets/Flourish.svg", nil])
    precondition(try! Data(contentsOf: folder.appendingPathComponent("Assets/Leaf.png")) == png)
    precondition(try! String(contentsOf: folder.appendingPathComponent("Assets/Flourish.svg"), encoding: .utf8).hasPrefix("<svg"))
    let csv = try String(contentsOf: folder.appendingPathComponent(manifest.correspondences[0].file), encoding: .utf8)
    precondition(csv.hasPrefix("Name,Planet,Use,Pages\r\nMugwort,Moon,\"Dreams, sleep\",grimoire://"), csv)
    precondition(fm.fileExists(atPath: folder.appendingPathComponent("Library/Correspondences.json").path))
    precondition(try! JSONDecoder().decode([ReusableAsset].self, from: Data(contentsOf: folder.appendingPathComponent("Library/Assets.json"))).count == 3)

    // The list and the note go in last, and say what is there.
    precondition(!fm.fileExists(atPath: folder.appendingPathComponent(LibraryArchive.manifestName).path), "not finished yet")
    precondition(!LibraryArchive.readMe(manifest).contains("as a PDF"))
    manifest.notebooks[0].pdf = "Notebooks/x.pdf"
    try LibraryArchive.finish(manifest, in: folder)
    let list = try Data(contentsOf: folder.appendingPathComponent(LibraryArchive.manifestName))
    precondition(try! LibraryArchive.read(list) == manifest)
    precondition(String(decoding: list, as: UTF8.self).contains("\"made\" : \"2026-12-"), "dates are written for people")
    let note = try String(contentsOf: folder.appendingPathComponent(LibraryArchive.readMeName), encoding: .utf8)
    precondition(note.contains("as a PDF") && note.contains("Books without their file") && note.contains("- Culpeper") && !note.contains("Could not be read"), note)

    // What the screen says once it is saved.
    let report = LibraryArchive.report(manifest, bytes: 2_500_000)
    precondition(report.count == 2 && report[0].hasPrefix("Saved 3 notebooks and 2 books") && report[1].contains("Culpeper"), "\(report)")
    precondition(LibraryArchive.listed(["A", "B", "C", "D", "E"]) == "A, B, C and 2 more" && LibraryArchive.listed(["A", "B"]) == "A and B")

    // The ZIP is checked against the folder: every file, whole.
    let entries = try files(in: folder).map { (name: folder.lastPathComponent + "/" + $0, data: try Data(contentsOf: folder.appendingPathComponent($0))) }
    precondition(LibraryArchive.holds(try! ZipIndex(zip(entries)), everythingIn: folder))
    precondition(!LibraryArchive.holds(try! ZipIndex(zip(Array(entries.dropLast()))), everythingIn: folder), "a file is missing")
    var cut = entries
    cut[0].data = Data(cut[0].data.dropLast())
    precondition(!LibraryArchive.holds(try! ZipIndex(zip(cut)), everythingIn: folder), "a file is cut short")
    print("PASS: an archive holds the notebooks, books, highlights, assets and tables, and a list of them")

    // Damage: what can't be read is named, and the rest is still there.
    try Data("broken".utf8).write(to: library.directory(plain.id).appendingPathComponent("book.json"))
    try library.saveIdentity(BookIdentity(sha256: "cd34", title: "Lunar tables"), for: plain.id)
    let package = notebooks.appendingPathComponent(odd.id.uuidString + ".grimoire")
    for name in files(in: package) { try Data("broken".utf8).write(to: package.appendingPathComponent(name)) }
    try Data("broken".utf8).write(to: AssetLibrary(notebooks: notebooks).file)
    let partial = root.appendingPathComponent("Partial")
    let damaged = try LibraryArchive.write(to: partial, notebooks: notebooks, now: now)
    precondition(damaged.notebooks.count == 2 && damaged.leftOut.count == 3 && damaged.leftOut.contains("Lunar tables")
        && damaged.leftOut.contains("The asset library"), "\(damaged.leftOut)")
    precondition(damaged.books.first { $0.id == plain.id }?.original == "Books/Lunar tables.pdf", "its PDF is still good")
    precondition(LibraryArchive.readMe(damaged).contains("Could not be read"))
    precondition(LibraryArchive.report(damaged, bytes: 1).last?.hasPrefix("Can't be read") == true)

    // Stopping partway, and an archive that would write over another.
    struct Stop: Error {}
    var steps = 0
    let stopped = root.appendingPathComponent("Stopped")
    do {
        _ = try LibraryArchive.write(to: stopped, notebooks: notebooks, now: now) { steps += 1; if steps == 2 { throw Stop() } }
        preconditionFailure("it was asked to stop")
    } catch is Stop {}
    precondition(files(in: stopped).count == 1)
    precondition((try? LibraryArchive.write(to: partial, notebooks: notebooks, now: now)) == nil)

    // An empty library makes a small archive, not an error.
    let none = root.appendingPathComponent("None")
    let nothing = try LibraryArchive.write(to: none, notebooks: root.appendingPathComponent("Nowhere"), now: now)
    try LibraryArchive.finish(nothing, in: none)
    precondition(files(in: none) == [LibraryArchive.manifestName, LibraryArchive.readMeName].sorted())
    precondition(StorageGuard.needed(.archive(bytes: 500)) == 1000)
    precondition(StorageGuard.warning(available: 100, for: .archive(bytes: 5_000_000))?.contains("archive needs about") == true)
    print("PASS: an archive says what it could not read, stops when asked and never replaces a folder")
}
