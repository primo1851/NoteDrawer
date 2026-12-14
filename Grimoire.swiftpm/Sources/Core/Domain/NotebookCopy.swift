import Foundation

/// Names and copies for Library notebook actions (GRI-601).
enum NotebookNaming {
    static let maximumLength = 120

    /// "Botany copy", then "Botany copy 2", "Botany copy 3"… skipping names already in the Library.
    /// Duplicating a copy keeps one suffix: "Botany copy 2" becomes "Botany copy 3", not "Botany copy 2 copy".
    static func copyTitle(_ title: String, existing: [String]) -> String {
        let taken = Set(existing.map(folded))
        let base = stem(title.trimmingCharacters(in: .whitespacesAndNewlines))
        let root = base.isEmpty ? "Untitled notebook" : String(base.prefix(maximumLength - 10))
        var candidate = root + " copy"
        var number = 2
        while taken.contains(folded(candidate)) {
            candidate = root + " copy \(number)"
            number += 1
        }
        return candidate
    }

    /// The name to store, or nil when the proposal is blank or would change nothing.
    static func rename(_ proposed: String, current: String) -> String? {
        let name = String(proposed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumLength))
        guard !name.isEmpty, name != current else { return nil }
        return name
    }

    private static func stem(_ title: String) -> String {
        if title.hasSuffix(" copy") { return String(title.dropLast(5)) }
        if let range = title.range(of: " copy ", options: .backwards),
           !title[range.upperBound...].isEmpty,
           title[range.upperBound...].allSatisfy(\.isNumber) {
            return String(title[..<range.lowerBound])
        }
        return title
    }

    private static func folded(_ title: String) -> String {
        title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension DomainDocument {
    /// An independent notebook: its own identity, internal links pointing at its own pages,
    /// and a fresh revision history. Editing either notebook leaves the other unchanged.
    func independentCopy(title: String, id: UUID = UUID()) -> DomainDocument {
        var copy = self
        copy.assignImportedIdentity(id)
        copy.revision = 0
        copy.title = title
        return copy
    }

    /// The document after a rename, with its revision advanced so saved packages accept it.
    func renamed(to name: String) throws -> DomainDocument {
        var history = try DomainHistory(document: self)
        try history.execute([.renameDocument(name)])
        return history.document
    }
}
