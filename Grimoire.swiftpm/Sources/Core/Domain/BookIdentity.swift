import Foundation

/// What identifies an imported book's file, kept beside it as identity.json, so importing the
/// same file again opens the book already in the Library instead of making a second copy.
struct BookIdentity: Codable, Equatable {
    /// SHA-256 of the imported file, as lowercase hex.
    var sha256: String
    var title: String
    var author: String?
}

extension BookLibrary {
    func identityURL(_ id: UUID) -> URL { directory(id).appendingPathComponent("identity.json") }

    func saveIdentity(_ identity: BookIdentity, for id: UUID) throws {
        try FileManager.default.createDirectory(at: directory(id), withIntermediateDirectories: true)
        try JSONEncoder().encode(identity).write(to: identityURL(id), options: .atomic)
    }

    func identity(_ id: UUID) -> BookIdentity? {
        guard let data = try? Data(contentsOf: identityURL(id)), data.count <= 100_000 else { return nil }
        return try? JSONDecoder().decode(BookIdentity.self, from: data)
    }

    /// The book imported from exactly this file, if any.
    func book(withHash sha256: String) -> UUID? {
        ids().first { identity($0)?.sha256 == sha256.lowercased() }
    }

    /// A book whose title and author nearly match, ignoring case, accents and punctuation.
    func similarBook(title: String, author: String?, excluding: UUID? = nil) -> UUID? {
        ids().first { id in
            guard id != excluding, let known = identity(id) else { return false }
            return BookDuplicates.similar(title, author, known.title, known.author)
        }
    }
}

enum BookDuplicates {
    /// Lowercased, accents removed, punctuation dropped and spaces collapsed.
    static func normalized(_ s: String) -> String {
        let folded = s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let kept = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// Titles within two edits of each other (fewer for short titles, so "Emma" is not "Emily"),
    /// and authors that agree when both are known.
    static func similar(_ title: String, _ author: String?, _ otherTitle: String, _ otherAuthor: String?) -> Bool {
        let a = normalized(title), b = normalized(otherTitle)
        let allowed = min(2, min(a.count, b.count) / 6)
        guard !a.isEmpty, !b.isEmpty, abs(a.count - b.count) <= allowed else { return false }
        guard BookAnchoring.distance(Array(a), Array(b)) <= allowed else { return false }
        if let author, let otherAuthor {
            let x = normalized(author), y = normalized(otherAuthor)
            if !x.isEmpty && !y.isEmpty && BookAnchoring.distance(Array(x), Array(y)) > 2 { return false }
        }
        return true
    }
}
