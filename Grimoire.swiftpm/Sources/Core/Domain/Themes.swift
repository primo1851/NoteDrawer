import Foundation

// Themes (KAN-114): one subject (Moon, Mercury, rosemary, protection) gathered across pages,
// books and highlights. A theme is a tag: a page keeps its themes in `tags`, a book and a
// highlight in their reading state, and a #theme written by hand is read from the page's
// recognized handwriting. Grimoire suggests themes from words that keep coming up; it never
// applies one without being asked.

enum ThemeName {
    static let maxLength = 80

    /// The name as stored: no leading #, single spaces, at most 80 characters; nil when nothing
    /// is left or it holds no letter or digit.
    static func clean(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasPrefix("#") { text.removeFirst() }
        let name = String(text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(maxLength))
        return name.contains(where: SearchFold.isWordCharacter) ? name : nil
    }

    /// Names that differ only in case or accents are one theme: "Lua" and "lua", "Mercúrio" and "Mercurio".
    static func key(_ name: String) -> String { SearchFold.fold(clean(name) ?? "") }
}

enum Themes {
    static let maxPerItem = 50

    /// The #themes written in a text, such as recognized handwriting: "#lua" and "#rose_oil".
    /// A # inside a word ("C#") or followed by a space starts no theme.
    static func hashtags(in text: String) -> [String] {
        let chars = Array(text)
        var found: [String] = []
        var i = 0
        while i < chars.count {
            defer { i += 1 }
            guard chars[i] == "#" || chars[i] == "＃" else { continue }
            if i > 0, SearchFold.isWordCharacter(chars[i - 1]) || chars[i - 1] == "#" { continue }
            var j = i + 1
            while j < chars.count, SearchFold.isWordCharacter(chars[j]) || chars[j] == "_" || chars[j] == "-" { j += 1 }
            var word = String(chars[(i + 1)..<j])
            while word.hasSuffix("-") || word.hasSuffix("_") { word.removeLast() }
            if let name = ThemeName.clean(word.replacingOccurrences(of: "_", with: " ")), name.contains(where: \.isLetter) {
                found.append(name)
            }
            i = j - 1
        }
        return unique(found)
    }

    /// The names with duplicates (by key) removed, first spelling kept.
    static func unique(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.compactMap(ThemeName.clean).filter { seen.insert(ThemeName.key($0)).inserted }
    }

    static func contains(_ themes: [String]?, _ name: String) -> Bool {
        let key = ThemeName.key(name)
        return (themes ?? []).contains { ThemeName.key($0) == key }
    }

    /// Nil stands for no themes, as stored.
    static func adding(_ name: String, to themes: [String]?) -> [String]? {
        guard let clean = ThemeName.clean(name) else { return themes }
        let list = unique((themes ?? []) + [clean])
        return list.isEmpty ? nil : Array(list.prefix(maxPerItem))
    }

    static func removing(_ name: String, from themes: [String]?) -> [String]? {
        let key = ThemeName.key(name)
        let rest = (themes ?? []).filter { ThemeName.key($0) != key }
        return rest.isEmpty ? nil : rest
    }

    /// Renames a theme in a list; renaming onto a theme already there merges the two.
    static func renaming(_ old: String, to new: String, in themes: [String]?) -> [String]? {
        guard let themes, contains(themes, old), let clean = ThemeName.clean(new) else { return themes }
        let key = ThemeName.key(old)
        let list = unique(themes.map { ThemeName.key($0) == key ? clean : $0 })
        return list.isEmpty ? nil : list
    }
}

/// What can carry a theme.
enum ThemeRef: Hashable, Codable {
    case page(PageAddress)
    case book(UUID)
    case highlight(book: UUID, annotation: UUID)

    var id: String {
        switch self {
        case .page(let a): return "page:" + a.id
        case .book(let b): return "book:" + b.uuidString
        case .highlight(let b, let h): return "highlight:" + b.uuidString + "/" + h.uuidString
        }
    }
    /// What counts as one place for suggestions: a page, or a whole book with its highlights.
    var source: String {
        switch self {
        case .page(let a): return "page:" + a.id
        case .book(let b), .highlight(let b, _): return "book:" + b.uuidString
        }
    }
}

/// One page, book or highlight with its themes.
struct ThemeItem: Identifiable, Equatable {
    var ref: ThemeRef
    var title: String
    var subtitle: String
    /// Themes given by hand, from the menu or the page's tags.
    var themes: [String]
    /// Themes written as #theme on the page, from recognized handwriting.
    var handwritten: [String] = []
    var date: Date?
    var id: String { ref.id }
    var allThemes: [String] { Themes.unique(themes + handwritten) }
}

/// What is remembered about themes app-wide, beside the notebooks: dismissed suggestions and
/// renamed themes. Renames are kept so a #theme written by hand follows its theme's new name.
struct ThemeRegistry: Codable, Equatable {
    static let maxEntries = 5000
    var version = 1
    /// Keys of suggestions that were dismissed; never suggested again.
    var dismissed: [String] = []
    var dismissedBySpace: [String: [String]]?
    /// Old theme key to the name it now goes by.
    var aliases: [String: String] = [:]

    /// The name a theme goes by now, following renames and merges.
    func resolve(_ name: String) -> String {
        var current = ThemeName.clean(name) ?? name
        var seen = Set<String>()
        while let next = aliases[ThemeName.key(current)], seen.insert(ThemeName.key(current)).inserted {
            current = next
        }
        return current
    }

    func resolved(_ names: [String]) -> [String] { Themes.unique(names.map(resolve)) }

    func isDismissed(_ key: String) -> Bool { dismissed.contains(key) }

    mutating func dismiss(_ name: String, in space: LibrarySpace? = nil) {
        if let space {
            var local = ThemeRegistry()
            local.dismissed = dismissedBySpace?[space.rawValue] ?? []
            local.dismiss(name)
            if dismissedBySpace == nil { dismissedBySpace = [:] }
            dismissedBySpace?[space.rawValue] = local.dismissed
            return
        }
        let key = ThemeName.key(name)
        guard !key.isEmpty, !dismissed.contains(key) else { return }
        dismissed.append(key)
        if dismissed.count > Self.maxEntries { dismissed.removeFirst(dismissed.count - Self.maxEntries) }
    }

    /// Remembers a rename or merge. The new name stops redirecting anywhere, so renaming
    /// back and forth never makes a loop.
    mutating func rename(_ old: String, to new: String) {
        guard let clean = ThemeName.clean(new) else { return }
        let from = ThemeName.key(old), to = ThemeName.key(clean)
        guard !from.isEmpty, from != to else { return }
        aliases[to] = nil
        for (key, value) in aliases where ThemeName.key(value) == from { aliases[key] = clean }
        aliases[from] = clean
    }

    /// Adds another registry, as when restoring a backup; what is here already wins.
    @discardableResult mutating func merge(_ other: ThemeRegistry) -> Int {
        var added = 0
        for key in other.dismissed where !dismissed.contains(key) { dismissed.append(key); added += 1 }
        for (space, keys) in other.dismissedBySpace ?? [:] {
            var list = dismissedBySpace?[space] ?? []
            var seen = Set(list)
            for key in keys where list.count < Self.maxEntries && seen.insert(key).inserted {
                list.append(key)
                added += 1
            }
            if dismissedBySpace == nil { dismissedBySpace = [:] }
            dismissedBySpace?[space] = list
        }
        for (key, value) in other.aliases where aliases[key] == nil && ThemeName.key(value) != key {
            aliases[key] = value; added += 1
        }
        return added
    }

    var valid: Bool {
        version == 1 && dismissed.count <= Self.maxEntries && aliases.count <= Self.maxEntries
            && (dismissedBySpace ?? [:]).values.allSatisfy { $0.count <= Self.maxEntries }
            && aliases.values.allSatisfy { ThemeName.clean($0) != nil }
    }
}

/// The registry lives in themes.json beside the notebooks, like the correspondence tables.
struct ThemeStore {
    let file: URL
    init(notebooks: URL) { file = notebooks.appendingPathComponent("themes.json") }

    func load() -> ThemeRegistry {
        guard let data = try? Data(contentsOf: file), data.count < 5_000_000,
              let registry = try? JSONDecoder().decode(ThemeRegistry.self, from: data), registry.valid else { return ThemeRegistry() }
        return registry
    }

    func save(_ registry: ThemeRegistry) throws {
        guard registry.valid else { throw DomainError.invalid }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(registry).write(to: file, options: .atomic)
    }
}

/// A theme with everything carrying it, newest first.
struct ThemeSummary: Identifiable, Equatable {
    var name: String
    var key: String
    var items: [ThemeItem]
    var latest: Date?
    var id: String { key }
    var count: Int { items.count }
}

enum ThemeCatalog {
    /// A notebook's pages with their themes; `recognized` is each page's current recognized text.
    static func items(notebook doc: DomainDocument, recognized: [UUID: String], registry: ThemeRegistry = ThemeRegistry()) -> [ThemeItem] {
        doc.pages.enumerated().compactMap { index, page in
            let handwritten = registry.resolved(recognized[page.id].map(Themes.hashtags) ?? [])
            let themes = registry.resolved(page.tags ?? [])
            guard !themes.isEmpty || !handwritten.isEmpty else { return nil }
            let name = page.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return ThemeItem(ref: .page(PageAddress(notebookID: doc.id, pageID: page.id)),
                             title: name.isEmpty || name == "Page" ? "Page \(index + 1)" : name,
                             subtitle: doc.title, themes: themes,
                             handwritten: handwritten.filter { !Themes.contains(themes, $0) }, date: page.created)
        }
    }

    /// A book and its highlights with their themes.
    static func items(bookID: UUID, title: String, state: BookState, registry: ThemeRegistry = ThemeRegistry()) -> [ThemeItem] {
        var out: [ThemeItem] = []
        let bookThemes = registry.resolved(state.themes ?? [])
        if !bookThemes.isEmpty {
            out.append(ThemeItem(ref: .book(bookID), title: title, subtitle: "Book", themes: bookThemes, date: state.lastRead))
        }
        for mark in state.annotations {
            let themes = registry.resolved(mark.themes ?? [])
            guard !themes.isEmpty else { continue }
            let excerpt = mark.excerpt.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            out.append(ThemeItem(ref: .highlight(book: bookID, annotation: mark.id), title: String(excerpt.prefix(120)),
                                 subtitle: title, themes: themes, date: mark.modified ?? mark.created))
        }
        return out
    }

    /// Every theme with its items, the largest first.
    static func themes(_ items: [ThemeItem]) -> [ThemeSummary] {
        var byKey: [String: ThemeSummary] = [:]
        var names: [String: [String: Int]] = [:]
        for item in items {
            for name in item.allThemes {
                let key = ThemeName.key(name)
                byKey[key, default: ThemeSummary(name: name, key: key, items: [], latest: nil)].items.append(item)
                names[key, default: [:]][name, default: 0] += 1
                if let date = item.date, byKey[key]!.latest.map({ date > $0 }) ?? true { byKey[key]!.latest = date }
            }
        }
        for (key, spellings) in names {
            // The most used spelling names the theme; ties go to the one sorted first.
            byKey[key]?.name = spellings.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.first!.key
        }
        return byKey.values.map { summary in
            var s = summary
            s.items.sort { ($0.date ?? .distantPast) != ($1.date ?? .distantPast) ? ($0.date ?? .distantPast) > ($1.date ?? .distantPast) : $0.title < $1.title }
            return s
        }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

// MARK: - Suggested themes

/// Text from one page, book passage or highlight, read for suggestions.
struct ThemeSource {
    var ref: ThemeRef
    var text: String
}

struct ThemeSuggestion: Identifiable, Equatable {
    var name: String
    var key: String
    /// Different pages and books the term appears in.
    var sources: Int
    var score: Double
    /// Pages, books and highlights the term appears in; accepting tags them all.
    var items: [ThemeRef]
    /// The term is an entry in a correspondence table.
    var boosted: Bool
    var id: String { key }
}

enum ThemeSuggester {
    /// A term must appear in this many different pages or books, or one fewer when it names a
    /// correspondence (a planet, element, herb or stone).
    static let minimumSources = 3
    static let maxItems = 500

    /// A word as written and its dictionary form. The app passes NLTagger's lemmas; this
    /// fallback lowercases and drops a plural -s, enough for tests and for words NLTagger misses.
    typealias Lemmatizer = (String) -> [(surface: String, lemma: String)]

    static func basicLemmas(_ text: String) -> [(surface: String, lemma: String)] {
        SearchFold.wordRanges(in: text).map { item in
            let surface = String(text[item.range]).lowercased()
            return (surface, singular(surface))
        }
    }

    static func singular(_ word: String) -> String {
        guard word.count > 3 else { return word }
        if word.hasSuffix("ões") || word.hasSuffix("ães") { return String(word.dropLast(3)) + "ão" }
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ss") || word.hasSuffix("us") || word.hasSuffix("is") { return word }
        if word.hasSuffix("s") { return String(word.dropLast()) }
        return word
    }

    /// Common English and Portuguese words that never make a theme, folded.
    static let stopWords: Set<String> = Set("""
    a about above after again against all also am an and any are as at be because been before being below between both but by can could did do does doing down during each few for from further had has have having he her here hers herself him himself his how i if in into is it its itself just me more most my myself no nor not now of off on once only or other our ours ourselves out over own same she should so some such than that the their theirs them themselves then there these they this those through to too under until up very was we were what when where which while who whom why will with would you your yours yourself yourselves one two three also like get got make made much many may might must new old see seen use used way well yes
    o os as um uma uns umas de do da dos das no na nos nas em ao aos pelo pela pelos pelas por para com sem sob sobre entre ate desde e ou mas nem que se nao sim ja mais menos muito muita muitos muitas pouco tambem como quando onde porque pois entao eu tu ele ela nos vos eles elas me te lhe lhes meu minha meus minhas teu tua seu sua seus suas nosso nossa este esta estes estas esse essa esses essas aquele aquela aqueles aquelas isto isso aquilo ser estar ter haver foi era sao sou esta estao tem tinha ha havia fazer feito vai vou cada todo toda todos todas outro outra outros outras mesmo mesma qual quais quem ainda so bem aqui ali la
    page pagina notes nota notas untitled
    """.split(whereSeparator: { $0.isWhitespace }).map { SearchFold.fold(String($0)) })

    static func suggest(_ sources: [ThemeSource], existing: Set<String>, registry: ThemeRegistry,
                        boost: Set<String> = [], lemmas: Lemmatizer = basicLemmas, limit: Int = 30) -> [ThemeSuggestion] {
        struct Tally { var sources = Set<String>(); var own = false; var count = 0; var items: [ThemeRef] = []; var seen = Set<ThemeRef>(); var spellings: [String: Int] = [:] }
        var tallies: [String: Tally] = [:]
        func note(_ key: String, _ name: String, _ source: ThemeSource) {
            var t = tallies[key] ?? Tally()
            t.sources.insert(source.ref.source)
            if case .book = source.ref {} else { t.own = true }
            t.count += 1
            if t.items.count < maxItems, t.seen.insert(source.ref).inserted { t.items.append(source.ref) }
            t.spellings[name, default: 0] += 1
            tallies[key] = t
        }
        for source in sources {
            let words = lemmas(source.text)
            var previous: (key: String, name: String)? = nil
            for word in words {
                let lemma = word.lemma.lowercased()
                let key = SearchFold.fold(lemma)
                let isTerm = key.count >= 3 && key.contains(where: \.isLetter) && !stopWords.contains(key) && !stopWords.contains(SearchFold.fold(word.surface))
                guard isTerm else { previous = nil; continue }
                note(key, lemma, source)
                if let p = previous { note(p.key + " " + key, p.name + " " + lemma, source) }
                previous = (key, lemma)
            }
        }
        var out: [ThemeSuggestion] = []
        for (key, tally) in tallies {
            let boosted = boost.contains(key)
            // Book text alone suggests everyday words: a theme must also come up in your own pages or highlights.
            guard tally.own, tally.sources.count >= (boosted ? minimumSources - 1 : minimumSources),
                  !existing.contains(key), !registry.isDismissed(key), registry.aliases[key] == nil else { continue }
            let name = tally.spellings.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.first!.key
            let phrase = key.contains(" ")
            let score = Double(tally.sources.count) * (boosted ? 2 : 1) * (phrase ? 1.2 : 1) + log(Double(tally.count)) * 0.01
            out.append(ThemeSuggestion(name: name, key: key, sources: tally.sources.count, score: score, items: tally.items, boosted: boosted))
        }
        // A word is left out where a phrase holding it comes up in as many places.
        let phrases = out.filter { $0.key.contains(" ") }
        out = out.filter { s in
            s.key.contains(" ") || !phrases.contains { p in p.sources >= s.sources && p.key.split(separator: " ").contains(Substring(s.key)) }
        }
        out.sort { $0.score != $1.score ? $0.score > $1.score : $0.key < $1.key }
        return Array(out.prefix(max(0, limit)))
    }
}
