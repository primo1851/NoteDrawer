import SwiftUI

/// Bold, accent-coloured letters where a query matched, for search and the quick switcher.
enum MatchHighlight {
    static func fuzzy(_ text: String, query: String) -> AttributedString {
        var result = AttributedString(text)
        guard let offsets = QuickSwitch.matches(query, in: text), !offsets.isEmpty,
              QuickSwitch.fold(text).count == text.count else { return result }
        let characters = Array(text)
        var output = AttributedString()
        let matched = Set(offsets)
        for (index, character) in characters.enumerated() {
            var piece = AttributedString(String(character))
            if matched.contains(index) {
                piece.font = .body.weight(.bold)
                piece.foregroundColor = ReleaseAppearance.accent
            }
            output += piece
        }
        result = output
        return result
    }

    static func terms(_ text: String, query: String) -> AttributedString {
        var result = AttributedString(text)
        let words = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        for word in words {
            var searchStart = result.startIndex
            while searchStart < result.endIndex,
                  let range = result[searchStart...].range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
                result[range].inlinePresentationIntent = .stronglyEmphasized
                result[range].foregroundColor = ReleaseAppearance.accent
                searchStart = range.upperBound
            }
        }
        return result
    }
}

/// Jump to any notebook or page by typing part of its name (⌘O).
@MainActor struct QuickSwitcherView: View {
    @ObservedObject var model: WorkspaceModel
    let onOpen: (QuickSwitchItem) -> Bool
    var onSearchEverything: ((String) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var items: [QuickSwitchItem] = []
    @State private var loading = true
    @State private var highlighted = 0
    @State private var message = ""
    @FocusState private var fieldFocused: Bool

    private var results: [QuickSwitchItem] {
        QuickSwitch.rank(query, items: items, current: model.document.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider().overlay(ReleaseAppearance.border)
            resultList
            Divider().overlay(ReleaseAppearance.border)
            footer
        }
        .frame(minWidth: 320, idealWidth: 520, minHeight: 360, idealHeight: 520)
        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
        .grimoireSheetSurface()
        .tint(ReleaseAppearance.accent)
        .task { await load() }
        .onAppear { fieldFocused = true }
        .onChange(of: query) { _, _ in highlighted = 0 }
    }

    private var searchField: some View {
        HStack(spacing: ReleaseAppearance.Spacing.panel) {
            Image(systemName: "arrow.right.circle").foregroundStyle(ReleaseAppearance.accent)
                .accessibilityHidden(true)
            TextField("Go to notebook or page", text: $query)
                .manuscriptText(.title2)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($fieldFocused)
                .submitLabel(.go)
                .onSubmit(openHighlighted)
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                .onKeyPress(.escape) { dismiss(); return .handled }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(ReleaseAppearance.inkMuted).frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                }.buttonStyle(.plain).grimoireTip("Clear")
            }
            Button("Close") { dismiss() }
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .frame(minHeight: 60)
    }

    @ViewBuilder
    private var resultList: some View {
        if loading {
            ProgressView("Reading notebooks…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if results.isEmpty {
            ManuscriptEmptyState("Nothing called “\(query)”", symbol: "magnifyingglass",
                                 note: "The switcher looks at notebook and page names. Search also looks inside notes and handwriting.") {
                if let onSearchEverything {
                    Button("Search inside notes") { onSearchEverything(query) }.grimoirePrimaryButton()
                }
            }
        } else {
            ScrollViewReader { proxy in
                List {
                    if query.isEmpty { Text("Recent notebooks and pages in this notebook").manuscriptNote(.caption).listRowBackground(Color.clear) }
                    if !message.isEmpty { Text(message).manuscriptNote(.caption).listRowBackground(Color.clear) }
                    ForEach(Array(results.enumerated()), id: \.element.id) { entry in
                        row(entry.element, index: entry.offset).id(entry.element.id)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onChange(of: highlighted) { _, value in
                    if results.indices.contains(value) { proxy.scrollTo(results[value].id) }
                }
            }
        }
    }

    private func row(_ item: QuickSwitchItem, index: Int) -> some View {
        let active = index == highlighted
        let isCurrent = item.notebookID == model.document.id && (item.pageID == nil || item.pageID == model.document.selectedPageID)
        return Button { open(item) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                Image(systemName: item.kind == .notebook ? "book.closed" : "doc.text")
                    .foregroundStyle(item.kind == .notebook ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    Text(MatchHighlight.fuzzy(item.title, query: query)).lineLimit(1)
                    Text(item.subtitle).manuscriptNote(.caption).lineLimit(1)
                }
                Spacer(minLength: 4)
                if isCurrent {
                    Text("Open").manuscriptNote(.caption)
                }
                if active {
                    Image(systemName: "return").font(.grimoireSymbol(.caption)).foregroundStyle(ReleaseAppearance.inkMuted).accessibilityHidden(true)
                }
            }
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(active ? ReleaseAppearance.selection : Color.clear)
        .accessibilityLabel(item.title)
        .accessibilityValue(item.kind == .notebook ? "Notebook, " + item.subtitle : "Page in " + item.subtitle)
    }

    private var footer: some View {
        HStack(spacing: ReleaseAppearance.Spacing.inset) {
            Label("Move", systemImage: "arrow.up.arrow.down")
            Label("Open", systemImage: "return")
            Label("Close", systemImage: "escape")
            Spacer()
            if let onSearchEverything, !query.isEmpty {
                Button("Search inside notes") { onSearchEverything(query) }.manuscriptText(.caption)
            }
        }
        .manuscriptText(.caption)
        .foregroundStyle(ReleaseAppearance.inkMuted)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .frame(minHeight: ReleaseAppearance.touchTarget)
        .accessibilityElement(children: .contain)
    }

    private func move(_ step: Int) {
        let count = results.count
        guard count > 0 else { return }
        highlighted = (highlighted + step + count) % count
    }

    private func openHighlighted() {
        let list = results
        guard list.indices.contains(highlighted) else { return }
        open(list[highlighted])
    }

    private func open(_ item: QuickSwitchItem) {
        if onOpen(item) { dismiss() } else { message = model.status }
    }

    private func load() async {
        let root = model.root
        let current = model.document
        let ids = model.books.filter { $0 != current.id }
        let result = await Task.detached(priority: .userInitiated) {
            SearchCorpus.build(notebooks: root, current: current, others: ids) { _ in nil }
        }.value
        guard !Task.isCancelled else { return }
        let recentStrings = UserDefaults.standard.stringArray(forKey: "grimoire.gallery.recentIDs") ?? []
        let recent = [current.id] + recentStrings.compactMap(UUID.init(uuidString:))
        items = QuickSwitch.items(from: result.entries, recent: recent)
        loading = false
        message = result.unreadable == 0 ? "" : "\(result.unreadable) notebooks could not be read."
    }
}
