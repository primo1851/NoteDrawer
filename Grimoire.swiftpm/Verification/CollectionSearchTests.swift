import Foundation

func collectionSearchTest() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("collections-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    var work = DomainDocument()
    var reading = DomainDocument()
    let target = PageAddress(notebookID: reading.id, pageID: reading.pages[0].id)
    work.pages[0].links = [target]
    work.pages[0].tags = ["Client"]
    reading.pages[0].tags = ["Private"]
    let book = ReflowBook(title: "Jasmine", source: .epub, chapters: [
        BookChapter(title: "Garden", blocks: [.paragraph("Jasmine")])
    ])
    reading.bookID = book.id
    let library = BookLibrary(notebooks: root)
    try library.save(book, images: [:])
    var state = BookState()
    state.annotations = [BookAnnotation(style: .highlight, colorHex: "#FFE066",
        start: BookPosition(chapter: 0, block: 0, offset: 0), end: BookPosition(chapter: 0, block: 0, offset: 7),
        excerpt: "Jasmine", created: Date())]
    try library.saveState(state, for: book.id)
    var table = CorrespondenceTable(name: "Plants", columns: ["Color"])
    table.entries = [CorrespondenceEntry(name: "Jasmine", values: ["Color": "White"])]
    try CorrespondenceLibrary(notebooks: root).save([table])
    for doc in [work, reading] {
        let package = DomainPackage(root: root.appendingPathComponent(doc.id.uuidString + ".grimoire"))
        try package.save(doc)
        try package.recognitionStore.save(RecognitionRecord(fingerprint: "f", text: "Jasmine", language: "English"), page: doc.pages[0].id)
    }
    let labels = LibrarySpace.encode([work.id: .work, reading.id: .reading])
    let list = SpaceList()
    let local = LibraryScope(spaceName: "Work", spaceData: labels, list: list)
    let other = LibraryScope(spaceName: "Reading", spaceData: labels, list: list)
    func results(_ scope: LibraryScope) -> [SearchItem] {
        let built = UnifiedCorpus.build(notebooks: root, current: reading, others: [work.id], scope: scope) { _ in "f" }
        precondition(built.unreadable == 0)
        return SearchIndex(built.items).search(SearchQuery("jasmine")).map(\.item)
    }
    precondition(results(local).map(\.notebookID) == [work.id])
    precondition(Set(results(other).map(\.kind)) == [.page, .book, .highlight])
    precondition(Set(results(.all).map(\.kind)) == Set(SearchKind.allCases))
    // Results from the whole library say which space they are from; a book follows its readers.
    let corpus = UnifiedCorpus.build(notebooks: root, current: reading, others: [work.id]) { _ in "f" }
    precondition(corpus.readers == [book.id: [reading.id]])
    var renamedList = list
    renamedList.rename(.work, to: "Studio")
    let origins = corpus.items.map { item in
        (item.kind, UnifiedCorpus.origin(item, readers: corpus.readers,
                                         spaces: LibrarySpace.decode(labels, in: renamedList), list: renamedList))
    }
    precondition(Set(origins.filter { $0.0 == .page }.map(\.1)) == ["Studio", "Reading"])
    precondition(origins.filter { $0.0 == .book || $0.0 == .highlight }.allSatisfy { $0.1 == "Reading" })
    precondition(origins.filter { $0.0 == .correspondence }.allSatisfy { $0.1 == nil })
    // Searching from an open notebook always covers it and its book, whatever space was last chosen.
    let withOpen = local.including(reading.id)
    precondition(withOpen.space == .work && withOpen.includes(work.id) && withOpen.includes(reading.id))
    precondition(Set(results(withOpen).map(\.notebookID)).isSuperset(of: [work.id, reading.id]))
    precondition(Set(results(withOpen).map(\.kind)) == [.page, .book, .highlight])
    precondition(!local.includes(reading.id) && local.including(nil) == local)
    precondition(LibraryScope.all.including(reading.id) == .all)
    var registry = ThemeRegistry()
    func scan(_ scope: LibraryScope) -> ThemeLibrary.Scan {
        ThemeLibrary.scan(notebooks: root, current: reading, others: [work.id], registry: registry,
                          includeText: true, scope: scope) { _ in "f" }
    }
    let scoped = scan(local)
    precondition(scoped.sources.count == 1 && scoped.boost.isEmpty && scoped.titles.count == 1)
    precondition(ThemeCatalog.themes(scoped.items).map(\.name) == ["Client"])
    func suggestions(_ scope: LibraryScope) -> [String] {
        let input = scan(scope)
        return ThemeSuggester.suggest(input.sources, existing: [], registry: scope.registry(from: registry), boost: input.boost).map(\.key)
    }
    precondition(suggestions(local).isEmpty && suggestions(other).isEmpty && suggestions(.all) == ["jasmine"])
    registry.dismiss("Jasmine", in: .work)
    try ThemeStore(notebooks: root).save(registry)
    registry = ThemeStore(notebooks: root).load()
    precondition(local.registry(from: registry).isDismissed("jasmine") && !other.registry(from: registry).isDismissed("jasmine"))
    precondition(suggestions(.all) == ["jasmine"])
    // A suggestion dismissed for the whole library stays dismissed in every space.
    var everywhere = registry
    everywhere.dismiss("Jasmine")
    precondition([local, other, .all].allSatisfy { $0.registry(from: everywhere).isDismissed("jasmine") })
    let moved = LibrarySpace.assigning(labels, id: reading.id, to: .work)
    let combined = LibraryScope(spaceName: "Work", spaceData: moved, list: list)
    precondition(results(combined).contains { $0.target == .page(target, layer: nil) })
    precondition(suggestions(combined).isEmpty)
    let saved = try DomainPackage(root: root.appendingPathComponent(work.id.uuidString + ".grimoire")).load()
    precondition(saved.pages[0].links == [target])
    print("PASS: Space membership scopes pages, linked books, highlights, suggestions and dismissals while retaining cross-space links")
}
