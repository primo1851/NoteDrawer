import Foundation

// One search over everything (KAN-112): handwritten, typed and printed pages, the full text of imported
// books, highlights with their notes, and the correspondence tables, from one box. Results are
// grouped by type, and each opens at its exact place. Derived data only, rebuilt offline from
// the saved files each time search opens, so it never goes stale.

enum SearchKind: String, CaseIterable, Codable, Identifiable {
    case page, book, highlight, correspondence
    var id: String { rawValue }
    var title: String {
        switch self {
        case .page: return "Pages"
        case .book: return "Books"
        case .highlight: return "Highlights"
        case .correspondence: return "Correspondences"
        }
    }
}

/// Where a result opens.
enum SearchTarget: Equatable {
    /// A page; the layer when the match is in a text box.
    case page(PageAddress, layer: UUID?)
    /// A passage of a book, which stays put through font and size changes.
    case book(BookLink)
    /// A highlight, opened where it is now and flashed.
    case highlight(BookLink)
    case correspondence(table: UUID, entry: UUID)
}

/// A piece of text in an item, with how much a match there counts.
struct SearchField: Equatable {
    enum Source: Equatable {
        case title, meta, text(UUID), handwriting, alternative, printed, body, note
    }
    var source: Source
    var text: String
    var weight: Double
    var words: [String]

    init(_ source: Source, _ text: String, weight: Double) {
        self.source = source; self.text = text; self.weight = weight
        words = SearchFold.words(text)
    }
}

struct SearchItem: Identifiable, Equatable {
    var id: String
    var kind: SearchKind
    var target: SearchTarget
    var title: String
    var subtitle: String
    var fields: [SearchField]
    var date: Date? = nil
    var notebookID: UUID? = nil
    var bookID: UUID? = nil
    var themes: [String] = []
    /// Recognized lines of a page, to open at the matching line.
    var lines: [RecognizedLine]? = nil
}

struct SearchFilters: Equatable {
    var kinds: Set<SearchKind> = Set(SearchKind.allCases)
    var notebookID: UUID? = nil
    var bookID: UUID? = nil
    /// Inclusive day range; items without a date are left out while a range is set.
    var from: Date? = nil
    var to: Date? = nil
    var theme: String? = nil

    func allows(_ item: SearchItem) -> Bool {
        guard kinds.contains(item.kind) else { return false }
        if let notebookID, item.notebookID != notebookID { return false }
        if let bookID, item.bookID != bookID { return false }
        if from != nil || to != nil {
            guard let date = item.date else { return false }
            if let from, date < from { return false }
            if let to, date > to { return false }
        }
        if let theme, !Themes.contains(item.themes, theme) { return false }
        return true
    }

    var isDefault: Bool { self == SearchFilters() }
}

struct SearchResult: Identifiable, Equatable {
    var item: SearchItem
    var score: Double
    /// The field the best match is in, as one line around the match.
    var snippet: String
    /// Whether the best match is only in an alternative reading of the handwriting.
    var alternativeOnly: Bool
    /// Whether the best match is in the PDF's own printed text, not in what was written on it.
    var printed = false
    /// The recognized line to show when the page opens.
    var line: RecognizedLine?
    var id: String { item.id }
}

struct SearchGroup: Identifiable, Equatable {
    var kind: SearchKind
    var results: [SearchResult]
    /// Matches in the group before the list was shortened.
    var total: Int
    var id: String { kind.rawValue }
}

struct SearchIndex {
    private(set) var items: [SearchItem]
    /// Folded word to the items holding it, in item order.
    private var postings: [String: [Int]] = [:]

    init(_ items: [SearchItem]) {
        self.items = items
        for (index, item) in items.enumerated() {
            var seen = Set<String>()
            for field in item.fields { for word in field.words where seen.insert(word).inserted { postings[word, default: []].append(index) } }
        }
    }

    var isEmpty: Bool { items.isEmpty }
    var wordCount: Int { postings.count }

    /// Words of the index matching a query word, with how well.
    private func candidates(_ term: String) -> [String: WordMatch] {
        var out: [String: WordMatch] = [:]
        if postings[term] != nil { out[term] = .exact }
        let limit = SearchText.allowedEdits(term.count)
        guard term.count >= 2 else { return out }
        for word in postings.keys where word != term {
            // Cheap length check first: a fuzzy match is within `limit` letters of the term's length.
            if word.count < term.count - limit { continue }
            let m = SearchText.match(term, word)
            if m != .none { out[word] = m }
        }
        return out
    }

    private static func union(_ lists: [[Int]]) -> Set<Int> {
        var s = Set<Int>(); for l in lists { s.formUnion(l) }; return s
    }

    /// Ranked matches for the query, best first. Every plain word must match somewhere in an
    /// item (typos allowed), every phrase must appear as written, and no excluded word may.
    func search(_ query: SearchQuery, filters: SearchFilters = SearchFilters()) -> [SearchResult] {
        guard !query.isEmpty else { return [] }
        var termMatches: [[String: WordMatch]] = []
        var allowed: Set<Int>? = nil
        func narrow(_ set: Set<Int>) { allowed = allowed.map { $0.intersection(set) } ?? set }
        for term in query.terms {
            let c = candidates(term)
            termMatches.append(c)
            narrow(Self.union(c.keys.compactMap { postings[$0] }))
            if allowed?.isEmpty == true { return [] }
        }
        for phrase in query.phrases {
            // Every word but the last as written; the last may still be being typed.
            var set: Set<Int>? = nil
            for (k, word) in phrase.enumerated() {
                let lists: [[Int]] = k == phrase.count - 1
                    ? postings.filter { $0.key == word || (word.count >= 2 && $0.key.hasPrefix(word)) }.map(\.value)
                    : [postings[word] ?? []]
                let s = Self.union(lists)
                set = set.map { $0.intersection(s) } ?? s
            }
            narrow(set ?? [])
            if allowed?.isEmpty == true { return [] }
        }
        var results: [SearchResult] = []
        for index in (allowed ?? []).sorted() {
            let item = items[index]
            guard filters.allows(item) else { continue }
            if query.excluded.contains(where: { ex in item.fields.contains { SearchText.contains(phrase: ex, in: $0.words) && (ex.count > 1 || $0.words.contains(ex[0])) } }) { continue }
            if !query.phrases.allSatisfy({ p in item.fields.contains { SearchText.contains(phrase: p, in: $0.words) } }) { continue }
            var score = 0.0
            var fieldScores = [Double](repeating: 0, count: item.fields.count)
            var complete = true
            for matches in termMatches {
                var best = 0.0, bestField = -1
                for (f, field) in item.fields.enumerated() {
                    for word in field.words {
                        guard let m = matches[word] else { continue }
                        let value = Double(m.rawValue) * field.weight
                        if value > best { best = value; bestField = f }
                    }
                }
                if bestField < 0 { complete = false; break }
                score += best
                fieldScores[bestField] += best
            }
            guard complete else { continue }
            for phrase in query.phrases {
                for (f, field) in item.fields.enumerated() where SearchText.contains(phrase: phrase, in: field.words) {
                    let value = 5 * Double(phrase.count) * field.weight
                    score += value; fieldScores[f] += value
                    break
                }
            }
            let bestField = fieldScores.indices.max { fieldScores[$0] < fieldScores[$1] } ?? 0
            let field = item.fields.isEmpty ? nil : item.fields[bestField]
            let alternativeOnly = field?.source == .alternative
            var line: RecognizedLine? = nil
            if let lines = item.lines, field?.source == .handwriting || alternativeOnly { line = RecognizedLine.first(lines, matching: query) }
            var hit = item
            if case .text(let layer)? = field?.source, case .page(let address, _) = item.target { hit.target = .page(address, layer: layer) }
            results.append(SearchResult(item: hit, score: score, snippet: field.map { SearchText.snippet($0.text, query: query) } ?? "",
                                        alternativeOnly: alternativeOnly, printed: field?.source == .printed, line: line))
        }
        results.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            let da = a.item.date ?? .distantPast, db = b.item.date ?? .distantPast
            return da != db ? da > db : a.item.id < b.item.id
        }
        return results
    }

    /// Results by type in a fixed order. At most `perBook` passages of each book, so one long
    /// book cannot fill the Books group, and at most `perGroup` results in each group.
    static func group(_ results: [SearchResult], perGroup: Int = 50, perBook: Int = 3) -> [SearchGroup] {
        var buckets: [SearchKind: [SearchResult]] = [:]
        var totals: [SearchKind: Int] = [:]
        var passages: [UUID: Int] = [:]
        for result in results {
            let kind = result.item.kind
            totals[kind, default: 0] += 1
            if kind == .book, let book = result.item.bookID {
                passages[book, default: 0] += 1
                if passages[book]! > perBook { continue }
            }
            if buckets[kind, default: []].count < perGroup { buckets[kind, default: []].append(result) }
        }
        return SearchKind.allCases.compactMap { kind in
            guard let list = buckets[kind], !list.isEmpty else { return nil }
            return SearchGroup(kind: kind, results: list, total: totals[kind] ?? list.count)
        }
    }
}

// MARK: - Building the items

enum UnifiedCorpus {
    /// One item per page: its name, tags and fields, typed text and recognized handwriting,
    /// with the recognizer's other readings counted for less, and the printed text of a PDF page.
    static func items(notebook doc: DomainDocument, recognition: [UUID: RecognitionRecord],
                      registry: ThemeRegistry = ThemeRegistry(), printed: [UUID: String] = [:]) -> [SearchItem] {
        doc.pages.enumerated().map { index, page in
            let name = page.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = name.isEmpty ? "Page \(index + 1)" : name
            let record = recognition[page.id]
            let themes = registry.resolved((page.tags ?? []) + (record.map { Themes.hashtags(in: $0.text) } ?? []))
            var fields = [SearchField(.title, name, weight: 3)]
            let meta = themes.map { "#" + $0 } + (page.objectLinks ?? []).map(\.title)
                + (page.properties ?? [:]).sorted { $0.key < $1.key }.map { $0.key + ": " + $0.value }
            if !meta.isEmpty { fields.append(SearchField(.meta, meta.joined(separator: " · "), weight: 2)) }
            func visit(_ layers: [DomainLayer]) {
                for layer in layers {
                    if layer.kind == .text, let text = layer.payload.flatMap({ String(data: $0, encoding: .utf8) }),
                       !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        fields.append(SearchField(.text(layer.id), text, weight: 1))
                    }
                    visit(layer.children)
                }
            }
            visit(page.layers)
            if let record, !record.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fields.append(SearchField(.handwriting, record.text, weight: 1))
                let other = record.alternativeText
                if !other.isEmpty { fields.append(SearchField(.alternative, other, weight: 0.4)) }
            }
            // Last, so the owner's own words win a tie. Its #words are the book's, not themes.
            if let text = printed[page.id] { fields.append(SearchField(.printed, text, weight: 1)) }
            return SearchItem(id: "page:" + doc.id.uuidString + "/" + page.id.uuidString, kind: .page,
                              target: .page(PageAddress(notebookID: doc.id, pageID: page.id), layer: nil),
                              title: title, subtitle: doc.title, fields: fields, date: page.created,
                              notebookID: doc.id, themes: themes, lines: record?.lines)
        }
    }

    /// One item per paragraph of the book, one for its title, and one per highlight.
    static func items(book: ReflowBook, state: BookState, registry: ThemeRegistry = ThemeRegistry()) -> [SearchItem] {
        let bookThemes = registry.resolved(state.themes ?? [])
        let start = BookPosition(chapter: 0, block: 0, offset: 0)
        var out: [SearchItem] = [SearchItem(
            id: "book:" + book.id.uuidString, kind: .book,
            target: .book(BookLink(bookID: book.id, start: state.position ?? start, end: state.position ?? start)),
            title: book.title, subtitle: book.author ?? "Book",
            fields: [SearchField(.title, book.title, weight: 3), SearchField(.meta, ([book.author ?? ""] + bookThemes.map { "#" + $0 }).joined(separator: " "), weight: 2)],
            date: state.lastRead, bookID: book.id, themes: bookThemes)]
        for (c, chapter) in book.chapters.enumerated() {
            for (b, block) in chapter.blocks.enumerated() where !block.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let from = BookPosition(chapter: c, block: b, offset: 0)
                let to = BookPosition(chapter: c, block: b, offset: block.text.count)
                out.append(SearchItem(id: "book:\(book.id.uuidString)/\(c).\(b)", kind: .book,
                                      target: .book(BookLink(bookID: book.id, start: from, end: to)),
                                      title: book.title, subtitle: chapter.title,
                                      fields: [SearchField(.body, block.text, weight: 1)],
                                      date: state.lastRead, bookID: book.id, themes: bookThemes))
            }
        }
        for mark in state.annotations {
            let themes = registry.resolved(mark.themes ?? [])
            var fields = [SearchField(.body, mark.excerpt, weight: 1.5)]
            if let note = mark.note, !note.isEmpty { fields.append(SearchField(.note, note, weight: 1.5)) }
            if !themes.isEmpty { fields.append(SearchField(.meta, themes.map { "#" + $0 }.joined(separator: " "), weight: 2)) }
            out.append(SearchItem(id: "highlight:" + mark.id.uuidString, kind: .highlight,
                                  target: .highlight(BookLink(bookID: book.id, start: mark.start, end: mark.end, annotation: mark.id)),
                                  title: mark.excerpt.split(whereSeparator: { $0.isWhitespace }).joined(separator: " "),
                                  subtitle: book.title, fields: fields, date: mark.modified ?? mark.created,
                                  bookID: book.id, themes: themes))
        }
        return out
    }

    /// One item per correspondence entry, by its name and values.
    static func items(tables: [CorrespondenceTable]) -> [SearchItem] {
        tables.flatMap { table in
            table.entries.map { entry in
                let values = table.columns.compactMap { column in entry.value(column).map { column + ": " + $0 } }
                return SearchItem(id: "correspondence:\(table.id.uuidString)/\(entry.id.uuidString)", kind: .correspondence,
                                  target: .correspondence(table: table.id, entry: entry.id), title: entry.name, subtitle: table.name,
                                  fields: [SearchField(.title, entry.name, weight: 3), SearchField(.body, values.joined(separator: " · "), weight: 1)])
            }
        }
    }

    /// Everything in the library: the open notebook as it is now, the others as saved, every
    /// book and the correspondence tables. Handwriting is used only while its page still matches
    /// the recognition record; `unread` lists the pages with handwriting and no record that matches.
    /// Printed text comes from `printed`, and `unreadPrint` lists the notebooks with PDF pages it
    /// has not read yet.
    static func build(notebooks root: URL, current: DomainDocument, others: [UUID],
                      scope: LibraryScope = .all, printed: PrintedTextStore? = nil, fingerprint: (DomainPage) -> String?)
        -> (items: [SearchItem], unreadable: Int, readers: [UUID: Set<UUID>], unread: [PageAddress], unreadPrint: [UUID]) {
        let registry = ThemeStore(notebooks: root).load()
        var items: [SearchItem] = []
        var readers: [UUID: Set<UUID>] = [:]
        var unread: [PageAddress] = []
        var unreadPrint: [UUID] = []
        let unreadable = scope.visit(notebooks: root, current: current, others: others) { doc in
            if let book = doc.bookID { readers[book, default: []].insert(doc.id) }
            let records = recognition(root: root, doc: doc, fingerprint: fingerprint)
            let print = printed?.split(doc) ?? (texts: [:], unread: [])
            if !print.unread.isEmpty { unreadPrint.append(doc.id) }
            items += self.items(notebook: doc, recognition: records, registry: registry, printed: print.texts)
            unread += doc.pages.filter { records[$0.id] == nil && $0.hasRecognizableArtwork }
                .map { PageAddress(notebookID: doc.id, pageID: $0.id) }
        } book: { book, state in
            items += self.items(book: book, state: state, registry: registry)
        }
        if scope.includesCorrespondences {
            items += self.items(tables: CorrespondenceLibrary(notebooks: root).load())
        }
        return (items, unreadable, readers, unread, unreadPrint)
    }

    /// The spaces a result belongs to: its notebook's, or those of the notebooks reading its book.
    /// nil when it is in none.
    static func origin(_ item: SearchItem, readers: [UUID: Set<UUID>], spaces: [UUID: LibrarySpace],
                       list: SpaceList) -> String? {
        let notebooks: Set<UUID> = item.notebookID.map { [$0] } ?? item.bookID.flatMap { readers[$0] } ?? []
        let found = Set(notebooks.compactMap { spaces[$0] })
        let names = list.spaces.filter(found.contains).map(list.name)
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    /// A notebook's recognition records whose page artwork is unchanged since recognition.
    static func recognition(root: URL, doc: DomainDocument, fingerprint: (DomainPage) -> String?) -> [UUID: RecognitionRecord] {
        let store = DomainPackage(root: root.appendingPathComponent(doc.id.uuidString + ".grimoire")).recognitionStore
        var out: [UUID: RecognitionRecord] = [:]
        for page in doc.pages {
            if let record = store.load(page.id), let current = fingerprint(page), current == record.fingerprint { out[page.id] = record }
        }
        return out
    }
}
