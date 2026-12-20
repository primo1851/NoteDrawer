import Foundation

/// The highlight colours offered in the reader, by name, and the colour of quotes sent to notes.
enum BookMarkColors {
    static let quote = "#DCC8EC"
    static let all: [(name: String, hex: String)] = [
        ("Yellow", "#F3E2A6"), ("Green", "#CDE7C4"), ("Pink", "#F2C9C9"), ("Blue", "#C9DDF2"), ("Orange", "#F6D2AE"),
    ]
    static var hexes: [String] { all.map(\.hex) }

    /// "Yellow", "Quote", or the hex itself for a colour from elsewhere.
    static func name(_ hex: String) -> String {
        if hex.caseInsensitiveCompare(quote) == .orderedSame { return "Quote" }
        return all.first { $0.hex.caseInsensitiveCompare(hex) == .orderedSame }?.name ?? hex.uppercased()
    }
}

/// A place in a book as a grimoire:// link, so exported highlights open the reader there.
/// grimoire://book/<bookID>?loc=<base64url of {"s":[chapter,block,offset],"e":[…]}>
enum BookLocator {
    private struct Compact: Codable { var s: [Int]; var e: [Int] }

    static func encode(start: BookPosition, end: BookPosition) -> String {
        let compact = Compact(s: [start.chapter, start.block, start.offset], e: [end.chapter, end.block, end.offset])
        let data = (try? JSONEncoder().encode(compact)) ?? Data()
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func decode(_ loc: String) -> (start: BookPosition, end: BookPosition)? {
        guard loc.count <= 200 else { return nil }
        var base = loc.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base.count % 4 != 0 { base += "=" }
        guard let data = Data(base64Encoded: base), let compact = try? JSONDecoder().decode(Compact.self, from: data),
              compact.s.count == 3, compact.e.count == 3, (compact.s + compact.e).allSatisfy({ (0...10_000_000).contains($0) }) else { return nil }
        let start = BookPosition(chapter: compact.s[0], block: compact.s[1], offset: compact.s[2])
        let end = BookPosition(chapter: compact.e[0], block: compact.e[1], offset: compact.e[2])
        return start <= end ? (start, end) : nil
    }

    static func url(book: UUID, start: BookPosition, end: BookPosition, annotation: UUID? = nil, sha256: String? = nil) -> URL {
        AppRoute.book(id: book, loc: encode(start: start, end: end), annotation: annotation, sha256: sha256).url
    }

    /// The passage a book route names; the book's start when it names none or cannot be read.
    static func link(book: UUID, loc: String?, annotation: UUID? = nil) -> BookLink {
        let place = loc.flatMap(decode)
        let start = place?.start ?? BookPosition(chapter: 0, block: 0, offset: 0)
        return BookLink(bookID: book, start: start, end: place?.end ?? start, annotation: annotation)
    }

    /// Where a link takes the reader: the named highlight where it is now (it may have moved
    /// when the text changed), or else the passage the link was written with. Nil for the
    /// highlight means it is gone or waits unanchored.
    static func target(_ link: BookLink, in marks: [BookAnnotation]) -> (start: BookPosition, end: BookPosition, mark: BookAnnotation?) {
        if let id = link.annotation, let mark = marks.first(where: { $0.id == id }), mark.anchor != .orphaned {
            return (mark.start, mark.end, mark)
        }
        return (link.start, link.end, nil)
    }

    /// The book a link means: the one with its id, or else the one imported from the same file.
    static func resolve(id: UUID?, sha256: String?, in library: BookLibrary) -> UUID? {
        let known = library.ids()
        if let id, known.contains(id) { return id }
        return sha256.flatMap { library.book(withHash: $0) }
    }
}

/// Highlights and notes out of the app, whole: Markdown (with an Obsidian variant), W3C Web
/// Annotation JSON for a lossless backup that can be imported again, and CSV for spreadsheets.
enum BookHighlightsExport {
    enum Format: String, CaseIterable, Identifiable {
        case markdown, obsidian, json, csv
        var id: String { rawValue }
        var title: String {
            switch self {
            case .markdown: return "Markdown"
            case .obsidian: return "Markdown for Obsidian"
            case .json: return "JSON (W3C Web Annotation)"
            case .csv: return "CSV spreadsheet"
            }
        }
        var fileExtension: String {
            switch self {
            case .markdown, .obsidian: return "md"
            case .json: return "json"
            case .csv: return "csv"
            }
        }
    }

    static func fileName(_ book: ReflowBook, _ format: Format) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        let base = book.title.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return String((base.isEmpty ? "Book" : base).prefix(80)) + " highlights." + format.fileExtension
    }

    /// `sha256` is the book file's hash, put in each link so it survives importing the book again.
    static func data(_ format: Format, book: ReflowBook, marks: [BookAnnotation], orphans: [BookAnnotation] = [],
                     exported: Date = Date(), sha256: String? = nil) -> Data {
        switch format {
        case .markdown: return Data(markdown(book: book, marks: marks, orphans: orphans, obsidian: false, exported: exported, sha256: sha256).utf8)
        case .obsidian: return Data(markdown(book: book, marks: marks, orphans: orphans, obsidian: true, exported: exported, sha256: sha256).utf8)
        case .json: return json(book: book, marks: marks, orphans: orphans, exported: exported)
        case .csv: return Data(csv(book: book, marks: marks, orphans: orphans, sha256: sha256).utf8)
        }
    }

    private static func kind(_ mark: BookAnnotation) -> String {
        if mark.style == .underline { return "Underline" }
        return mark.colorHex.caseInsensitiveCompare(BookMarkColors.quote) == .orderedSame ? "Quote" : "Highlight"
    }

    private static func chapterTitle(_ book: ReflowBook, _ c: Int) -> String {
        guard book.chapters.indices.contains(c) else { return "" }
        let title = book.chapters[c].title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? "Chapter \(c + 1)" : title
    }

    static func shortID(_ id: UUID) -> String { String(id.uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(8)) }

    private static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private static func yaml(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ") + "\""
    }

    // MARK: Markdown

    /// One file per book: YAML front matter, the passages by chapter in reading order, each as a
    /// block quote with its note and a link back to the place. No boilerplate around the words.
    static func markdown(book: ReflowBook, marks: [BookAnnotation], orphans: [BookAnnotation] = [], obsidian: Bool,
                         exported: Date = Date(), sha256: String? = nil) -> String {
        let sorted = marks.filter { !$0.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.sorted { $0.start < $1.start }
        var lines = ["---", "title: " + yaml(book.title)]
        if let author = book.author, !author.isEmpty { lines.append("author: " + yaml(author)) }
        lines += ["grimoire_id: " + book.id.uuidString, "source: " + book.source.rawValue,
                  "highlights: \(sorted.count)", "exported: " + day(exported)]
        if obsidian { lines.append("tags: [book, highlights]") }
        lines += ["---", "", "# " + book.title]
        if let author = book.author, !author.isEmpty { lines.append("*" + author + "*") }
        var chapter: Int?
        for mark in sorted {
            if mark.start.chapter != chapter {
                chapter = mark.start.chapter
                lines += ["", "## " + chapterTitle(book, mark.start.chapter)]
            }
            lines.append("")
            lines += passage(mark, book: book, obsidian: obsidian, linked: true, sha256: sha256)
        }
        let lost = orphans.filter { !$0.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if !lost.isEmpty {
            lines += ["", "## Unanchored", "", "*These passages could not be found in the current text of the book.*"]
            for mark in lost {
                lines.append("")
                lines += passage(mark, book: book, obsidian: obsidian, linked: false, sha256: sha256)
                if let reason = mark.unanchored { lines += ["", "*\(reason.explanation)*"] }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func passage(_ mark: BookAnnotation, book: ReflowBook, obsidian: Bool, linked: Bool, sha256: String? = nil) -> [String] {
        var lines = mark.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").map { "> " + $0 }
        if let note = mark.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            lines.append("")
            lines += note.components(separatedBy: "\n")
        }
        var details: [String] = []
        if linked { details.append("[Open in Grimoire](" + BookLocator.url(book: book.id, start: mark.start, end: mark.end, annotation: mark.id, sha256: sha256).absoluteString + ")") }
        if linked, book.source == .pdf, let page = book.sourcePage(at: mark.start) { details.append("p. \(page)") }
        let k = kind(mark)
        if k != "Highlight" { details.append(k) }
        if mark.anchor == .fuzzy { details.append("text changed since marked") }
        var footer = details.joined(separator: " · ")
        if obsidian { footer += (footer.isEmpty ? "" : " ") + "^h-" + shortID(mark.id) }
        if !footer.isEmpty { lines += ["", footer] }
        return lines
    }

    // MARK: CSV

    /// Passages as rows. A cell that a spreadsheet would read as a formula starts with an apostrophe.
    static func csv(book: ReflowBook, marks: [BookAnnotation], orphans: [BookAnnotation] = [], sha256: String? = nil) -> String {
        var rows = [["Title", "Author", "Chapter", "Page", "Kind", "Colour", "Highlight", "Note", "Created", "Status", "Link"]]
        let iso = ISO8601DateFormatter()
        for mark in marks.sorted(by: { $0.start < $1.start }) + orphans {
            let orphan = mark.anchor == .orphaned
            rows.append([
                book.title, book.author ?? "", orphan ? "" : chapterTitle(book, mark.start.chapter),
                (!orphan && book.source == .pdf) ? book.sourcePage(at: mark.start).map(String.init) ?? "" : "",
                kind(mark), BookMarkColors.name(mark.colorHex), mark.excerpt, mark.note ?? "", iso.string(from: mark.created),
                (mark.anchor ?? .ok).rawValue,
                orphan ? "" : BookLocator.url(book: book.id, start: mark.start, end: mark.end, annotation: mark.id, sha256: sha256).absoluteString,
            ])
        }
        return rows.map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    static func cell(_ value: String) -> String {
        var v = value
        if let first = v.first, "=+-@\t\r".contains(first) { v = "'" + v }
        if v.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return v
    }

    // MARK: W3C Web Annotation

    struct Collection: Codable {
        var context = "http://www.w3.org/ns/anno.jsonld"
        var type = "AnnotationCollection"
        var label: String
        var generator = "Grimoire"
        var generated: String
        var total: Int
        var book: BookInfo
        var items: [Item]
        enum CodingKeys: String, CodingKey {
            case context = "@context", type, label, generator, generated, total, book = "grimoire:book", items
        }
    }

    struct BookInfo: Codable {
        var id: String
        var title: String
        var author: String?
        var source: String
    }

    struct Item: Codable {
        var id: String
        var type = "Annotation"
        var motivation: String
        var created: String
        var modified: String?
        var body: [Body]?
        var target: Target
        var style: String
        var color: String
        var anchor: String?
        var chapter: String?
        var page: Int?
        enum CodingKeys: String, CodingKey {
            case id, type, motivation, created, modified, body, target
            case style = "grimoire:style", color = "grimoire:color", anchor = "grimoire:anchor"
            case chapter = "grimoire:chapter", page = "grimoire:page"
        }
    }

    struct Body: Codable {
        var type = "TextualBody"
        var value: String
        var purpose: String
        var format: String?
    }

    struct Target: Codable {
        var source: String
        var selector: [Selector]
    }

    struct Selector: Codable {
        var type: String
        var exact: String?
        var prefix: String?
        var suffix: String?
        var start: BookPosition?
        var end: BookPosition?
    }

    static let positionSelector = "grimoire:PositionSelector"

    private static func isoFormatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }

    static func json(book: ReflowBook, marks: [BookAnnotation], orphans: [BookAnnotation] = [], exported: Date = Date()) -> Data {
        let iso = isoFormatter()
        let items = (marks.sorted { $0.start < $1.start } + orphans).map { mark -> Item in
            var body: [Body] = []
            if let note = mark.note, !note.isEmpty { body.append(Body(value: note, purpose: "commenting", format: "text/markdown")) }
            body.append(Body(value: BookMarkColors.name(mark.colorHex).lowercased(), purpose: "tagging"))
            let orphan = mark.anchor == .orphaned
            return Item(id: "urn:uuid:" + mark.id.uuidString.lowercased(),
                        motivation: (mark.note?.isEmpty == false) ? "commenting" : "highlighting",
                        created: iso.string(from: mark.created), modified: mark.modified.map(iso.string(from:)), body: body,
                        target: Target(source: "urn:grimoire:book:" + book.id.uuidString.lowercased(), selector: [
                            Selector(type: "TextQuoteSelector", exact: mark.excerpt, prefix: mark.prefix, suffix: mark.suffix),
                            Selector(type: positionSelector, start: mark.start, end: mark.end),
                        ]),
                        style: mark.style.rawValue, color: mark.colorHex, anchor: mark.anchor?.rawValue,
                        chapter: orphan ? nil : chapterTitle(book, mark.start.chapter),
                        page: (!orphan && book.source == .pdf) ? book.sourcePage(at: mark.start) : nil)
        }
        let collection = Collection(label: book.title, generated: iso.string(from: exported), total: items.count,
                                    book: BookInfo(id: book.id.uuidString, title: book.title, author: book.author, source: book.source.rawValue),
                                    items: items)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(collection)) ?? Data()
    }

    enum ImportFailure: LocalizedError {
        case unreadable, empty, tooMany
        var errorDescription: String? {
            switch self {
            case .unreadable: return "The file is not a Grimoire highlights export (W3C Web Annotation JSON)."
            case .empty: return "The file has no highlights in it."
            case .tooMany: return "The file has more highlights than a book can hold."
            }
        }
    }

    /// Reads a JSON export back: the book it came from and its marks, exactly as exported.
    static func read(_ data: Data) throws -> (bookID: UUID?, title: String, marks: [BookAnnotation]) {
        guard data.count <= 50_000_000, let collection = try? JSONDecoder().decode(Collection.self, from: data),
              collection.type == "AnnotationCollection" else { throw ImportFailure.unreadable }
        guard collection.items.count <= BookState.maxAnnotations * 2 else { throw ImportFailure.tooMany }
        let iso = isoFormatter(), plain = ISO8601DateFormatter()
        func date(_ s: String) -> Date? { iso.date(from: s) ?? plain.date(from: s) }
        let marks = collection.items.compactMap { item -> BookAnnotation? in
            let raw = item.id.hasPrefix("urn:uuid:") ? String(item.id.dropFirst(9)) : item.id
            guard let id = UUID(uuidString: raw), let style = BookAnnotation.Style(rawValue: item.style),
                  let quote = item.target.selector.first(where: { $0.type == "TextQuoteSelector" }),
                  let exact = quote.exact, !exact.isEmpty, exact.count <= 2000 else { return nil }
            let place = item.target.selector.first { $0.type == positionSelector }
            let start = place?.start ?? BookPosition(chapter: 0, block: 0, offset: 0)
            let note = item.body?.first { $0.purpose == "commenting" }?.value
            let digits = item.color.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            let color = digits.count == 6 && UInt32(digits, radix: 16) != nil ? item.color : BookMarkColors.hexes[0]
            return BookAnnotation(id: id, style: style, colorHex: color, start: start, end: place?.end ?? start, excerpt: exact,
                                  created: date(item.created) ?? Date(), prefix: quote.prefix, suffix: quote.suffix,
                                  anchor: item.anchor.flatMap(BookAnnotation.Anchor.init(rawValue:)),
                                  note: note.map { String($0.prefix(BookAnnotation.maxNote)) }, modified: item.modified.flatMap(date))
        }
        guard !marks.isEmpty else { throw ImportFailure.empty }
        return (UUID(uuidString: collection.book.id), collection.book.title, marks)
    }

    /// Adds imported marks to a book's: each is found in the book's text by its words and
    /// surroundings; one already in the book (by id) is replaced; ones not found are orphaned.
    static func merge(_ imported: [BookAnnotation], into state: BookState, book: ReflowBook) -> (state: BookState, added: Int, orphaned: Int) {
        let placed = BookAnchoring.reanchor(imported, in: book)
        var next = state
        let ids = Set(imported.map(\.id))
        next.annotations.removeAll { ids.contains($0.id) }
        var orphans = (state.orphans ?? []).filter { !ids.contains($0.id) }
        let room = max(0, BookState.maxAnnotations - next.annotations.count)
        next.annotations += placed.kept.prefix(room)
        orphans += placed.orphans.prefix(max(0, BookState.maxAnnotations - orphans.count))
        next.orphans = orphans.isEmpty ? nil : orphans
        return (next, min(room, placed.kept.count), placed.orphans.count)
    }
}
