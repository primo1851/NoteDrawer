import SwiftUI
import UIKit

extension MatchHighlight {
    /// Marks every word the query matches, typos and accents included (KAN-113).
    static func query(_ text: String, _ query: SearchQuery) -> AttributedString {
        var result = AttributedString(text)
        for range in SearchText.matchRanges(in: text, query: query) {
            guard let marked = Range<AttributedString.Index>(range, in: result) else { continue }
            result[marked].inlinePresentationIntent = .stronglyEmphasized
            result[marked].foregroundColor = ReleaseAppearance.accent
        }
        return result
    }
}

/// One search over notebooks, books, highlights and correspondences (KAN-112), forgiving of
/// accents, case and typos, with phrases and exclusions (KAN-113).
@MainActor struct GlobalSearch28: View {
    @ObservedObject var model: WorkspaceModel
    let onSelect: (SearchResult) -> Bool
    @AppStorage("grimoire.shell.space") private var spaceName = ""
    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    @State private var allLibrary = false
    @State private var query: String
    /// The notebook on screen when Search opened. Kept, so opening a result elsewhere does
    /// not rebuild the sheet while it closes.
    @State private var openNotebook: UUID?
    /// Kept here, above the scope, so a change of scope does not stop it.
    @StateObject private var reader = HandwritingReader()

    init(model: WorkspaceModel, initialQuery: String = "", openNotebook: UUID? = nil,
         onSelect: @escaping (SearchResult) -> Bool) {
        self.model = model
        self.onSelect = onSelect
        _openNotebook = State(initialValue: openNotebook)
        _query = State(initialValue: initialQuery)
    }

    var body: some View {
        let list = SpaceList(stored: spaceListData)
        let local = LibraryScope(spaceName: spaceName, spaceData: spaceData, list: list).including(openNotebook)
        let scope = allLibrary ? LibraryScope.all : local
        ScopedSearch(model: model, scope: scope, activeSpace: local.space,
                     spaces: LibrarySpace.decode(spaceData, in: list), spaceList: list, allLibrary: $allLibrary,
                     query: $query, reader: reader, onSelect: onSelect)
            .id(scope)
            .onChange(of: spaceName) { allLibrary = false }
            .onDisappear { reader.stop() }
    }
}

extension PrintedTextStore {
    /// Kept with the caches: the iPad may clear it, and search reads the PDFs again.
    static let shared = PrintedTextStore(root: URL.cachesDirectory.appending(path: "PrintedText", directoryHint: .isDirectory))
}

@MainActor private struct ScopedSearch: View {
    @ObservedObject var model: WorkspaceModel
    let scope: LibraryScope
    let activeSpace: LibrarySpace?
    let spaces: [UUID: LibrarySpace]
    let spaceList: SpaceList
    @Binding var allLibrary: Bool
    @Binding var query: String
    @ObservedObject var reader: HandwritingReader
    let onSelect: (SearchResult) -> Bool
    @Environment(\.dismiss) private var dismiss
    @AppStorage("grimoire.ocr.automatic") private var automatic = false
    @AppStorage("grimoire.ocr.language") private var language = "English + Portuguese"
    /// Pages in this scope with handwriting that search cannot see yet.
    @State private var unread: [PageAddress] = []
    /// Notebooks with PDF pages whose printed text has not been read (KAN-169).
    @State private var unreadPrint: [UUID] = []
    @State private var readingPrint = false
    @State private var loading = true
    @State private var index = SearchIndex([])
    @State private var groups: [SearchGroup] = []
    @State private var resultCount = 0
    /// The notebooks reading each book, to say which space a passage belongs to.
    @State private var readers: [UUID: Set<UUID>] = [:]
    @State private var message = ""
    @State private var filters = SearchFilters()
    @State private var dates = DateChoice.any
    @State private var previews: [String: DomainPage] = [:]
    @AppStorage private var recentJSON: String

    init(model: WorkspaceModel, scope: LibraryScope, activeSpace: LibrarySpace?, spaces: [UUID: LibrarySpace],
         spaceList: SpaceList, allLibrary: Binding<Bool>, query: Binding<String>, reader: HandwritingReader,
         onSelect: @escaping (SearchResult) -> Bool) {
        self.model = model
        self.scope = scope
        self.activeSpace = activeSpace
        self.spaces = spaces
        self.spaceList = spaceList
        self._allLibrary = allLibrary
        self._query = query
        self.reader = reader
        self.onSelect = onSelect
        let key = "grimoire.search.recent" + (scope.space.map { "." + $0.key } ?? "")
        _recentJSON = AppStorage(wrappedValue: "[]", key)
    }

    enum DateChoice: String, CaseIterable, Identifiable {
        case any = "Any time", week = "Past week", month = "Past month", year = "Past year"
        var id: String { rawValue }
        func start(_ now: Date) -> Date? {
            let calendar = Calendar.current
            switch self {
            case .any: return nil
            case .week: return calendar.date(byAdding: .day, value: -7, to: now)
            case .month: return calendar.date(byAdding: .month, value: -1, to: now)
            case .year: return calendar.date(byAdding: .year, value: -1, to: now)
            }
        }
    }

    private var parsed: SearchQuery { SearchQuery(query) }
    private var recentSearches: [String] { (try? JSONDecoder().decode([String].self, from: Data(recentJSON.utf8))) ?? [] }

    private func remember(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        var list = recentSearches.filter { $0.caseInsensitiveCompare(value) != .orderedSame }
        list.insert(value, at: 0)
        if let bytes = try? JSONEncoder().encode(Array(list.prefix(8))) { recentJSON = String(decoding: bytes, as: UTF8.self) }
    }

    struct Choice: Identifiable { var id: UUID; var title: String }

    /// Notebooks, books and themes present in the index, for the filter menus.
    private var notebooks: [Choice] {
        var seen = Set<UUID>(); var out: [Choice] = []
        for item in index.items where item.kind == .page { if let id = item.notebookID, seen.insert(id).inserted { out.append(Choice(id: id, title: item.subtitle)) } }
        return out.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    private var books: [Choice] {
        index.items.filter { $0.kind == .book && !$0.id.contains("/") }
            .compactMap { item in item.bookID.map { Choice(id: $0, title: item.title) } }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    private var themes: [String] {
        Themes.unique(index.items.flatMap(\.themes)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func symbol(_ kind: SearchKind) -> String {
        switch kind {
        case .page: return "doc.text"
        case .book: return "book"
        case .highlight: return "highlighter"
        case .correspondence: return "tablecells"
        }
    }

    private func refresh() {
        var f = filters
        f.from = dates.start(Date())
        let results = index.search(parsed, filters: f)
        resultCount = results.count
        groups = SearchIndex.group(results)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let activeSpace {
                        Picker("Search scope", selection: $allLibrary) {
                            Text(spaceList.name(activeSpace)).tag(false)
                            Text("All Library").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                    }
                    filterBar
                }
                .listRowBackground(ReleaseAppearance.panel)
                if loading { ProgressView("Building search index…").listRowBackground(Color.clear) }
                if readingPrint {
                    HStack(spacing: ReleaseAppearance.Spacing.control) {
                        ProgressView()
                        Text("Reading the printed text of your PDFs…").manuscriptNote(.caption)
                    }
                    .accessibilityElement(children: .combine)
                    .listRowBackground(Color.clear)
                }
                if !message.isEmpty { Text(message).manuscriptNote(.caption).listRowBackground(Color.clear) }
                if !loading && !parsed.isEmpty { resultsList }
                // Above the start hints, and below the results of a search.
                if !loading { handwritingSection }
                if !loading && parsed.isEmpty { startState }
            }
            .manuscriptList()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search pages, books, highlights")
            .onSubmit(of: .search) { remember(query) }
            .navigationTitle("Search").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task { await rebuild() }
            .task(id: unreadPrint) { await readPrint() }
            .onChange(of: reader.runs) { _, _ in
                // The words just read join the search; the count waits for the new index.
                unread = []
                Task { await rebuild() }
            }
            .onChange(of: query) { _, _ in refresh() }
            .onChange(of: filters) { _, _ in refresh() }
            .onChange(of: dates) { _, _ in refresh() }
            .task(id: groups.first { $0.kind == .page }?.results.prefix(20).map(\.id) ?? []) { await loadPreviews() }
        }
    }

    // MARK: Filters

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                ForEach(SearchKind.allCases.filter { $0 != .correspondence || scope.includesCorrespondences }) { kind in
                    let on = filters.kinds.contains(kind)
                    Button {
                        let visibleKinds = filters.kinds.filter { $0 != .correspondence || scope.includesCorrespondences }
                        if on && visibleKinds.count > 1 { filters.kinds.remove(kind) } else { filters.kinds.insert(kind) }
                    } label: {
                        Label(kind.title, systemImage: symbol(kind)).manuscriptText(.subheadline)
                            .padding(.horizontal, ReleaseAppearance.Spacing.panel).frame(minHeight: 32)
                            .background(on ? ReleaseAppearance.selection : ReleaseAppearance.tile, in: Capsule())
                            .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                Divider().frame(height: 24)
                Menu {
                    Button("Any notebook") { filters.notebookID = nil }
                    if scope.includes(model.document.id) {
                        Button("This notebook") { filters.notebookID = model.document.id }
                    }
                    ForEach(notebooks) { choice in Button(choice.title) { filters.notebookID = choice.id } }
                } label: { filterLabel(filters.notebookID.flatMap { id in notebooks.first { $0.id == id }?.title } ?? "Notebook", active: filters.notebookID != nil) }
                Menu {
                    Button("Any book") { filters.bookID = nil }
                    ForEach(books) { choice in Button(choice.title) { filters.bookID = choice.id } }
                } label: { filterLabel(filters.bookID.flatMap { id in books.first { $0.id == id }?.title } ?? "Book", active: filters.bookID != nil) }
                Menu {
                    ForEach(DateChoice.allCases) { choice in Button(choice.rawValue) { dates = choice } }
                } label: { filterLabel(dates == .any ? "Date" : dates.rawValue, active: dates != .any) }
                if !themes.isEmpty {
                    Menu {
                        Button("Any theme") { filters.theme = nil }
                        ForEach(themes, id: \.self) { name in Button("#" + name) { filters.theme = name } }
                    } label: { filterLabel(filters.theme.map { "#" + $0 } ?? "Theme", active: filters.theme != nil) }
                }
                if !filters.isDefault || dates != .any {
                    Button("Clear filters") { filters = SearchFilters(); dates = .any }.manuscriptText(.subheadline)
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                }
            }
        }
    }

    private func filterLabel(_ text: String, active: Bool) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) { Text(text).lineLimit(1); Image(systemName: "chevron.down").font(.grimoireSymbol(.caption2)) }
            .manuscriptText(.subheadline).padding(.horizontal, ReleaseAppearance.Spacing.panel).frame(minHeight: 32)
            .background(active ? ReleaseAppearance.selection : ReleaseAppearance.tile, in: Capsule())
            .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
    }

    // MARK: Handwriting

    /// Says how much handwriting search cannot see, and reads it. Hidden when there is none.
    @ViewBuilder private var handwritingSection: some View {
        if reader.progress != nil || !unread.isEmpty || !reader.outcome.isEmpty {
            Section {
                if let progress = reader.progress {
                    ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                        Text("Reading page \(progress.done + 1) of \(progress.total)…")
                    }
                    Button("Stop") { reader.stop() }.frame(minHeight: ReleaseAppearance.touchTarget)
                } else {
                    if !reader.outcome.isEmpty { Text(reader.outcome) }
                    if let text = UnreadHandwriting.text(unread.count) {
                        Text(text)
                        Button(unread.count == 1 ? "Read it now" : "Read them now", systemImage: "text.viewfinder") {
                            reader.start(unread, model: model, language: language)
                        }
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                    }
                }
                Toggle("Read new handwriting as I write", isOn: $automatic)
            } header: {
                Text("Handwriting").rubricHeading()
            } footer: {
                Text("Reading happens on this iPad. You can stop at any time and keep the pages already read.").manuscriptNote()
            }
            .listRowBackground(ReleaseAppearance.panel)
        }
    }

    // MARK: Results

    @ViewBuilder private var resultsList: some View {
        if groups.isEmpty {
            ManuscriptEmptyState("Nothing found", symbol: "magnifyingglass",
                                 note: filters.isDefault && dates == .any ? unread.isEmpty ? "Try fewer words." : "Try fewer words, or read the rest of your handwriting below." : "Try clearing the filters.") {
                if !filters.isDefault || dates != .any { Button("Clear filters") { filters = SearchFilters(); dates = .any }.grimoirePrimaryButton() }
                Button("Clear search") { query = "" }
            }.listRowBackground(Color.clear)
        } else {
            Text(resultCount == 1 ? "1 result" : "\(resultCount) results").manuscriptNote(.caption).listRowBackground(Color.clear)
            ForEach(groups) { group in
                Section {
                    ForEach(group.results) { resultRow($0) }
                    if group.total > group.results.count {
                        Text(group.kind == .book ? "A few passages of each book are shown. Add a word to narrow them."
                                                 : "Showing \(group.results.count) of \(group.total). Add a word to narrow them.")
                            .manuscriptNote(.caption)
                    }
                } header: {
                    Label("\(group.kind.title) · \(group.total)", systemImage: symbol(group.kind)).rubricHeading()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
        }
    }

    /// Where a result is from, with its space when the whole library is searched (KAN-122).
    private func origin(_ item: SearchItem) -> String {
        guard scope.space == nil,
              let space = UnifiedCorpus.origin(item, readers: readers, spaces: spaces, list: spaceList) else { return item.subtitle }
        return item.subtitle + " · " + space
    }

    private func resultRow(_ hit: SearchResult) -> some View {
        Button {
            remember(query)
            if onSelect(hit) { dismiss() } else { message = model.status }
        } label: {
            HStack(alignment: .top, spacing: ReleaseAppearance.Spacing.panel) {
                thumbnail(hit)
                VStack(alignment: .leading, spacing: 3) {
                    Text(MatchHighlight.query(hit.item.title, parsed)).manuscriptText(.headline).lineLimit(2)
                    Text(origin(hit.item)).manuscriptNote(.caption).lineLimit(1)
                    if !hit.snippet.isEmpty && hit.snippet != hit.item.title {
                        Text(MatchHighlight.query(hit.snippet, parsed)).manuscriptNote(.subheadline).lineLimit(3)
                    }
                    if hit.alternativeOnly {
                        Label("Found in another reading of the handwriting", systemImage: "pencil.and.scribble")
                            .manuscriptNote(.caption)
                    }
                    if hit.printed {
                        Label("Printed in the PDF", systemImage: "doc.richtext").manuscriptNote(.caption)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(hit.item.kind == .page ? "Opens the page" : hit.item.kind == .correspondence ? "Opens the table" : "Opens the book at this place")
    }

    @ViewBuilder private func thumbnail(_ hit: SearchResult) -> some View {
        if case .page(let address, _) = hit.item.target, let page = previews[address.id] {
            PagePreview23(page: page, maxWidth: 44, maxDimension: 120)
                .frame(width: 44, height: 58).clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                .accessibilityHidden(true)
        } else {
            Image(systemName: symbol(hit.item.kind))
                .foregroundStyle(ReleaseAppearance.accent)
                .frame(width: 44, height: 44)
                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var startState: some View {
        if !recentSearches.isEmpty {
            Section {
                ForEach(recentSearches, id: \.self) { text in
                    Button { query = text } label: {
                        Label(text, systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Button("Clear recent searches", role: .destructive) { recentJSON = "[]" }.manuscriptText(.subheadline)
            } header: { Text("Recent searches").rubricHeading() }
            .listRowBackground(ReleaseAppearance.panel)
        }
        Section {
            Label("Handwriting you have recognized, typed text, page names and tags", systemImage: "doc.text")
            Label("The printed text of PDFs you write on", systemImage: "doc.richtext")
            Label("The full text of your books", systemImage: "book")
            Label("Highlights and their notes", systemImage: "highlighter")
            if scope.includesCorrespondences { Label("Correspondence tables", systemImage: "tablecells") }
        } header: { Text("Search looks in").rubricHeading() }
        .listRowBackground(ReleaseAppearance.panel)
        .manuscriptNote(.subheadline)
        Section {
            Text("Accents, capitals and small typos don't matter. Put words in \"quotes\" to find them in that order, and a minus before a word to leave it out: lua -sol.")
                .manuscriptNote()
        }
        .listRowBackground(ReleaseAppearance.panel)
    }

    // MARK: Loading

    private func rebuild() async {
        let scope = self.scope
        let root = model.root, current = model.document, ids = model.books.filter { $0 != current.id }
        let printed = PrintedTextStore.shared
        let built = await Task.detached(priority: .userInitiated) { () -> (SearchIndex, Int, [UUID: Set<UUID>], [PageAddress], [UUID]) in
            printed.prune(keeping: Set(ids + [current.id]))
            let corpus = UnifiedCorpus.build(notebooks: root, current: current, others: ids, scope: scope, printed: printed) { $0.handwritingFingerprint }
            return (SearchIndex(corpus.items), corpus.unreadable, corpus.readers, corpus.unread, corpus.unreadPrint)
        }.value
        guard !Task.isCancelled else { return }
        index = built.0
        readers = built.2
        unread = built.3
        loading = false
        message = built.1 == 0 ? "" : "\(built.1) notebooks or books could not be read."
        refresh()
        unreadPrint = built.4
    }

    /// Reads the printed text of PDF pages search has not seen, once each, then adds it to the
    /// index. Search works meanwhile. Closing it stops the reading, so none runs while writing,
    /// and keeps the pages already read.
    private func readPrint() async {
        guard !unreadPrint.isEmpty else { return }
        readingPrint = true
        defer { readingPrint = false }
        let ids = unreadPrint, root = model.root, current = model.document, printed = PrintedTextStore.shared
        let work = Task.detached(priority: .utility) {
            for id in ids where !Task.isCancelled {
                var doc: DomainDocument? = id == current.id ? current : nil
                if doc == nil { doc = try? DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire")).load() }
                guard let doc else { continue }
                _ = try? printed.read(doc, stop: { Task.isCancelled }, extract: PDFNotebook.printedText)
            }
        }
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        guard !Task.isCancelled else { return }
        await rebuild()
    }

    /// Page thumbnails for the first page results, from open notebooks or read from disk.
    private func loadPreviews() async {
        guard let pages = groups.first(where: { $0.kind == .page })?.results.prefix(20) else { return }
        var wanted: [UUID: [UUID]] = [:]
        for hit in pages {
            guard case .page(let address, _) = hit.item.target, previews[address.id] == nil else { continue }
            wanted[address.notebookID, default: []].append(address.pageID)
        }
        guard !wanted.isEmpty else { return }
        var found: [String: DomainPage] = [:]
        var onDisk: [UUID: [UUID]] = [:]
        for (notebook, ids) in wanted {
            if let doc = model.openDocument(notebook) {
                for page in doc.pages where ids.contains(page.id) { found[PageAddress(notebookID: notebook, pageID: page.id).id] = page }
            } else { onDisk[notebook] = ids }
        }
        let root = model.root
        let loaded = await Task.detached(priority: .utility) { () -> [String: DomainPage] in
            var out: [String: DomainPage] = [:]
            for (notebook, ids) in onDisk {
                guard let doc = try? DomainPackage(root: root.appendingPathComponent(notebook.uuidString + ".grimoire")).load() else { continue }
                for page in doc.pages where ids.contains(page.id) { out[PageAddress(notebookID: notebook, pageID: page.id).id] = page }
            }
            return out
        }.value
        guard !Task.isCancelled else { return }
        if previews.count > 80 { previews.removeAll() }
        previews.merge(found.merging(loaded) { a, _ in a }) { a, _ in a }
    }
}
