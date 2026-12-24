import Foundation

/// KAN-113: accents, case, typos, phrases, exclusions and alternative handwriting readings.
func forgivingSearchTest() {
    precondition(SearchFold.fold("Coração") == "coracao" && SearchFold.fold("ALECRIM") == "alecrim")
    precondition(SearchFold.words("d'água, rose-mary!") == ["d", "agua", "rose", "mary"])

    let q = SearchQuery("lua \"full moon\" -sun -\"new moon\" Mercúrio")
    precondition(q.terms == ["lua", "mercurio"] && q.phrases == [["full", "moon"]] && q.excluded == [["sun"], ["new", "moon"]], "\(q)")
    precondition(SearchQuery("  -  ").isEmpty && SearchQuery("-sun").isEmpty && !SearchQuery("\"open quote").isEmpty)
    precondition(SearchQuery("\"open quote").phrases == [["open", "quote"]])

    // Typos scale with word length: none up to 3 letters, one up to 7, two after.
    precondition(SearchText.match("rosmary", "rosemary") == .fuzzy)
    precondition(SearchText.match("mecrury", "mercury") == .fuzzy, "a swap counts once")
    precondition(SearchText.match("cat", "car") == .none)
    precondition(SearchText.match("protecion", "protection") == .fuzzy && SearchText.match("prtcton", "protection") == .none)
    precondition(SearchText.match("alec", "alecrim") == .prefix && SearchText.match("crim", "alecrim") == .infix)
    precondition(SearchText.distance(Array("kitten".unicodeScalars), Array("sitting".unicodeScalars), limit: 3) == 3)
    precondition(SearchText.distance(Array("kitten".unicodeScalars), Array("sitting".unicodeScalars), limit: 2) == nil)

    let notebook = UUID()
    func page(_ name: String, _ text: String, alternatives: [String]? = nil) -> SearchItem {
        let record = RecognitionRecord(fingerprint: "f", text: text, language: "English", alternatives: alternatives)
        var doc = DomainDocument(); doc.id = notebook; doc.pages[0].name = name
        return UnifiedCorpus.items(notebook: doc, recognition: [doc.pages[0].id: record])[0]
    }
    let index = SearchIndex([
        page("Herbs", "Alecrim para proteção e coração"),
        page("Moon", "the full moon rises over the sea"),
        page("Order", "moon full of light"),
        page("Sun", "full moon and the sun"),
    ])
    func titles(_ text: String) -> [String] { index.search(SearchQuery(text)).map(\.item.title).sorted() }
    precondition(titles("alecrim") == ["Herbs"] && titles("coracao") == ["Herbs"] && titles("PROTECAO") == ["Herbs"])
    precondition(titles("protecao alecrin") == ["Herbs"], "typo and accents together")
    precondition(titles("\"full moon\"") == ["Moon", "Sun"], "a phrase matches only in that order")
    precondition(titles("\"full moon\" -sun") == ["Moon"])
    precondition(titles("moon -\"full moon\"") == ["Order"])

    // Alternative readings: 50 words the recognizer misread on its first guess.
    let words = ["rosemary", "mugwort", "lavender", "candle", "mercury", "jupiter", "saturn", "amethyst", "obsidian", "selenite",
                 "cinnamon", "sandalwood", "frankincense", "myrrh", "basil", "thyme", "sage", "yarrow", "vervain", "hyssop",
                 "alecrim", "arruda", "manjericao", "canela", "cravo", "lua", "estrela", "vela", "incenso", "pedra",
                 "quartzo", "ametista", "protecao", "amor", "prosperidade", "cura", "limpeza", "banho", "oracao", "altar",
                 "talisman", "pentacle", "chalice", "athame", "grimoire", "sigil", "rune", "tarot", "pendulum", "cauldron"]
    precondition(words.count == 50)
    var withAlternatives: [SearchItem] = [], firstGuessOnly: [SearchItem] = []
    for (i, word) in words.enumerated() {
        // A first guess far enough off that no typo allowance finds it.
        let misread = String(word.reversed()) + "x"
        withAlternatives.append(page("Misread \(i)", "note \(misread)", alternatives: ["note \(word)"]))
        firstGuessOnly.append(page("Misread \(i)", "note \(misread)"))
    }
    let before = SearchIndex(firstGuessOnly), after = SearchIndex(withAlternatives)
    let recallBefore = words.enumerated().filter { i, w in before.search(SearchQuery(w)).contains { $0.item.title == "Misread \(i)" } }.count
    let recallAfter = words.enumerated().filter { i, w in after.search(SearchQuery(w)).contains { $0.item.title == "Misread \(i)" } }.count
    precondition(recallBefore == 0 && recallAfter == 50, "recall \(recallBefore) → \(recallAfter)")
    // A first-guess match ranks above the same word found only among the alternatives.
    let ranked = SearchIndex([page("Alternative", "nothing here", alternatives: ["rosemary"]), page("First", "rosemary")]).search(SearchQuery("rosemary"))
    precondition(ranked.map(\.item.title) == ["First", "Alternative"] && ranked[1].alternativeOnly && !ranked[0].alternativeOnly)
    // Alternatives repeat only words the first reading lacks.
    precondition(RecognitionRecord(fingerprint: "f", text: "full moon", language: "English", alternatives: ["full noon", "fall moon"]).alternativeText == "noon fall")
    // Old records without alternatives still decode.
    let old = try! JSONDecoder().decode(RecognitionRecord.self, from: Data(#"{"fingerprint":"f","text":"lua","language":"English","updated":0}"#.utf8))
    precondition(old.alternatives == nil && old.lines == nil)
    print("PASS: KAN-113 forgiving search: accents and case, bounded typos, phrases, exclusions; alternative readings recall \(recallBefore)/50 → \(recallAfter)/50, first guess ranked higher")
}

/// KAN-112: one search over pages, books, highlights and correspondences.
func unifiedSearchTest() throws {
    var doc = DomainDocument(); doc.title = "Herbal"
    let pageID = doc.pages[0].id
    doc.pages[0].name = "Rosemary notes"
    var text = DomainLayer(name: "Caption", kind: .text); text.payload = Data("dried rosemary for protection".utf8)
    doc.pages[0].layers.append(text)
    doc.pages[0].created = Date(timeIntervalSince1970: 1_000_000)
    let lines = [RecognizedLine(text: "first line", x: 10, y: 10, width: 200, height: 20),
                 RecognizedLine(text: "burn rosemary at dusk", x: 10, y: 40, width: 200, height: 20)]
    let record = RecognitionRecord(fingerprint: "f", text: "first line\nburn rosemary at dusk", language: "English", lines: lines)

    let book = ReflowBook(title: "The Herbal", source: .epub, chapters: [
        BookChapter(title: "One", blocks: [BookBlock.paragraph("Of rosemary and its virtues."), BookBlock.paragraph("Rosemary again, a second time."),
                                            BookBlock.paragraph("Rosemary three."), BookBlock.paragraph("Rosemary four."), BookBlock.paragraph("Nothing.")])])
    var state = BookState()
    let mark = BookAnnotation(style: .highlight, colorHex: "#FFE066", start: BookPosition(chapter: 0, block: 0, offset: 3),
                              end: BookPosition(chapter: 0, block: 0, offset: 11), excerpt: "rosemary", created: Date(timeIntervalSince1970: 2_000_000))
    state.annotations = [mark]
    var table = CorrespondenceTable(name: "Herbs", columns: ["Planet"])
    let entry = CorrespondenceEntry(name: "Rosemary", values: ["Planet": "Sun"])
    table.entries = [entry]

    let items = UnifiedCorpus.items(notebook: doc, recognition: [pageID: record])
        + UnifiedCorpus.items(book: book, state: state) + UnifiedCorpus.items(tables: [table])
    let index = SearchIndex(items)
    let results = index.search(SearchQuery("rosemary"))
    let groups = SearchIndex.group(results, perBook: 3)
    precondition(groups.map(\.kind) == [.page, .book, .highlight, .correspondence], "\(groups.map(\.kind))")
    // The page matches in its name, a text box and its handwriting, and is still one result.
    precondition(groups[0].results.count == 1 && groups[2].results.count == 1 && groups[3].results.count == 1)
    precondition(groups[1].results.count == 3 && groups[1].total == 4, "at most three passages of one book")

    // Every result opens the right place.
    guard case .highlight(let link) = groups[2].results[0].item.target else { preconditionFailure() }
    precondition(link.annotation == mark.id && link.start == mark.start && link.end == mark.end)
    guard case .book(let passage) = groups[1].results[0].item.target else { preconditionFailure() }
    precondition(book.excerpt(from: passage.start, to: passage.end).localizedCaseInsensitiveContains("rosemary"),
                 "a passage is held by its place in the text, not a page number, so a font change cannot move it")
    guard case .correspondence(let t, let e) = groups[3].results[0].item.target else { preconditionFailure() }
    precondition(t == table.id && e == entry.id)
    // A match in handwriting opens at its line; one in a text box selects the box.
    let dusk = index.search(SearchQuery("dusk"))
    precondition(dusk.count == 1 && dusk[0].line == lines[1])
    let dried = index.search(SearchQuery("dried"))
    guard case .page(let address, let layer) = dried[0].item.target else { preconditionFailure() }
    precondition(address.pageID == pageID && layer == text.id)
    precondition(dried[0].snippet.contains("dried rosemary"))

    // Filters: type, notebook, book, dates.
    var filters = SearchFilters(); filters.kinds = [.highlight]
    precondition(index.search(SearchQuery("rosemary"), filters: filters).map(\.item.kind) == [.highlight])
    filters = SearchFilters(); filters.notebookID = doc.id
    precondition(index.search(SearchQuery("rosemary"), filters: filters).allSatisfy { $0.item.kind == .page })
    filters = SearchFilters(); filters.bookID = book.id
    precondition(Set(index.search(SearchQuery("rosemary"), filters: filters).map(\.item.kind)) == [.book, .highlight])
    filters = SearchFilters(); filters.from = Date(timeIntervalSince1970: 1_500_000)
    precondition(index.search(SearchQuery("rosemary"), filters: filters).map(\.item.kind) == [.highlight], "dated items only, after the start")

    // Built from the saved library: notebook package, recognition, books and tables.
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("unified-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let package = DomainPackage(root: root.appendingPathComponent(doc.id.uuidString + ".grimoire"))
    try package.save(doc)
    try package.recognitionStore.save(record, page: pageID)
    let library = BookLibrary(notebooks: root)
    try library.save(book, images: [:]); try library.saveState(state, for: book.id)
    try CorrespondenceLibrary(notebooks: root).save([table])
    let built = UnifiedCorpus.build(notebooks: root, current: DomainDocument(), others: [doc.id]) { _ in "f" }
    precondition(built.unreadable == 0)
    let fromDisk = SearchIndex.group(SearchIndex(built.items).search(SearchQuery("dusk rosemary")))
    precondition(fromDisk.count == 1 && fromDisk[0].results[0].item.title == "Rosemary notes")
    let stale = UnifiedCorpus.build(notebooks: root, current: DomainDocument(), others: [doc.id]) { _ in "changed" }
    precondition(SearchIndex(stale.items).search(SearchQuery("dusk")).isEmpty, "handwriting is used only while the page still matches")

    // A 500-page library with a long book: time one search.
    var big: [SearchItem] = []
    let vocabulary = (0..<4000).map { "word\($0)x" } + ["rosemary", "mugwort", "candle", "protection", "mercury"]
    var seed: UInt64 = 42
    func next() -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) }
    for n in 0..<500 {
        var d = DomainDocument(); d.pages[0].name = "Page \(n)"
        let body = (0..<150).map { _ in vocabulary[next() % vocabulary.count] }.joined(separator: " ")
        big += UnifiedCorpus.items(notebook: d, recognition: [d.pages[0].id: RecognitionRecord(fingerprint: "f", text: body, language: "English",
                                                                                             alternatives: [(0..<20).map { _ in vocabulary[next() % vocabulary.count] }.joined(separator: " ")])])
    }
    let longBook = ReflowBook(title: "Long", source: .epub, chapters: (0..<20).map { c in
        BookChapter(title: "C\(c)", blocks: (0..<100).map { _ in BookBlock.paragraph((0..<60).map { _ in vocabulary[next() % vocabulary.count] }.joined(separator: " ")) })
    })
    big += UnifiedCorpus.items(book: longBook, state: BookState())
    let buildStart = Date()
    let bigIndex = SearchIndex(big)
    let buildTime = Date().timeIntervalSince(buildStart)
    let searchStart = Date()
    let found = SearchIndex.group(bigIndex.search(SearchQuery("rosmary candle")))
    let searchTime = Date().timeIntervalSince(searchStart)
    precondition(!found.isEmpty)
    print(String(format: "PASS: KAN-112 one search over pages, books, highlights and correspondences, grouped and filtered, opening at the line, layer, passage or highlight; 500 pages + 2000 paragraphs indexed in %.2fs, searched in %.3fs (Linux, unoptimized)", buildTime, searchTime))
}

/// KAN-114: hand tags, #themes in handwriting, suggestions, rename and merge, backup.
func themesTest() throws {
    precondition(Themes.hashtags(in: "Tonight #lua and #Mercúrio, C# no, # nope, ##twice #rose_oil #-") == ["lua", "Mercúrio", "rose oil"], "a doubled ## starts no theme")
    precondition(ThemeName.clean("  #  Full   Moon ") == "Full Moon" && ThemeName.clean("#") == nil && ThemeName.key("Mercúrio") == ThemeName.key("mercurio"))
    precondition(Themes.adding("Lua", to: ["lua"]) == ["lua"] && Themes.adding("moon", to: nil) == ["moon"])
    precondition(Themes.removing("LUA", from: ["lua"]) == nil)
    // Merging "herbs" into "herbalism" keeps one of each.
    precondition(Themes.renaming("herbs", to: "herbalism", in: ["herbs", "Herbalism", "moon"]) == ["herbalism", "moon"])

    // A handwritten #lua tags its page.
    var doc = DomainDocument(); doc.title = "Moon book"
    let pageID = doc.pages[0].id
    let items = ThemeCatalog.items(notebook: doc, recognized: [pageID: "tonight #lua"])
    precondition(items.count == 1 && items[0].handwritten == ["lua"] && items[0].allThemes == ["lua"])

    // Renaming a theme that came from handwriting: the ink keeps "#lua", the theme follows its new name.
    var registry = ThemeRegistry()
    registry.rename("lua", to: "Moon")
    precondition(ThemeCatalog.items(notebook: doc, recognized: [pageID: "#lua"], registry: registry)[0].allThemes == ["Moon"])
    registry.rename("Moon", to: "Lua")
    precondition(ThemeName.key(registry.resolve("lua")) == "lua" && registry.resolve("moon") == "Lua", "renaming back makes no loop")
    registry.rename("Lua", to: "Moon")
    precondition(registry.resolve("lua") == "Moon" && ThemeName.key(registry.resolve("moon")) == "moon")

    // Merging two themes keeps every item once.
    var a = ThemeItem(ref: .page(PageAddress(notebookID: doc.id, pageID: UUID())), title: "A", subtitle: "", themes: ["herbs"], date: Date())
    var b = ThemeItem(ref: .page(PageAddress(notebookID: doc.id, pageID: UUID())), title: "B", subtitle: "", themes: ["herbalism", "herbs"], date: Date())
    let c = ThemeItem(ref: .book(UUID()), title: "C", subtitle: "", themes: ["Herbalism"], date: nil)
    a.themes = Themes.renaming("herbs", to: "herbalism", in: a.themes) ?? []
    b.themes = Themes.renaming("herbs", to: "herbalism", in: b.themes) ?? []
    let merged = ThemeCatalog.themes([a, b, c])
    precondition(merged.count == 1 && merged[0].count == 3 && Set(merged[0].items.map(\.title)) == ["A", "B", "C"] && merged[0].name == "herbalism")
    precondition(merged[0].items.last?.title == "C", "newest first, undated last")

    // Suggestions: a word on five pages is suggested, one said many times on one page is not.
    var sources: [ThemeSource] = []
    let notebook = UUID()
    for n in 0..<5 { sources.append(ThemeSource(ref: .page(PageAddress(notebookID: notebook, pageID: UUID())), text: "Candles for the work, page \(n)")) }
    sources.append(ThemeSource(ref: .page(PageAddress(notebookID: notebook, pageID: UUID())), text: Array(repeating: "obsidian", count: 40).joined(separator: " ")))
    // Book text alone never suggests a theme.
    let book = UUID()
    for _ in 0..<3 { sources.append(ThemeSource(ref: .book(UUID()), text: "chapter heading")) }
    // A correspondence name needs one place fewer.
    sources.append(ThemeSource(ref: .page(PageAddress(notebookID: notebook, pageID: UUID())), text: "Mugwort tea"))
    sources.append(ThemeSource(ref: .highlight(book: book, annotation: UUID()), text: "mugwort by the river"))
    var suggestions = ThemeSuggester.suggest(sources, existing: [], registry: ThemeRegistry(), boost: ["mugwort"])
    let keys = suggestions.map(\.key)
    precondition(keys.contains("candle"), "\"candles\" and \"candle\" count once: \(keys)")
    precondition(!keys.contains("obsidian") && !keys.contains("chapter") && !keys.contains("the") && !keys.contains("for"), "\(keys)")
    precondition(keys.contains("mugwort") && suggestions.first { $0.key == "mugwort" }!.boosted)
    let candle = suggestions.first { $0.key == "candle" }!
    precondition(candle.sources == 5 && candle.items.count == 5 && candle.name == "candle")
    // Portuguese stop words never count; plurals in -ões fold to -ão.
    precondition(ThemeSuggester.singular("orações") == "oração" && ThemeSuggester.stopWords.contains("que") && ThemeSuggester.stopWords.contains("nao"))

    // Accepting tags every listed item; then it is a theme, not a suggestion.
    let accepted = candle.items.map { ref in ThemeItem(ref: ref, title: "", subtitle: "", themes: Themes.adding(candle.name, to: nil) ?? [], date: nil) }
    precondition(ThemeCatalog.themes(accepted).first?.count == 5)
    suggestions = ThemeSuggester.suggest(sources, existing: Set(ThemeCatalog.themes(accepted).map(\.key)), registry: ThemeRegistry(), boost: ["mugwort"])
    precondition(!suggestions.contains { $0.key == "candle" })
    // Dismissing keeps it from coming back after indexing again.
    var dismissing = ThemeRegistry(); dismissing.dismiss("Mugwort")
    precondition(!ThemeSuggester.suggest(sources, existing: [], registry: dismissing, boost: ["mugwort"]).contains { $0.key == "mugwort" })

    // Themes survive a backup and restore: page tags, book and highlight themes, and the registry.
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("themes-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let notebooks = root.appendingPathComponent("Notebooks"), restored = root.appendingPathComponent("Restored")
    let archives = root.appendingPathComponent("Archives"), brushes = root.appendingPathComponent("Brushes")
    for dir in [notebooks, restored, archives, brushes] { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    doc.pages[0].tags = ["herbalism"]
    try DomainPackage(root: notebooks.appendingPathComponent(doc.id.uuidString + ".grimoire")).save(doc)
    let reflow = ReflowBook(title: "Herbal", source: .epub, chapters: [BookChapter(title: "One", blocks: [BookBlock.paragraph("Text")])])
    var state = BookState(); state.themes = ["herbalism"]
    var mark = BookAnnotation(style: .highlight, colorHex: "#FFE066", start: BookPosition(chapter: 0, block: 0, offset: 0),
                              end: BookPosition(chapter: 0, block: 0, offset: 4), excerpt: "Text", created: Date())
    mark.themes = ["Moon"]; state.annotations = [mark]
    try BookLibrary(notebooks: notebooks).save(reflow, images: [:]); try BookLibrary(notebooks: notebooks).saveState(state, for: reflow.id)
    try ThemeStore(notebooks: notebooks).save(registry.merging(dismissing))
    let backup = root.appendingPathComponent("Backup")
    try PortableBackup.make(at: backup, notebooks: notebooks, archives: archives, brushes: brushes)
    let report = try PortableBackup.restore(from: backup, notebooks: restored, archives: archives, brushes: brushes)
    precondition(report.contains("0 failed"), report)
    let back = try DomainPackage(root: restored.appendingPathComponent(doc.id.uuidString + ".grimoire")).load()
    let backState = BookLibrary(notebooks: restored).state(reflow.id)
    precondition(back.pages[0].tags == ["herbalism"] && backState.themes == ["herbalism"] && backState.annotations[0].themes == ["Moon"])
    let backRegistry = ThemeStore(notebooks: restored).load()
    precondition(backRegistry.isDismissed("mugwort") && backRegistry.resolve("lua") == "Moon")
    print("PASS: KAN-114 themes: #themes from handwriting, rename and merge without duplicates, suggestions by distinct pages and books with stop words, plurals and correspondence boost, accept and dismiss, backup round trip")
}

/// KAN-115: the theme graph, its period filter, list rows and cached layout.
func themeGraphTest() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let old = now.addingTimeInterval(-400 * 86_400), recent = now.addingTimeInterval(-3 * 86_400)
    let notebook = UUID()
    func item(_ themes: [String], _ date: Date?) -> ThemeItem {
        ThemeItem(ref: .page(PageAddress(notebookID: notebook, pageID: UUID())), title: "", subtitle: "", themes: themes, date: date)
    }
    let items = [item(["Moon", "Silver"], recent), item(["Moon", "Silver"], recent), item(["Moon"], old), item(["Sun"], old), item(["Sun", "Gold"], recent)]
    let graph = ThemeGraph.build(items: items, now: now)
    precondition(graph.nodes.map(\.name) == ["Moon", "Silver", "Sun", "Gold"] && graph.nodes[0].count == 3, "\(graph.nodes.map(\.name))")
    precondition(graph.shared(0, 1) == 2 && graph.shared(2, 3) == 1 && graph.shared(0, 2) == 0 && graph.edges.count == 2)
    let rows = graph.rows
    precondition(rows[0].node.name == "Moon" && rows[0].connected == ["Silver"] && rows[2].connected == ["Gold"])
    let month = ThemeGraph.build(items: items, period: .month, now: now)
    precondition(month.nodes.first { $0.name == "Moon" }?.count == 2 && month.nodes.first { $0.name == "Sun" }?.count == 1)

    // Suggested themes appear only when asked for, flagged, and after accepted ones.
    let suggestion = ThemeSuggestion(name: "candle", key: "candle", sources: 3, score: 3, items: [items[0].ref, items[1].ref], boosted: false)
    precondition(!ThemeGraph.build(items: items, suggestions: [suggestion], now: now).nodes.contains { $0.suggested })
    let withSuggested = ThemeGraph.build(items: items, suggestions: [suggestion], now: now, includeSuggested: true)
    precondition(withSuggested.nodes.last?.suggested == true && withSuggested.shared(0, withSuggested.nodes.count - 1) == 2)

    // 100 themes: the 30 most active are shown, and the cached layout opens without laying out again.
    var many: [ThemeItem] = []
    for t in 0..<100 { for k in 0...(t % 7) { many.append(item(["theme\(t)", "theme\((t + k) % 100)"], recent)) } }
    let start = Date()
    let big = ThemeGraph.build(items: many, now: now)
    precondition(big.nodes.count == 30 && big.hidden == 70)
    let snapshot = ThemeGraphSnapshot(period: .all, includeSuggested: false, graph: big)
    let layoutTime = Date().timeIntervalSince(start)
    precondition(snapshot.valid && snapshot.points.allSatisfy { abs($0.x) <= 1.0001 && abs($0.y) <= 1.0001 })
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("theme-graph-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let cache = ThemeGraphCache(notebooks: root)
    try cache.save(snapshot)
    let loadStart = Date()
    let cached = cache.load(.all, includeSuggested: false)
    let loadTime = Date().timeIntervalSince(loadStart)
    precondition(cached == snapshot && cache.load(.month, includeSuggested: false) == nil)
    let again = ThemeGraphSnapshot(period: .all, includeSuggested: false, graph: big, previous: cached)
    precondition(again.xs == snapshot.xs, "an unchanged graph keeps its layout")
    precondition(big.layout().map(\.x) == snapshot.xs, "the layout is the same every time")
    print(String(format: "PASS: KAN-115 theme graph: sizes, shared lines, period filter, suggested nodes, list rows; 100 themes built and laid out in %.3fs, cached graph read in %.4fs", layoutTime, loadTime))
}

extension BookBlock {
    static func paragraph(_ text: String) -> BookBlock { BookBlock(kind: .paragraph, runs: [BookRun(text: text)]) }
}

extension ThemeRegistry {
    func merging(_ other: ThemeRegistry) -> ThemeRegistry { var r = self; r.merge(other); return r }
}

/// KAN-168: a book open in the reader keeps a theme renamed, merged or accepted elsewhere, and
/// its own place, when it next saves.
func openBookThemesTest() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("open-themes-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let library = BookLibrary(notebooks: root)
    let book = ReflowBook(title: "Herbal", source: .epub, chapters: [BookChapter(title: "One", blocks: (0..<9).map { BookBlock.paragraph("Rosemary \($0)") })])
    try library.save(book, images: [:])
    func at(_ block: Int) -> BookPosition { BookPosition(chapter: 0, block: block, offset: 0) }
    func mark(_ block: Int, _ themes: [String]?) -> BookAnnotation {
        var m = BookAnnotation(style: .highlight, colorHex: "#FFE066", start: at(block), end: BookPosition(chapter: 0, block: block, offset: 8), excerpt: "Rosemary", created: Date(timeIntervalSince1970: 0))
        m.themes = themes
        return m
    }
    var saved = BookState()
    saved.themes = ["Moon"]; saved.position = at(1)
    saved.annotations = [mark(1, ["moon", "Herbs"]), mark(2, nil)]
    saved.orphans = [mark(3, ["Moon"])]
    try library.saveState(saved, for: book.id)

    // The reader loads the state, turns pages and adds a mark that only it has yet.
    var reader = library.state(book.id)
    reader.position = at(5); reader.furthest = at(6); reader.annotations.append(mark(5, ["New"]))
    reader.annotations[0].note = "Written while reading"
    // Meanwhile the theme is renamed in the file, and one is accepted for the second mark.
    var changed = library.state(book.id)
    changed.themes = ["Lua"]; changed.annotations[0].themes = ["Lua", "Herbs"]; changed.annotations[1].themes = ["Sun"]
    changed.orphans?[0].themes = ["Lua"]
    try library.saveState(changed, for: book.id)

    try library.saveState(reader.adoptingThemes(from: library.state(book.id)), for: book.id)
    let kept = library.state(book.id)
    precondition(kept.themes == ["Lua"], "the book's theme came back as \(kept.themes ?? [])")
    precondition(kept.annotations.map(\.themes) == [["Lua", "Herbs"], ["Sun"], ["New"]], "\(kept.annotations.map(\.themes))")
    precondition(kept.orphans?.map(\.themes) == [["Lua"]])
    precondition(kept.position == at(5) && kept.furthest == at(6), "the reading place is the reader's")
    precondition(kept.annotations.map(\.start) == [at(1), at(2), at(5)] && kept.annotations[0].note == "Written while reading")

    // Themes taken away elsewhere go here too; a mark deleted here does not come back.
    changed.themes = nil; changed.annotations[0].themes = nil
    var fewer = reader; fewer.annotations.remove(at: 1)
    let adopted = fewer.adoptingThemes(from: changed)
    precondition(adopted.themes == nil && adopted.annotations.map(\.themes) == [nil, ["New"]])
    precondition(reader.adoptingThemes(from: reader) == reader)
    print("PASS: KAN-168 an open book keeps themes changed elsewhere, and its own place, marks and notes")
}
