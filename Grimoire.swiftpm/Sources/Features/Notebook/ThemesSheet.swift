import SwiftUI
import NaturalLanguage

/// Dictionary forms from the device's own language model (KAN-114), so "candles" and "candle",
/// or "orações" and "oração", count as one term. Words it cannot read fall back to dropping a plural.
enum NaturalLemmas {
    static func lemmas(_ text: String) -> [(surface: String, lemma: String)] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        var out: [(String, String)] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitPunctuation, .omitWhitespace, .omitOther]) { tag, range in
            let surface = String(text[range]).lowercased()
            let lemma = tag?.rawValue.lowercased()
            out.append((surface, lemma.flatMap { $0.isEmpty ? nil : $0 } ?? ThemeSuggester.singular(surface)))
            return true
        }
        return out
    }
}

/// Themes and suggested themes (KAN-114): every theme with what carries it, renaming and
/// merging, and suggestions to accept, rename, merge or dismiss.
@MainActor struct ThemesSheet: View {
    @ObservedObject var model: WorkspaceModel
    /// The theme to open at. Cleared once shown, so changing scope later stays on the list.
    @Binding var focus: String?
    let open: (ThemeRef) -> Void
    /// The notebook on screen when the sheet opened; its themes are always listed.
    @State private var openNotebook: UUID?
    @AppStorage("grimoire.shell.space") private var spaceName = ""
    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    @State private var allLibrary = false

    init(model: WorkspaceModel, focus: Binding<String?>, openNotebook: UUID?, open: @escaping (ThemeRef) -> Void) {
        self.model = model
        _focus = focus
        self.open = open
        _openNotebook = State(initialValue: openNotebook)
    }

    var body: some View {
        let list = SpaceList(stored: spaceListData)
        let local = LibraryScope(spaceName: spaceName, spaceData: spaceData, list: list).including(openNotebook)
        let scope = allLibrary ? LibraryScope.all : local
        ScopedThemes(model: model, focus: $focus, open: open,
                     scope: scope, activeSpace: local.space, spaceName: local.space.map(list.name) ?? "", allLibrary: $allLibrary)
            .id(scope)
            .onChange(of: spaceName) { allLibrary = false }
    }
}

@MainActor private struct ScopedThemes: View {
    @ObservedObject var model: WorkspaceModel
    @Binding var focus: String?
    let open: (ThemeRef) -> Void
    let scope: LibraryScope
    let activeSpace: LibrarySpace?
    let spaceName: String
    @Binding var allLibrary: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []
    @State private var scan: ThemeLibrary.Scan? = nil
    @State private var themes: [ThemeSummary] = []
    @State private var suggestions: [ThemeSuggestion]? = nil
    @State private var working = false
    @State private var message = ""
    @State private var renaming: String? = nil
    @State private var draft = ""
    @State private var acceptingAs: ThemeSuggestion? = nil

    enum Route: Hashable { case theme(String), suggestions }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if activeSpace != nil {
                    Section {
                        Picker("Theme scope", selection: $allLibrary) {
                            Text(spaceName).tag(false)
                            Text("All Library").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                    } footer: {
                        Text("Choose All Library to rename or merge a theme everywhere.")
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
                if scan == nil { ProgressView("Gathering themes…") }
                if !message.isEmpty { Text(message).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted) }
                Section {
                    NavigationLink(value: Route.suggestions) {
                        HStack {
                            Label("Suggested themes", systemImage: "sparkles")
                            Spacer()
                            if let suggestions { Text("\(suggestions.count)").foregroundStyle(ReleaseAppearance.inkMuted) } else { ProgressView() }
                        }
                    }
                } footer: {
                    Text("Words that keep coming up across your pages, highlights and books. Nothing is tagged until you accept it.")
                        .manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                .listRowBackground(ReleaseAppearance.panel)
                if scan != nil && themes.isEmpty {
                    Section {
                        Text("A theme gathers everything about one subject, such as Moon, Mercury or protection. Add a tag on a page's card, write #theme by hand and recognize the page, give a book or a highlight a theme while reading, or accept a suggested theme.")
                            .manuscriptText(.callout).foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                } else if !themes.isEmpty {
                    Section {
                        ForEach(themes) { theme in
                            NavigationLink(value: Route.theme(theme.key)) {
                                HStack {
                                    Text("#" + theme.name)
                                    Spacer()
                                    Text("\(theme.count)").foregroundStyle(ReleaseAppearance.inkMuted).monospacedDigit()
                                }
                            }
                            .accessibilityLabel("\(theme.name), \(theme.count) \(theme.count == 1 ? "item" : "items")")
                        }
                    } header: {
                        Text("Themes").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent).textCase(nil)
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .scrollContentBackground(.hidden).grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle("Themes").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .theme(let key): themeDetail(key)
                case .suggestions: suggestionList
                }
            }
            .disabled(working)
            .overlay { if working { ProgressView().controlSize(.large) } }
            .alert("Rename theme", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $draft)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { if let old = renaming { rename(old, to: draft) } }
            } message: {
                Text("Renaming onto a theme that already exists merges the two.")
            }
            .alert("Accept as", isPresented: Binding(get: { acceptingAs != nil }, set: { if !$0 { acceptingAs = nil } })) {
                TextField("Theme name", text: $draft)
                Button("Cancel", role: .cancel) {}
                Button("Accept") { if let s = acceptingAs { accept(s, as: draft) } }
            }
        }
        .task { await load(focusing: focus) }
    }

    // MARK: A theme

    @ViewBuilder private func themeDetail(_ key: String) -> some View {
        if let theme = themes.first(where: { $0.key == key }) {
            List {
                ForEach(theme.items) { item in
                    Button { open(item.ref) } label: { itemRow(item.ref, title: item.title, subtitle: item.subtitle, date: item.date,
                                                               handwritten: Themes.contains(item.handwritten, theme.name)) }
                        .buttonStyle(.plain)
                        .listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("#" + theme.name)
            .toolbar {
                if scope.space == nil {
                    Menu {
                    Button("Rename…", systemImage: "pencil") { draft = theme.name; renaming = theme.name }
                    let others = themes.filter { $0.key != theme.key }
                    if !others.isEmpty {
                        Menu("Merge into") {
                            ForEach(others) { other in Button("#" + other.name) { rename(theme.name, to: other.name) } }
                        }
                    }
                    } label: { Label("Theme actions", systemImage: "ellipsis.circle") }
                }
            }
        } else {
            ContentUnavailableView("No such theme", systemImage: "number", description: Text("It may have been renamed or merged."))
        }
    }

    private func itemRow(_ ref: ThemeRef, title: String, subtitle: String, date: Date?, handwritten: Bool = false) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.panel) {
            Image(systemName: symbol(ref)).foregroundStyle(ReleaseAppearance.accent)
                .frame(width: ReleaseAppearance.iconSize + ReleaseAppearance.Spacing.control).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(title.isEmpty ? "Untitled" : title).lineLimit(2)
                HStack(spacing: ReleaseAppearance.Spacing.control) {
                    Text(subtitle)
                    if let date { Text(date, style: .date) }
                    if handwritten { Label("written by hand", systemImage: "pencil.and.scribble").labelStyle(.titleAndIcon) }
                }.manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func symbol(_ ref: ThemeRef) -> String {
        switch ref {
        case .page: return "doc.text"
        case .book: return "book"
        case .highlight: return "highlighter"
        }
    }

    // MARK: Suggestions

    @ViewBuilder private var suggestionList: some View {
        List {
            if let suggestions {
                if suggestions.isEmpty {
                    Text("No suggestions yet. They appear once a word comes up on three or more different pages or books, including at least one of your own pages or highlights.")
                        .manuscriptText(.callout).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                ForEach(suggestions) { s in
                    Section {
                        DisclosureGroup {
                            ForEach(s.items.prefix(50), id: \.self) { ref in
                                let info = scan?.titles[ref.id]
                                Button { open(ref) } label: { itemRow(ref, title: info?.title ?? "", subtitle: info?.subtitle ?? "", date: nil) }
                                    .buttonStyle(.plain)
                            }
                            if s.items.count > 50 { Text("and \(s.items.count - 50) more").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted) }
                        } label: {
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                Text("#" + s.name).manuscriptText(.headline)
                                Text("In \(s.sources) different pages and books" + (s.boosted ? " · in your correspondences" : ""))
                                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                            }
                        }
                        HStack {
                            Button("Accept") { accept(s, as: s.name) }.grimoirePrimaryButton()
                            Button("Rename…") { draft = s.name; acceptingAs = s }.buttonStyle(.bordered)
                            if !themes.isEmpty {
                                Menu("Merge into") {
                                    ForEach(themes) { theme in Button("#" + theme.name) { accept(s, as: theme.name) } }
                                }.buttonStyle(.bordered)
                            }
                            Spacer()
                            Button("Dismiss", role: .destructive) { dismissSuggestion(s) }.buttonStyle(.borderless)
                        }
                        .controlSize(.small)
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
            } else {
                ProgressView("Looking for words that keep coming up…")
            }
        }
        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
        .scrollContentBackground(.hidden).grimoireSheetSurface()
        .navigationTitle("Suggested themes")
    }

    // MARK: Changes

    private func accept(_ suggestion: ThemeSuggestion, as name: String) {
        guard let clean = ThemeName.clean(name) else { return }
        run("Tagged") { await model.changeThemes(of: suggestion.items) { Themes.adding(clean, to: $0) } }
    }

    private func rename(_ old: String, to new: String) {
        guard let clean = ThemeName.clean(new), ThemeName.key(clean) != ThemeName.key(old) || clean != old else { return }
        let merging = themes.contains { $0.key == ThemeName.key(clean) && $0.key != ThemeName.key(old) }
        path = []
        run(merging ? "Merged into #\(clean):" : "Renamed to #\(clean):") { await model.renameTheme(old, to: clean) }
    }

    private func dismissSuggestion(_ suggestion: ThemeSuggestion) {
        model.dismissSuggestion(suggestion.key, in: scope.space)
        suggestions?.removeAll { $0.key == suggestion.key }
    }

    private func run(_ verb: String, _ work: @escaping () async -> WorkspaceModel.ThemeChangeResult) {
        working = true
        Task {
            let result = await work()
            working = false
            let failed = result.pages.failed + result.failed
            message = "\(verb) \(result.total) \(result.total == 1 ? "item" : "items")." + (failed > 0 ? " \(failed) could not be changed." : "")
            await load(focusing: nil)
        }
    }

    private func load(focusing: String?) async {
        let root = model.root, current = model.document, ids = model.books.filter { $0 != current.id }
        let scope = self.scope
        let registry = scope.registry(from: ThemeStore(notebooks: root).load())
        let quick = await Task.detached(priority: .userInitiated) {
            ThemeLibrary.scan(notebooks: root, current: current, others: ids, registry: registry, includeText: false, scope: scope) { $0.handwritingFingerprint }
        }.value
        guard !Task.isCancelled else { return }
        themes = ThemeCatalog.themes(quick.items)
        if scan == nil { scan = quick }
        if let focusing, path.isEmpty {
            let key = ThemeName.key(registry.resolve(focusing))
            // A theme used only in other spaces: show it there rather than calling it missing.
            if scope.space != nil && !themes.contains(where: { $0.key == key }) {
                allLibrary = true
                return
            }
            path = [.theme(key)]
            focus = nil
        }
        let existing = Set(themes.map(\.key))
        let full = await Task.detached(priority: .utility) { () -> (ThemeLibrary.Scan, [ThemeSuggestion]) in
            let scan = ThemeLibrary.scan(notebooks: root, current: current, others: ids, registry: registry, includeText: true, scope: scope) { $0.handwritingFingerprint }
            return (scan, ThemeSuggester.suggest(scan.sources, existing: existing, registry: registry, boost: scan.boost, lemmas: NaturalLemmas.lemmas))
        }.value
        guard !Task.isCancelled else { return }
        scan = full.0
        suggestions = full.1
    }
}
