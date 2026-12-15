import Foundation

/// One place the quick switcher can jump to: a notebook, or a page inside one.
struct QuickSwitchItem: Identifiable, Equatable {
    enum Kind: Equatable { case notebook, page }
    var kind: Kind
    var notebookID: UUID
    var pageID: UUID?
    var title: String
    var subtitle: String
    var id: String { "\(notebookID)/\(pageID?.uuidString ?? "notebook")" }
}

/// Fuzzy jump-to matching in the spirit of a note app's quick switcher (⌘O).
/// Letters must appear in order; word starts, prefixes and runs of letters rank higher.
enum QuickSwitch {
    static func fold(_ text: String) -> [Character] {
        Array(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil))
    }

    /// Matched character offsets in `text`, or nil when the query's letters are not all present in order.
    static func matches(_ query: String, in text: String) -> [Int]? {
        let q = fold(query).filter { !$0.isWhitespace }
        guard !q.isEmpty else { return [] }
        let t = fold(text)
        var offsets: [Int] = []
        var qi = 0
        var ti = 0
        while qi < q.count && ti < t.count {
            if t[ti] == q[qi] {
                offsets.append(ti)
                qi += 1
            }
            ti += 1
        }
        return qi == q.count ? offsets : nil
    }

    /// Higher is better; nil means no match.
    static func score(_ query: String, _ text: String) -> Int? {
        guard let offsets = matches(query, in: text) else { return nil }
        guard !offsets.isEmpty else { return 0 }
        let t = fold(text)
        var score = 0
        var previous = -2
        for offset in offsets {
            score += 1
            if offset == previous + 1 { score += 5 }
            let atWordStart = offset == 0 || !(t[offset - 1].isLetter || t[offset - 1].isNumber)
            if atWordStart { score += 8 }
            previous = offset
        }
        if offsets.first == 0 { score += 10 }
        let q = fold(query).filter { !$0.isWhitespace }
        if t.count >= q.count && Array(t.prefix(q.count)) == q { score += 20 }
        if t == q { score += 40 }
        // Shorter names win ties: "Herbarium" before "Herbarium sketches, volume 2".
        score -= min(20, t.count / 4)
        return score
    }

    /// Notebooks and their pages from the search index entries, notebooks first in `recent` order.
    static func items(from entries: [NotebookSearchEntry], recent: [UUID]) -> [QuickSwitchItem] {
        var notebooks: [UUID: (title: String, pages: Int)] = [:]
        var order: [UUID] = []
        var pages: [QuickSwitchItem] = []
        for entry in entries where entry.kind == "Page" {
            if notebooks[entry.notebookID] == nil {
                notebooks[entry.notebookID] = (entry.notebook, 0)
                order.append(entry.notebookID)
            }
            notebooks[entry.notebookID]?.pages += 1
            let pageNumber = notebooks[entry.notebookID]?.pages ?? 1
            let name = entry.page.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = name.isEmpty ? "Page \(pageNumber)" : name
            pages.append(QuickSwitchItem(kind: .page, notebookID: entry.notebookID, pageID: entry.pageID,
                                         title: title, subtitle: entry.notebook))
        }
        let rank = Dictionary(uniqueKeysWithValues: recent.enumerated().map { ($0.element, $0.offset) })
        let sorted = order.enumerated().sorted { a, b in
            let ra = rank[a.element] ?? Int.max
            let rb = rank[b.element] ?? Int.max
            return ra == rb ? a.offset < b.offset : ra < rb
        }.map { $0.element }
        let notebookItems = sorted.compactMap { id -> QuickSwitchItem? in
            guard let info = notebooks[id] else { return nil }
            let count = info.pages == 1 ? "1 page" : "\(info.pages) pages"
            return QuickSwitchItem(kind: .notebook, notebookID: id, pageID: nil, title: info.title, subtitle: count)
        }
        return notebookItems + pages
    }

    /// Ranked results. With no query: recent notebooks, then the current notebook's pages.
    static func rank(_ query: String, items: [QuickSwitchItem], current: UUID?, limit: Int = 50) -> [QuickSwitchItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let notebooks = items.filter { $0.kind == .notebook }.prefix(8)
            let pages = items.filter { $0.kind == .page && $0.notebookID == current }
            return Array((Array(notebooks) + pages).prefix(limit))
        }
        var scored: [(item: QuickSwitchItem, score: Int, order: Int)] = []
        for (order, item) in items.enumerated() {
            guard var s = score(trimmed, item.title) else { continue }
            if item.kind == .notebook { s += 6 }
            if item.notebookID == current { s += 4 }
            scored.append((item, s, order))
        }
        scored.sort { a, b in a.score == b.score ? a.order < b.order : a.score > b.score }
        return scored.prefix(limit).map { $0.item }
    }
}
