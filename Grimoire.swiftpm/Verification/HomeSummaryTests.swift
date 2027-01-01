import Foundation

/// Home's Continue, Recent subtitles and Pinned list (KAN-130), from plain notebook data.
func homeSummaryTest() throws {
    let notebook = UUID(), book = UUID()
    var herbal = HomeNotebook(id: notebook, title: "Herbal notes", pageNumber: 34, pageCount: 40,
                              bookID: book, bookTitle: "Culpeper's Complete Herbal", chapter: "Of Mugwort",
                              bookAvailable: true, progress: 0.41)
    precondition(HomeContinue.make(herbal) == .study(notebook: notebook, title: "Culpeper's Complete Herbal",
                                                     detail: "Of Mugwort", with: "with Herbal notes, page 34"))
    // A book whose file is gone, or never came down, continues the writing instead.
    herbal.bookAvailable = false
    precondition(HomeContinue.make(herbal) == .write(notebook: notebook, title: "Herbal notes", with: ", page 34"))
    var plain = HomeNotebook(id: notebook, title: "Moon journal", pageNumber: nil, pageCount: 0,
                             bookID: nil, bookTitle: nil, chapter: nil, bookAvailable: false, progress: nil)
    precondition(HomeContinue.make(plain) == .write(notebook: notebook, title: "Moon journal", with: ""))
    precondition(HomeContinue.make(nil) == .none)
    // A book with no title yet uses the notebook's.
    plain.bookID = book
    plain.bookAvailable = true
    precondition(HomeContinue.make(plain) == .study(notebook: notebook, title: "Moon journal", detail: nil, with: "with Moon journal"))

    herbal.bookAvailable = true
    precondition(HomeTile.subtitle(herbal) == "Book · 41% read")
    herbal.progress = nil
    precondition(HomeTile.subtitle(herbal) == "Book")
    plain.bookID = nil
    precondition(HomeTile.subtitle(plain) == "Notebook")

    let a = UUID(), b = UUID(), c = UUID(), gone = UUID()
    let stored = [a, gone, b, c].map(\.uuidString).joined(separator: ",")
    precondition(HomePinned.ids(stored: stored, recent: [c.uuidString], available: [a, b, c]) == [c, a, b])
    precondition(HomePinned.ids(stored: "", recent: [], available: [a]) == [])
    precondition(HomePinned.ids(stored: "nonsense, ,\(a.uuidString)", recent: [], available: [a]) == [a])
    let many = (0..<12).map { _ in UUID() }
    precondition(HomePinned.ids(stored: many.map(\.uuidString).joined(separator: ","), recent: [], available: many) == Array(many.prefix(8)))
    precondition(HomePinned.ids(stored: "\(a.uuidString),\(a.uuidString)", recent: [], available: [a]) == [a])
    // The featured book is read whole: a file that will not load is not available, whatever is on disk.
    precondition(!HomeNotebook.bookIsAvailable(featured: true, loaded: false, fileExists: true))
    precondition(HomeNotebook.bookIsAvailable(featured: true, loaded: true, fileExists: true))
    precondition(HomeNotebook.bookIsAvailable(featured: false, loaded: false, fileExists: true))
    precondition(!HomeNotebook.bookIsAvailable(featured: false, loaded: false, fileExists: false))
    print("PASS: Home summaries: Continue study or writing, tile subtitles and the Pinned list")
}

/// Home's lists follow the chosen space, and a notebook can be pinned from Home as in the Library.
func homePinningTest() {
    let a = UUID(), b = UUID(), c = UUID(), loose = UUID()
    let stored = [a, b, c, loose].map(\.uuidString).joined(separator: ",")
    let spaces: [UUID: LibrarySpace] = [a: .work, b: .reading, c: .work]
    let library = [a, b, c, loose]
    precondition(HomePinned.ids(stored: stored, recent: [c.uuidString], available: library, spaces: spaces, in: .work) == [c, a],
                 "a space shows its own pins only")
    precondition(HomePinned.ids(stored: stored, recent: [], available: library, spaces: spaces, in: nil) == library,
                 "All shows every pin, with or without a space")
    // The limit counts after the space: other spaces' pins do not use up the places.
    let reading = (0..<10).map { _ in UUID() }
    let many = Dictionary(uniqueKeysWithValues: reading.map { ($0, LibrarySpace.reading) }).merging([a: .work]) { old, _ in old }
    precondition(HomePinned.ids(stored: (reading + [a]).map(\.uuidString).joined(separator: ","), recent: [],
                                available: reading + [a], spaces: many, in: .work) == [a])

    // Pinning writes the list as the Library does: sorted ids, commas, nothing else lost.
    let one = HomePinned.toggled(a, in: "")
    precondition(one == a.uuidString && HomePinned.contains(a, in: one) && !HomePinned.contains(b, in: one))
    let two = HomePinned.toggled(b, in: one)
    precondition(two == [a, b].map(\.uuidString).sorted().joined(separator: ","))
    precondition(HomePinned.toggled(a, in: two) == b.uuidString, "a second toggle takes the pin off")
    precondition(HomePinned.toggled(b, in: b.uuidString) == "")

    precondition(HomePinned.emptyText(space: nil) == "Touch and hold a notebook to pin it here.")
    precondition(HomePinned.emptyText(space: "Work") == "Nothing pinned in Work. Touch and hold a notebook to pin it here.")

    func note(_ text: String) -> StopNote { StopNote(text: text, date: Date(timeIntervalSince1970: 0)) }
    precondition(HomeContinue.lastTime(note(" dry the mugwort\n")) == "Last time: dry the mugwort")
    precondition(HomeContinue.lastTime(note("  ")) == nil && HomeContinue.lastTime(nil) == nil)
    print("PASS: Home's pins follow the space, are written as the Library writes them, and Continue shows the last note")
}

/// The pages on the current desk, as Home lists them under Pinned.
func homeDeskTest() {
    let herbal = UUID(), journal = UUID(), deleted = UUID()
    func page(_ notebook: UUID) -> PageAddress { PageAddress(notebookID: notebook, pageID: UUID()) }
    let first = page(herbal), gone = page(deleted), second = page(journal), front = page(herbal)
    var desk = PersonalDesk(name: "My desk")
    for address in [first, gone, second, front] { desk.pin(address) }
    let spaces: [UUID: LibrarySpace] = [herbal: .grimoire, deleted: .grimoire]
    precondition(HomeDesk.addresses(desk, available: [herbal, journal], spaces: spaces, in: nil) == [front, second, first],
                 "the front of the desk first, without a deleted notebook's page")
    precondition(HomeDesk.addresses(desk, available: [herbal, journal], spaces: spaces, in: .grimoire) == [front, first])
    precondition(HomeDesk.addresses(desk, available: [herbal, journal], spaces: spaces, in: .work).isEmpty)
    precondition(HomeDesk.addresses(PersonalDesk(name: "Empty"), available: [herbal], spaces: [:], in: nil).isEmpty)

    // A page that is gone gives its place to the next, and nothing is read past the last place.
    let all = (0..<10).map { _ in page(herbal) }
    var asked = 0
    let shown = HomeDesk.pages(all, limit: 3) { address in
        asked += 1
        return address == all[1] ? nil : HomeDeskPage(address: address, notebook: "Herbal notes", page: "Page 3")
    }
    precondition(shown.map(\.address) == [all[0], all[2], all[3]] && asked == 4)
    precondition(shown[0].title == "Herbal notes · Page 3")
    precondition(HomeDesk.pages(all) { HomeDeskPage(address: $0, notebook: "", page: "") }.count == HomeDesk.limit)
    print("PASS: Home lists the current desk's pages: front first, in the space, without missing ones")
}

/// A desk page's name for Home, read without the rest of its notebook.
func homeDeskTitleTest() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("grimoire-desk-titles-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    var herbal = DomainDocument(title: "Herbal notes")
    herbal.pages = [DomainPage(), DomainPage(), DomainPage()]
    herbal.pages[0].name = "Of Mugwort"
    herbal.pages[1].name = ""
    let package = DomainPackage(root: root.appendingPathComponent(herbal.id.uuidString + ".grimoire"))
    try package.save(herbal)
    PackageCache.shared.forget(package.root)
    func check(_ from: String) throws {
        let titles = try herbal.pages.map { try package.deskPage($0.id)?.title }
        precondition(titles == ["Herbal notes · Of Mugwort", "Herbal notes · Page 2", "Herbal notes · Page 3"],
                     "\(from): a page never named goes by its number")
        let address = try package.deskPage(herbal.pages[2].id)?.address
        precondition(address == PageAddress(notebookID: herbal.id, pageID: herbal.pages[2].id), from)
        let gone = try package.deskPage(UUID())
        precondition(gone == nil, "\(from): a page that is gone is left out")
    }
    try check("read from disk")
    _ = try package.load()
    try check("read from memory")
    let open = HomeDeskPage(herbal.pages[1].id, in: herbal)
    precondition(open?.title == "Herbal notes · Page 2" && HomeDeskPage(UUID(), in: herbal) == nil, "from an open notebook")
    precondition(DatedPage.title("Page", number: 4) == "Page 4" && DatedPage.title("Yule", number: 4) == "Yule")
    print("PASS: Home names a desk page as the calendar does, and leaves out one that is gone")
}
