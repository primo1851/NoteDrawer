import Foundation

/// A page whose typed text or recognized handwriting names another page without linking to it.
struct UnlinkedMention: Identifiable, Equatable {
    var address: PageAddress
    var notebook: String
    var page: String
    var snippet: String
    var id: String { address.id }
}

/// Finds unlinked mentions of a page title in the search index (Obsidian-style).
enum UnlinkedMentions {
    /// Titles this short or this generic would match almost everything.
    static func searchable(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { return false }
        let generic = ["page", "untitled", "untitled page", "drawing", "notes"]
        return !generic.contains(trimmed.lowercased())
    }

    static func find(title: String, target: PageAddress, entries: [NotebookSearchEntry],
                     linked: Set<PageAddress>, limit: Int = 30) -> [UnlinkedMention] {
        guard searchable(title) else { return [] }
        let needle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<PageAddress>()
        var found: [UnlinkedMention] = []
        for entry in entries where entry.kind == "Text" || entry.kind == "Handwriting" {
            let address = PageAddress(notebookID: entry.notebookID, pageID: entry.pageID)
            guard address != target, !linked.contains(address), !seen.contains(address) else { continue }
            guard let range = entry.content.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) else { continue }
            seen.insert(address)
            found.append(UnlinkedMention(address: address, notebook: entry.notebook, page: entry.page,
                                         snippet: snippet(entry.content, around: range)))
            if found.count >= limit { break }
        }
        return found
    }

    /// About 40 characters either side of the match, on one line, with ellipses where cut.
    static func snippet(_ text: String, around range: Range<String.Index>, radius: Int = 40) -> String {
        let start = text.index(range.lowerBound, offsetBy: -radius, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: radius, limitedBy: text.endIndex) ?? text.endIndex
        var piece = String(text[start..<end]).replacingOccurrences(of: "\n", with: " ")
        piece = piece.trimmingCharacters(in: .whitespaces)
        if start > text.startIndex { piece = "…" + piece }
        if end < text.endIndex { piece += "…" }
        return piece
    }
}
