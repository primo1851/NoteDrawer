import Foundation

// The printed words of PDFs imported to write on (KAN-169), so search finds a word on the page
// whether it was written or printed. The app reads the text from each page's PDF; this keeps it,
// so a page is read once. Derived data only: deleting it costs a new reading, nothing else.

enum PrintedText {
    /// Far more than a page holds; a page past it is an unusual file, not a page to read.
    static let maxLength = 20_000
    private static let ligatures: [Character: String] = [
        "\u{FB00}": "ff", "\u{FB01}": "fi", "\u{FB02}": "fl", "\u{FB03}": "ffi", "\u{FB04}": "ffl", "\u{FB05}": "st", "\u{FB06}": "st",
    ]

    /// A page's text as one line of words: joined letters taken apart, and a word split at the
    /// end of a line put back together.
    static func clean(_ raw: String) -> String {
        var out = ""
        for line in raw.prefix(maxLength).split(whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard let first = words.first else { continue }
            if let end = out.last, ["-", "\u{00AD}", "\u{2010}"].contains(end), out.dropLast().last?.isLetter == true, first.isLowercase {
                out.removeLast()
            } else if !out.isEmpty {
                out += " "
            }
            out += words
        }
        guard out.contains(where: { ligatures[$0] != nil }) else { return out }
        return String(out.reduce(into: "") { text, letter in text += ligatures[letter] ?? String(letter) }.prefix(maxLength))
    }
}

/// The printed text already read, a file for each notebook.
struct PrintedTextStore {
    let root: URL

    private struct Record: Codable, Equatable {
        /// Which PDF the text is from, so a replaced page is read again.
        var pdf: String
        var text: String
    }

    private func file(_ notebook: UUID) -> URL { root.appendingPathComponent(notebook.uuidString + ".json") }

    private func records(_ notebook: UUID) -> [String: Record] {
        guard let data = try? Data(contentsOf: file(notebook)) else { return [:] }
        return (try? JSONDecoder().decode([String: Record].self, from: data)) ?? [:]
    }

    /// A PDF page never changes in place, so its size and its end, which holds its own table
    /// of contents, tell one from another without reading it all.
    private static func fingerprint(_ pdf: Data) -> String {
        NotebookPaper.assetName(Data(pdf.suffix(1024))) + "-\(pdf.count)"
    }

    /// The text known for the notebook's pages as they are now.
    func texts(of doc: DomainDocument) -> [UUID: String] { split(doc).texts }

    /// The PDF pages whose text has not been read. A scan with no text counts as read.
    func unread(in doc: DomainDocument) -> [UUID] { split(doc).unread }

    func split(_ doc: DomainDocument) -> (texts: [UUID: String], unread: [UUID]) {
        guard doc.pages.contains(where: { $0.pdfBackground != nil }) else { return ([:], []) }
        let known = records(doc.id)
        var texts: [UUID: String] = [:], unread: [UUID] = []
        for page in doc.pages {
            guard let pdf = page.pdfBackground else { continue }
            if let record = known[page.id.uuidString], record.pdf == Self.fingerprint(pdf) {
                if !record.text.isEmpty { texts[page.id] = record.text }
            } else {
                unread.append(page.id)
            }
        }
        return (texts, unread)
    }

    /// Reads the pages not read yet and keeps their text, until `stop` says so; the pages read
    /// by then are kept. Returns how many were read.
    @discardableResult
    func read(_ doc: DomainDocument, stop: () -> Bool, extract: (Data) -> String?) throws -> Int {
        let wanted = Set(unread(in: doc))
        guard !wanted.isEmpty else { return 0 }
        let pages = Set(doc.pages.map(\.id.uuidString))
        var known = records(doc.id).filter { pages.contains($0.key) }
        var count = 0
        for page in doc.pages where wanted.contains(page.id) {
            guard let pdf = page.pdfBackground else { continue }
            if stop() { break }
            known[page.id.uuidString] = Record(pdf: Self.fingerprint(pdf), text: PrintedText.clean(extract(pdf) ?? ""))
            count += 1
        }
        guard count > 0 else { return 0 }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(known).write(to: file(doc.id), options: .atomic)
        return count
    }

    /// Lets go of the text of notebooks no longer in the library.
    func prune(keeping notebooks: Set<UUID>) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] {
            guard name.hasSuffix(".json"), let id = UUID(uuidString: String(name.dropLast(5))), !notebooks.contains(id) else { continue }
            try? FileManager.default.removeItem(at: file(id))
        }
    }
}
