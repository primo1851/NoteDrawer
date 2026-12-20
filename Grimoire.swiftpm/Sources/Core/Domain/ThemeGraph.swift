import Foundation

// The theme graph on the home page (KAN-115): each theme a node sized by how many items it has,
// joined to the themes it shares pages, books or highlights with. Built in the background and
// cached with its layout, so the Library opens with the graph already drawn.

struct ThemeGraph: Codable, Equatable {
    enum Period: String, CaseIterable, Codable, Identifiable {
        case month, year, all
        var id: String { rawValue }
        var title: String {
            switch self {
            case .month: return "Last month"
            case .year: return "Last year"
            case .all: return "All time"
            }
        }
        /// The earliest date counted, or nil for all time.
        func start(before now: Date) -> Date? {
            switch self {
            case .month: return Calendar(identifier: .gregorian).date(byAdding: .month, value: -1, to: now)
            case .year: return Calendar(identifier: .gregorian).date(byAdding: .year, value: -1, to: now)
            case .all: return nil
            }
        }
    }

    struct Node: Codable, Equatable, Identifiable {
        var key: String
        var name: String
        /// Items with the theme in the period.
        var count: Int
        /// A suggested theme not yet accepted, drawn dimmed and dashed.
        var suggested: Bool
        var latest: Date?
        var id: String { key }
    }

    struct Edge: Codable, Hashable {
        var a: Int
        var b: Int
        /// Pages, books and highlights the two themes share.
        var shared: Int
    }

    var nodes: [Node] = []
    var edges: [Edge] = []
    /// Themes left out to keep the graph readable.
    var hidden = 0

    static let defaultLimit = 30

    /// The most active themes in the period, with suggested themes added when asked for.
    static func build(items: [ThemeItem], suggestions: [ThemeSuggestion] = [], period: Period = .all,
                      now: Date = Date(), limit: Int = defaultLimit, includeSuggested: Bool = false) -> ThemeGraph {
        let start = period.start(before: now)
        func counted(_ date: Date?) -> Bool { start == nil || (date.map { $0 >= start! } ?? false) }
        var refs: [String: Set<ThemeRef>] = [:]
        var info: [String: Node] = [:]
        for summary in ThemeCatalog.themes(items) {
            let inPeriod = summary.items.filter { counted($0.date) }
            guard !inPeriod.isEmpty else { continue }
            refs[summary.key] = Set(inPeriod.map(\.ref))
            info[summary.key] = Node(key: summary.key, name: summary.name, count: inPeriod.count, suggested: false,
                                     latest: inPeriod.compactMap(\.date).max())
        }
        if includeSuggested {
            for s in suggestions where info[s.key] == nil {
                refs[s.key] = Set(s.items)
                info[s.key] = Node(key: s.key, name: s.name, count: s.items.count, suggested: true, latest: nil)
            }
        }
        let ranked = info.values.sorted { a, b in
            if a.suggested != b.suggested { return !a.suggested }
            if a.count != b.count { return a.count > b.count }
            let la = a.latest ?? .distantPast, lb = b.latest ?? .distantPast
            return la != lb ? la > lb : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        let kept = Array(ranked.prefix(max(0, limit)))
        var graph = ThemeGraph(nodes: kept, edges: [], hidden: ranked.count - kept.count)
        for i in kept.indices {
            for j in kept.indices where j > i {
                let shared = refs[kept[i].key, default: []].intersection(refs[kept[j].key, default: []]).count
                if shared > 0 { graph.edges.append(Edge(a: i, b: j, shared: shared)) }
            }
        }
        return graph
    }

    func neighbors(of index: Int) -> [Int] {
        edges.compactMap { $0.a == index ? $0.b : $0.b == index ? $0.a : nil }.sorted()
    }

    struct Row: Identifiable, Equatable {
        var node: Node
        /// Connected themes, the most shared first.
        var connected: [String]
        var id: String { node.key }
    }

    /// The same data as a list, for VoiceOver: theme, item count and connected themes, largest first.
    var rows: [Row] {
        nodes.indices.map { i in
            let others = neighbors(of: i).sorted { a, b in
                shared(i, a) != shared(i, b) ? shared(i, a) > shared(i, b) : nodes[a].name < nodes[b].name
            }
            return Row(node: nodes[i], connected: others.map { nodes[$0].name })
        }
    }

    func shared(_ a: Int, _ b: Int) -> Int {
        edges.first { ($0.a == a && $0.b == b) || ($0.a == b && $0.b == a) }?.shared ?? 0
    }

    /// Changes whenever the drawing would: names, counts, suggested state or lines.
    var signature: String {
        let n = nodes.map { "\($0.key)|\($0.name)|\($0.count)|\($0.suggested ? 1 : 0)" }.joined(separator: ";")
        let e = edges.map { "\($0.a)-\($0.b)x\($0.shared)" }.joined(separator: ";")
        return n + "#" + e
    }

    /// Positions in -1...1, the same every time for the same graph.
    func layout() -> [ForceLayout.Point] {
        let flat = edges.map { GraphNeighborhood.Edge(a: $0.a, b: $0.b) }
        return ForceLayout.positions(count: nodes.count, edges: flat, pinFirst: false, iterations: 260)
    }
}

/// A built graph with its layout, as cached for the home page.
struct ThemeGraphSnapshot: Codable, Equatable {
    var period: ThemeGraph.Period
    var includeSuggested: Bool
    var graph: ThemeGraph
    var xs: [Double]
    var ys: [Double]
    var built: Date

    init(period: ThemeGraph.Period, includeSuggested: Bool, graph: ThemeGraph, built: Date = Date(),
         previous: ThemeGraphSnapshot? = nil) {
        self.period = period; self.includeSuggested = includeSuggested; self.graph = graph; self.built = built
        // An unchanged graph keeps its old layout instead of running the layout again.
        if let previous, previous.graph.signature == graph.signature, previous.xs.count == graph.nodes.count {
            xs = previous.xs; ys = previous.ys
        } else {
            let points = graph.layout()
            xs = points.map(\.x); ys = points.map(\.y)
        }
    }

    var points: [ForceLayout.Point] { zip(xs, ys).map { ForceLayout.Point(x: $0, y: $1) } }
    var valid: Bool { xs.count == graph.nodes.count && ys.count == xs.count && graph.edges.allSatisfy { $0.a < xs.count && $0.b < xs.count } }
}

/// Derived data, kept in theme-graph-v1.json beside the notebooks; safe to delete, never backed up.
struct ThemeGraphCache {
    let file: URL
    init(notebooks: URL) { file = notebooks.appendingPathComponent("theme-graph-v1.json") }

    private func key(_ period: ThemeGraph.Period, _ suggested: Bool) -> String { period.rawValue + (suggested ? "+suggested" : "") }

    func load(_ period: ThemeGraph.Period, includeSuggested: Bool) -> ThemeGraphSnapshot? {
        guard let data = try? Data(contentsOf: file), data.count < 10_000_000,
              let all = try? JSONDecoder().decode([String: ThemeGraphSnapshot].self, from: data),
              let snapshot = all[key(period, includeSuggested)], snapshot.valid else { return nil }
        return snapshot
    }

    func save(_ snapshot: ThemeGraphSnapshot) throws {
        var all = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String: ThemeGraphSnapshot].self, from: $0) } ?? [:]
        all[key(snapshot.period, snapshot.includeSuggested)] = snapshot
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(all).write(to: file, options: .atomic)
    }
}

/// Everything themes need from the library, read once in the background: items with their
/// themes, text to suggest from, and correspondence names to boost.
enum ThemeLibrary {
    struct Scan {
        var items: [ThemeItem] = []
        var sources: [ThemeSource] = []
        var boost: Set<String> = []
        var unreadable = 0
        /// Title and where it is, for every page, book and highlight read, by `ThemeRef.id`.
        var titles: [String: (title: String, subtitle: String)] = [:]
    }

    static func scan(notebooks root: URL, current: DomainDocument, others: [UUID], registry: ThemeRegistry,
                     includeText: Bool, fingerprint: (DomainPage) -> String?) -> Scan {
        var scan = Scan()
        func add(_ doc: DomainDocument) {
            let records = UnifiedCorpus.recognition(root: root, doc: doc, fingerprint: fingerprint)
            scan.items += ThemeCatalog.items(notebook: doc, recognized: records.mapValues(\.text), registry: registry)
            guard includeText else { return }
            for (number, page) in doc.pages.enumerated() {
                var text = records[page.id]?.text ?? ""
                func visit(_ layers: [DomainLayer]) {
                    for layer in layers {
                        if layer.kind == .text, let typed = layer.payload.flatMap({ String(data: $0, encoding: .utf8) }) { text += "\n" + typed }
                        visit(layer.children)
                    }
                }
                visit(page.layers)
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let ref = ThemeRef.page(PageAddress(notebookID: doc.id, pageID: page.id))
                    scan.sources.append(ThemeSource(ref: ref, text: text))
                    let name = page.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    scan.titles[ref.id] = (name.isEmpty || name == "Page" ? "Page \(number + 1)" : name, doc.title)
                }
            }
        }
        add(current)
        for id in others where id != current.id {
            do { add(try DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire")).load()) }
            catch { scan.unreadable += 1 }
        }
        let books = BookLibrary(notebooks: root)
        for id in books.ids() {
            let state = books.state(id)
            guard let book = books.load(id) else { scan.unreadable += 1; continue }
            scan.items += ThemeCatalog.items(bookID: id, title: book.title, state: state, registry: registry)
            guard includeText else { continue }
            scan.titles[ThemeRef.book(id).id] = (book.title, "Book")
            for chapter in book.chapters {
                for block in chapter.blocks where !block.text.isEmpty {
                    scan.sources.append(ThemeSource(ref: .book(id), text: block.text))
                }
            }
            for mark in state.annotations {
                let ref = ThemeRef.highlight(book: id, annotation: mark.id)
                scan.sources.append(ThemeSource(ref: ref, text: mark.excerpt + "\n" + (mark.note ?? "")))
                scan.titles[ref.id] = (String(mark.excerpt.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(120)), book.title)
            }
        }
        if includeText {
            for table in CorrespondenceLibrary(notebooks: root).load() {
                for entry in table.entries { scan.boost.insert(SearchFold.fold(entry.name.lowercased())) }
            }
        }
        for item in scan.items where scan.titles[item.ref.id] == nil { scan.titles[item.ref.id] = (item.title, item.subtitle) }
        return scan
    }
}
