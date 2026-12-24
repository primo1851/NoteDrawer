import Foundation

/// A book converted to reflowable text (from EPUB or PDF), so the reader chooses the typography.
/// Highlights and underlines point into the text, so they survive any change of font or size.

struct BookRun: Codable, Equatable {
    var text: String
    var italic: Bool? = nil
    var bold: Bool? = nil
    /// Small capitals, where the book sets them (E13).
    var smallCaps: Bool? = nil
    /// Raised text, such as a note number.
    var superscript: Bool? = nil
    /// A link to another place in the book (E13).
    var target: BookPosition? = nil
    /// A link to a web page.
    var url: String? = nil
    /// A note reference: tapping it shows the note in place.
    var noteRef: Bool? = nil
    /// A small picture set in the line, in the book's images folder: a symbol a PDF's font
    /// cannot name, or a picture as small as the type. Its text is one U+FFFC (E16).
    var image: String? = nil

    /// Same styling and link, so two runs can join. A picture stands alone.
    func joins(_ other: BookRun) -> Bool {
        image == nil && other.image == nil
            && italic == other.italic && bold == other.bold && smallCaps == other.smallCaps && superscript == other.superscript
            && target == other.target && url == other.url && noteRef == other.noteRef
    }
}

struct BookBlock: Codable, Equatable {
    enum Kind: String, Codable { case heading, paragraph, quote, image, separator, listItem, tableRow }
    var kind: Kind
    /// 1 to 3 for headings, and how deep a list item is nested.
    var level: Int? = nil
    /// A list item's bullet or number, such as "•" or "3." (E13).
    var marker: String? = nil
    /// A table row of headings. A row's cells are separated by tabs.
    var header: Bool? = nil
    /// Text of a footnote or endnote.
    var note: Bool? = nil
    var runs: [BookRun] = []
    /// File name of an image in the book's images folder.
    var image: String? = nil
    /// The page of the original PDF this block starts on, counted from 1.
    var sourcePage: Int? = nil

    var text: String { runs.map(\.text).joined() }
}

struct BookChapter: Codable, Equatable {
    var title: String
    var blocks: [BookBlock]
}

/// One printed page number from an EPUB's page list and where that page begins (KAN-72).
struct BookPageLabel: Codable, Equatable {
    static let maxLabels = 100_000
    static let maxLength = 24
    var label: String
    var position: BookPosition

    /// Labels kept in reading order, empty or overlong ones dropped, one per place.
    static func cleaned(_ labels: [BookPageLabel]) -> [BookPageLabel] {
        var out: [BookPageLabel] = []
        for var l in labels.prefix(maxLabels) {
            l.label = l.label.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !l.label.isEmpty, l.label.count <= maxLength else { continue }
            // Out-of-order entries would make the number go backwards while reading on.
            if let last = out.last, l.position < last.position { continue }
            if let last = out.last, l.position == last.position { out[out.count - 1] = l; continue }
            out.append(l)
        }
        return out
    }

    /// `<nav epub:type="page-list">`'s links and their text, in order.
    static func navPageList(_ html: String) -> [(label: String, href: String)] {
        var out: [(label: String, href: String)] = []
        var navDepth = 0, inList = false, listDepth = 0
        var href: String?, label = ""
        for token in HTMLScanner.tokens(html) {
            switch token {
            case let .start(name, attributes, selfClosing):
                if name == "nav" && !selfClosing {
                    navDepth += 1
                    if !inList, ((attributes["type"] ?? "") + " " + (attributes["role"] ?? "")).lowercased().contains("page-list") || (attributes["role"] ?? "") == "doc-pagelist" {
                        inList = true; listDepth = navDepth
                    }
                } else if inList, name == "a", let h = attributes["href"] { href = h; label = "" }
            case let .text(t): if href != nil { label += t }
            case let .end(name):
                if name == "a", let h = href { out.append((label.trimmingCharacters(in: .whitespacesAndNewlines), h)); href = nil }
                if name == "nav" { if inList && navDepth == listDepth { inList = false }; navDepth -= 1 }
            }
        }
        return out
    }

    /// The NCX's `<pageList>`: each `<pageTarget>`'s label text and content source.
    static func ncxPageList(_ xml: String) -> [(label: String, href: String)] {
        var out: [(label: String, href: String)] = []
        var inTarget = false, inText = false
        var src: String?, label = ""
        for token in HTMLScanner.tokens(xml) {
            switch token {
            case let .start(name, attributes, selfClosing):
                if name == "pagetarget" && !selfClosing { inTarget = true; src = nil; label = "" }
                else if inTarget && name == "text" && !selfClosing { inText = true }
                else if inTarget && name == "content" { src = attributes["src"] }
            case let .text(t): if inText { label += t }
            case let .end(name):
                if name == "text" { inText = false }
                if name == "pagetarget" {
                    if let src { out.append((label.trimmingCharacters(in: .whitespacesAndNewlines), src)) }
                    inTarget = false
                }
            }
        }
        return out
    }
}

extension ReflowBook {
    /// The printed page that holds a place: the last page that starts at or before it.
    func printedPage(at p: BookPosition) -> String? {
        guard let list = pageList, let first = list.first, first.position <= p else { return nil }
        var low = 0, high = list.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if list[mid].position <= p { low = mid } else { high = mid - 1 }
        }
        return list[low].label
    }

    /// Where a printed page starts, by its label, ignoring case. "p. 12" and "Page 12" are 12.
    func printedPageStart(_ label: String) -> BookPosition? {
        let wanted = label.trimmingCharacters(in: .whitespaces).lowercased()
        guard let pageList, !wanted.isEmpty else { return nil }
        if let exact = pageList.first(where: { $0.label.lowercased() == wanted }) { return exact.position }
        let number = PageNumbering.number(wanted)
        return number.isEmpty ? nil : pageList.first { PageNumbering.number($0.label.lowercased()) == number }?.position
    }

    /// The first and last printed page, to say how far the numbers go: "i to 312".
    var printedPageSpan: String? {
        guard let first = pageList?.first?.label, let last = pageList?.last?.label else { return nil }
        return first == last ? first : first + " to " + last
    }
}

/// The two page numbers Go to page can ask for (KAN-170): the page on the screen, which moves
/// with the type and size, and the printed book's, which a citation gives.
enum PageNumbering: String, CaseIterable, Identifiable {
    case screen, printed
    var id: String { rawValue }

    /// The numbers a book has: `screenPages` is whether its screen pages are counted, which they
    /// are not while scrolling.
    static func offered(by book: ReflowBook, screenPages: Bool) -> [PageNumbering] {
        (screenPages ? [.screen] : []) + (book.pageList?.isEmpty == false ? [.printed] : [])
    }

    /// The number last asked for, while this book has it.
    static func choice(_ stored: String, from offered: [PageNumbering]) -> PageNumbering? {
        PageNumbering(rawValue: stored).flatMap { offered.contains($0) ? $0 : nil } ?? offered.first
    }

    /// A lowercase label without the word "page" in front.
    fileprivate static func number(_ label: String) -> String {
        for word in ["page", "pg", "p"] where label.hasPrefix(word) {
            let rest = label.dropFirst(word.count)
            guard let next = rest.first, next == "." || next.isWhitespace else { continue }
            return rest.trimmingCharacters(in: CharacterSet(charactersIn: ".").union(.whitespaces))
        }
        return label
    }
}

/// Page numbers that do not move when the type, size or margins change (KAN-72): one location
/// per 1,500 characters of text, as KOReader counts its synthetic pages.
extension BookProgress {
    static let charactersPerLocation = 1500

    func location(at p: BookPosition, in book: ReflowBook) -> Int {
        characters(at: p, in: book) / Self.charactersPerLocation + 1
    }

    var locations: Int { max(1, (total + Self.charactersPerLocation - 1) / Self.charactersPerLocation) }

    /// Where a location, from 1, starts.
    func position(ofLocation n: Int, in book: ReflowBook) -> BookPosition {
        let wanted = (min(max(1, n), locations) - 1) * Self.charactersPerLocation
        guard total > 0 else { return BookPosition(chapter: 0, block: 0, offset: 0) }
        return position(atFraction: (Double(wanted) + 0.5) / Double(total), in: book)
    }
}

/// A place in the text: chapter, block and character offset within the block's text.
struct BookPosition: Codable, Equatable, Hashable, Comparable {
    var chapter: Int
    var block: Int
    var offset: Int
    static func < (a: BookPosition, b: BookPosition) -> Bool {
        (a.chapter, a.block, a.offset) < (b.chapter, b.block, b.offset)
    }
}

struct BookAnnotation: Codable, Equatable, Identifiable {
    enum Style: String, Codable, CaseIterable { case highlight, underline }
    var id = UUID()
    var style: Style
    var colorHex: String
    var start: BookPosition
    var end: BookPosition
    var excerpt: String
    var created: Date
    /// How well the mark is still tied to its words after the book's text changed: nil or ok
    /// where they are exactly as marked, fuzzy where they were found with small changes,
    /// orphaned where they could not be found and the mark waits in the Unanchored list.
    enum Anchor: String, Codable { case ok, fuzzy, orphaned }
    /// Up to 32 characters before and after the marked words in the chapter, like the W3C
    /// TextQuoteSelector, so a mark is found again at the right one of several identical passages.
    var prefix: String? = nil
    var suffix: String? = nil
    var anchor: Anchor? = nil
    /// Why an orphaned mark could not be attached (KAN-81), so the Unanchored list can say so.
    enum Unanchored: String, Codable {
        /// Its words are no longer in the book.
        case noMatch
        /// Its words appear in several places and nothing tells them apart.
        case ambiguous
        /// Only similar words were found; attaching them is left to the reader.
        case needsReview
        var explanation: String {
            switch self {
            case .noMatch: return "Its words are no longer in the book."
            case .ambiguous: return "Its words appear in several places."
            case .needsReview: return "Only similar words were found."
            }
        }
    }
    var unanchored: Unanchored? = nil
    /// Where the best candidate was for an ambiguous or needs-review mark, offered as Attach here.
    var suggestedStart: BookPosition? = nil
    var suggestedEnd: BookPosition? = nil
    /// The reader's own note on the passage, as Markdown.
    var note: String? = nil
    var modified: Date? = nil
    /// Themes given to this highlight (KAN-114).
    var themes: [String]? = nil

    static let maxNote = 20_000
}

/// A passage of a book, held by a quote on a notes page.
struct BookLink: Codable, Equatable {
    var bookID: UUID
    var start: BookPosition
    var end: BookPosition
    /// The highlight the link names (KAN-82): the reader goes to where it is now and flashes it.
    var annotation: UUID? = nil
}

struct BookTypography: Codable, Equatable {
    /// Dusk is a warmer night; System follows the iPad's light and dark appearance (E13).
    /// Old paper is a warm aged page with a faint grain (E16).
    /// Black is true black, for OLED screens, with no flash of a lighter page.
    enum Theme: String, Codable, CaseIterable { case paper, white, sepia, night, dusk, system, vellum, black, graphite, midnight }
    var family = "New York"
    var size = 19.0
    var lineSpacing = 1.45
    var margin = 48.0
    var justified = true
    var theme = Theme.paper
    // E13 typesetting; nil keeps the earlier look, so saved settings read as before.
    /// Paragraphs set like a printed book: the first line indented, no space between.
    var indented: Bool? = nil
    /// How eagerly words break at line ends, 0 (never) to 1.
    var hyphenation: Double? = nil
    /// The longest line, in characters; the margins grow on a wide screen to keep it.
    var lineLength: Double? = nil
    /// A large first letter at the start of each chapter.
    var largeInitial: Bool? = nil
    /// Curly quotes and dashes; on unless turned off.
    var curlyQuotes: Bool? = nil
    /// Pages side by side in landscape: nil chooses by width, or 1 or 2.
    var columns: Int? = nil
    /// Set like an old volume (E16): an ornament at each chapter's opening, a red first letter,
    /// ornaments at breaks, old-style numbers, and the chapter at the head of each page with
    /// its number at the foot.
    var oldBook: Bool? = nil

    /// The old-volume look in one step: old paper, an old-style face, indented paragraphs and
    /// a large first letter.
    func asOldBook() -> BookTypography {
        var t = self
        t.theme = .vellum
        t.family = "Hoefler Text"
        t.oldBook = true
        t.largeInitial = true
        t.indented = true
        t.justified = true
        t.curlyQuotes = nil
        return t
    }

    static let lineLengths = 45.0...110.0

    var valid: Bool {
        !family.trimmingCharacters(in: .whitespaces).isEmpty && family.count <= 100
            && (10...48).contains(size) && (1...2.5).contains(lineSpacing) && (0...160).contains(margin)
            && (hyphenation.map { (0...1).contains($0) } ?? true)
            && (lineLength.map { Self.lineLengths.contains($0) } ?? true)
            && (columns.map { (1...2).contains($0) } ?? true)
    }

    /// Whether the page is dark, for highlight strength; nil when it follows the system.
    var dark: Bool? {
        switch theme {
        case .night, .dusk, .black, .graphite, .midnight: return true
        case .system: return nil
        default: return false
        }
    }
}

/// What changes while reading: typography, marks and where the reader stopped.
struct BookState: Codable, Equatable {
    static let maxAnnotations = 5000
    var typography: BookTypography? = nil
    var annotations: [BookAnnotation] = []
    var position: BookPosition? = nil
    /// Reflowed or Original layout, for books from PDF.
    var showsOriginal: Bool? = nil
    /// How far through the book the reader is, 0 to 1 (E12), for the Library's cards.
    var progress: Double? = nil
    /// When the book was last read (E13).
    var lastRead: Date? = nil
    /// The furthest place reached, for how much of each chapter has been read.
    var furthest: BookPosition? = nil
    /// Reading speed learned in this book, in characters a minute.
    var pace: Double? = nil
    var bookmarks: [BookBookmark]? = nil
    /// Marks whose words could not be found after the book was read again. They are kept,
    /// never attached to lookalike text, and listed as Unanchored until removed.
    var orphans: [BookAnnotation]? = nil
    /// Themes given to the whole book (KAN-114).
    var themes: [String]? = nil
}

extension BookState {
    /// This state with the themes of the saved one (KAN-168). A theme renamed, merged or accepted
    /// while the book is open changes the file only; the reader takes the themes from it and keeps
    /// its own place, marks and notes, so its next save does not bring the old names back.
    func adoptingThemes(from stored: BookState) -> BookState {
        var next = self
        next.themes = stored.themes
        let marks = Dictionary(((stored.orphans ?? []) + stored.annotations).map { ($0.id, $0.themes) }, uniquingKeysWith: { _, last in last })
        func adopt(_ mark: inout BookAnnotation) {
            // A mark made since the file was read is only here.
            if let themes = marks[mark.id] { mark.themes = themes }
        }
        for i in next.annotations.indices { adopt(&next.annotations[i]) }
        if var orphans = next.orphans {
            for i in orphans.indices { adopt(&orphans[i]) }
            next.orphans = orphans
        }
        return next
    }
}

struct ReflowBook: Codable, Equatable, Identifiable {
    enum Source: String, Codable { case epub, pdf }
    static let maxBlocks = 200_000
    var version = 1
    var id = UUID()
    var title: String
    var author: String? = nil
    var source: Source
    var chapters: [BookChapter]
    /// The printed book's page numbers, from an EPUB's page list, in reading order (KAN-72).
    var pageList: [BookPageLabel]? = nil

    var valid: Bool {
        version == 1 && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 300
            && (pageList?.count ?? 0) <= BookPageLabel.maxLabels && (pageList ?? []).allSatisfy { !$0.label.isEmpty && $0.label.count <= BookPageLabel.maxLength }
            && !chapters.isEmpty && chapters.reduce(0) { $0 + $1.blocks.count } <= Self.maxBlocks
            && chapters.allSatisfy { $0.blocks.allSatisfy { ($0.level ?? 1) >= 1 && ($0.level ?? 1) <= 3 } }
    }

    func block(at p: BookPosition) -> BookBlock? {
        guard chapters.indices.contains(p.chapter), chapters[p.chapter].blocks.indices.contains(p.block) else { return nil }
        return chapters[p.chapter].blocks[p.block]
    }

    /// A position moved inside the book: an offset past the block's end is clamped.
    func clamped(_ p: BookPosition) -> BookPosition? {
        guard let block = block(at: p) else { return nil }
        return BookPosition(chapter: p.chapter, block: p.block, offset: max(0, min(p.offset, block.text.count)))
    }

    /// The text between two positions, blocks joined by line breaks.
    func excerpt(from start: BookPosition, to end: BookPosition) -> String {
        guard let a = clamped(min(start, end)), let b = clamped(max(start, end)) else { return "" }
        var parts: [String] = []
        var p = BookPosition(chapter: a.chapter, block: a.block, offset: 0)
        while p.chapter < chapters.count {
            let blocks = chapters[p.chapter].blocks
            while p.block < blocks.count {
                let text = blocks[p.block].text
                let from = (p.chapter == a.chapter && p.block == a.block) ? a.offset : 0
                let to = (p.chapter == b.chapter && p.block == b.block) ? b.offset : text.count
                if to > from {
                    let s = text.index(text.startIndex, offsetBy: from), e = text.index(text.startIndex, offsetBy: to)
                    parts.append(String(text[s..<e]))
                }
                if p.chapter == b.chapter && p.block == b.block { return parts.joined(separator: "\n") }
                p.block += 1
            }
            p = BookPosition(chapter: p.chapter + 1, block: 0, offset: 0)
        }
        return parts.joined(separator: "\n")
    }

    /// The source page nearest before a position, for opening the original PDF there.
    func sourcePage(at p: BookPosition) -> Int? {
        guard chapters.indices.contains(p.chapter) else { return nil }
        for c in stride(from: p.chapter, through: 0, by: -1) {
            let blocks = chapters[c].blocks
            let last = c == p.chapter ? min(p.block, blocks.count - 1) : blocks.count - 1
            if last >= 0 { for b in stride(from: last, through: 0, by: -1) { if let page = blocks[b].sourcePage { return page } } }
        }
        return nil
    }

    /// The first position on or after a source page.
    func position(forSourcePage page: Int) -> BookPosition? {
        for (c, chapter) in chapters.enumerated() {
            for (b, block) in chapter.blocks.enumerated() where (block.sourcePage ?? 0) >= page {
                return BookPosition(chapter: c, block: b, offset: 0)
            }
        }
        return nil
    }
}

/// Books are stored app-wide: books/<id>/book.json, state.json, images/ and original.pdf.
struct BookLibrary {
    static let maxBookBytes = 80_000_000
    static let maxImages = 3000
    let folder: URL
    init(folder: URL) { self.folder = folder }
    init(notebooks: URL) { self.init(folder: notebooks.appendingPathComponent("books", isDirectory: true)) }

    func directory(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString, isDirectory: true) }
    func imageURL(_ id: UUID, _ name: String) -> URL? {
        guard ReflowBookImages.validName(name) else { return nil }
        return directory(id).appendingPathComponent("images", isDirectory: true).appendingPathComponent(name)
    }
    func originalURL(_ id: UUID) -> URL { directory(id).appendingPathComponent("original.pdf") }

    func save(_ book: ReflowBook, images: [String: Data], original: Data? = nil) throws {
        guard book.valid, images.count <= Self.maxImages, images.keys.allSatisfy(ReflowBookImages.validName) else { throw DomainError.invalid }
        let data = try JSONEncoder().encode(book)
        guard data.count <= Self.maxBookBytes else { throw DomainError.invalid }
        let dir = directory(book.id)
        let imageDir = dir.appendingPathComponent("images", isDirectory: true)
        try FileManager.default.createDirectory(at: imageDir, withIntermediateDirectories: true)
        for (name, bytes) in images { try bytes.write(to: imageDir.appendingPathComponent(name), options: .atomic) }
        if let original { try original.write(to: originalURL(book.id), options: .atomic) }
        try data.write(to: dir.appendingPathComponent("book.json"), options: .atomic)
    }

    func load(_ id: UUID) -> ReflowBook? {
        let url = directory(id).appendingPathComponent("book.json")
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= Self.maxBookBytes,
              let data = try? Data(contentsOf: url), let book = try? JSONDecoder().decode(ReflowBook.self, from: data),
              book.valid, book.id == id else { return nil }
        return book
    }

    /// The books in the library, by the folders that hold a book file.
    func ids() -> [UUID] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.compactMap(UUID.init(uuidString:)).filter {
            FileManager.default.fileExists(atPath: directory($0).appendingPathComponent("book.json").path)
        }.sorted { $0.uuidString < $1.uuidString }
    }

    func state(_ id: UUID) -> BookState {
        guard let data = try? Data(contentsOf: directory(id).appendingPathComponent("state.json")),
              let state = try? JSONDecoder().decode(BookState.self, from: data) else { return BookState() }
        return state
    }

    func saveState(_ state: BookState, for id: UUID) throws {
        guard state.annotations.count <= BookState.maxAnnotations, (state.orphans?.count ?? 0) <= BookState.maxAnnotations,
              state.typography?.valid != false else { throw DomainError.invalid }
        try FileManager.default.createDirectory(at: directory(id), withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: directory(id).appendingPathComponent("state.json"), options: .atomic)
    }

    func delete(_ id: UUID) throws {
        if FileManager.default.fileExists(atPath: directory(id).path) { try FileManager.default.removeItem(at: directory(id)) }
    }
}

enum ReflowBookImages {
    static let extensions = ["jpg", "jpeg", "png", "gif", "webp", "heic"]
    static func validName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 80 && !name.contains("/") && !name.hasPrefix(".")
            && extensions.contains((name as NSString).pathExtension.lowercased())
    }
}

// MARK: - HTML

/// A forgiving scanner for the XHTML inside EPUBs: tags, text and character references.
enum HTMLToken: Equatable {
    case start(String, [String: String], selfClosing: Bool)
    case end(String)
    case text(String)
}

enum HTMLScanner {
    static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}", "shy": "",
        "mdash": "—", "ndash": "–", "hellip": "…", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”",
        "laquo": "«", "raquo": "»", "copy": "©", "reg": "®", "trade": "™", "deg": "°", "middot": "·",
        "bull": "•", "para": "¶", "sect": "§", "times": "×", "eacute": "é", "egrave": "è", "aacute": "á",
        "agrave": "à", "iacute": "í", "oacute": "ó", "uacute": "ú", "ccedil": "ç", "atilde": "ã", "otilde": "õ",
        "ecirc": "ê", "ocirc": "ô", "acirc": "â", "uuml": "ü", "ouml": "ö", "auml": "ä", "ntilde": "ñ",
        "Eacute": "É", "Aacute": "Á", "Ccedil": "Ç", "thinsp": "\u{2009}", "ensp": "\u{2002}", "emsp": "\u{2003}",
        "zwnj": "", "zwj": ""
    ]

    static func decode(_ text: Substring) -> String {
        guard text.contains("&") else { return String(text) }
        var out = ""
        var rest = text
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            if let semi = after.prefix(12).firstIndex(of: ";") {
                let name = after[..<semi]
                var replacement: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    replacement = UInt32(name.dropFirst(2), radix: 16).flatMap { Unicode.Scalar($0) }.map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    replacement = UInt32(name.dropFirst()).flatMap { Unicode.Scalar($0) }.map { String(Character($0)) }
                } else {
                    replacement = entities[String(name)]
                }
                if let replacement { out += replacement; rest = after[after.index(after: semi)...]; continue }
            }
            out += "&"
            rest = after
        }
        out += rest
        return out
    }

    static func tokens(_ html: String) -> [HTMLToken] {
        var out: [HTMLToken] = []
        var rest = html[...]
        while !rest.isEmpty {
            guard let lt = rest.firstIndex(of: "<") else { out.append(.text(decode(rest))); break }
            if lt > rest.startIndex { out.append(.text(decode(rest[..<lt]))) }
            let tag = rest[lt...]
            if tag.hasPrefix("<!--") {
                guard let close = tag.range(of: "-->") else { break }
                rest = tag[close.upperBound...]; continue
            }
            if tag.hasPrefix("<![CDATA[") {
                guard let close = tag.range(of: "]]>") else { break }
                out.append(.text(String(tag[tag.index(lt, offsetBy: 9)..<close.lowerBound]))); rest = tag[close.upperBound...]; continue
            }
            guard let gt = tag.firstIndex(of: ">") else { out.append(.text(decode(tag))); break }
            let inner = tag[tag.index(after: lt)..<gt]
            rest = tag[tag.index(after: gt)...]
            if inner.hasPrefix("!") || inner.hasPrefix("?") { continue }
            if inner.hasPrefix("/") {
                out.append(.end(localName(inner.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines))))
                continue
            }
            let selfClosing = inner.hasSuffix("/")
            let body = selfClosing ? inner.dropLast() : inner
            let nameEnd = body.firstIndex { $0.isWhitespace } ?? body.endIndex
            let name = localName(String(body[..<nameEnd]))
            out.append(.start(name, attributes(body[nameEnd...]), selfClosing: selfClosing))
            // Script and style bodies are not text.
            if (name == "script" || name == "style") && !selfClosing {
                if let close = rest.range(of: "</\(name)", options: .caseInsensitive) {
                    rest = rest[close.lowerBound...]
                }
            }
        }
        return out
    }

    private static func localName(_ name: String) -> String {
        let lower = name.lowercased()
        return lower.split(separator: ":").last.map(String.init) ?? lower
    }

    static func attributes(_ text: Substring) -> [String: String] {
        var out: [String: String] = [:]
        var rest = text
        while true {
            rest = rest.drop { $0.isWhitespace }
            guard !rest.isEmpty else { break }
            let nameEnd = rest.firstIndex { $0 == "=" || $0.isWhitespace } ?? rest.endIndex
            let name = localName(String(rest[..<nameEnd]))
            rest = rest[nameEnd...].drop { $0.isWhitespace }
            guard rest.first == "=" else { if !name.isEmpty { out[name] = "" }; continue }
            rest = rest.dropFirst().drop { $0.isWhitespace }
            var value: Substring
            if let quote = rest.first, quote == "\"" || quote == "'" {
                let body = rest.dropFirst()
                let close = body.firstIndex(of: quote) ?? body.endIndex
                value = body[..<close]
                rest = close < body.endIndex ? body[body.index(after: close)...] : body[close...]
            } else {
                let close = rest.firstIndex { $0.isWhitespace } ?? rest.endIndex
                value = rest[..<close]; rest = rest[close...]
            }
            if !name.isEmpty { out[name] = decode(value) }
        }
        return out
    }
}

/// Turns XHTML into book blocks. Images are reported by their source path for the caller to resolve.
struct HTMLBlockBuilder {
    private(set) var blocks: [BookBlock] = []
    /// Element ids to the block they start in (E13), for links and notes.
    private(set) var anchors: [String: Int] = [:]
    /// How far into its block an id inside a paragraph sits, such as a page break marker (KAN-72).
    private(set) var anchorOffsets: [String: Int] = [:]
    private var pendingOffsets: [String: Int] = [:]
    private var runs: [BookRun] = []
    private var kind = BookBlock.Kind.paragraph
    private var level: Int?
    private var italic = 0, bold = 0, quote = 0, skip = 0, pre = 0
    /// Open elements that change the text inside them, innermost last.
    private struct Open {
        var name: String
        var note = false
        var link: String?
        var url: String?
        var noteRef = false
        var sup = false
        var smallCaps = false
    }
    private var open: [Open] = []
    private var lists: [(ordered: Bool, next: Int)] = []
    /// A list item started, kept until its first text even through a paragraph inside it.
    private var pendingItem: (level: Int, marker: String)?
    private var item: (level: Int, marker: String)?
    private var inRow = false, rowHeader = false, rowHasCell = false, inHead = false
    private var pendingAnchors: [String] = []
    /// Turns an image source into the name it is stored under.
    var resolveImage: (String) -> String? = { _ in nil }
    /// Turns a link into a key for a place in the book, or nil for a web address.
    var resolveLink: (String) -> String? = { _ in nil }

    static let blockTags: Set<String> = ["p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "blockquote", "pre", "dd", "dt",
                                         "figcaption", "section", "article", "header", "footer", "aside", "tr", "caption", "body", "ul", "ol", "table", "figure", "nav"]
    static let voidTags: Set<String> = ["br", "hr", "img", "image", "meta", "link", "input", "col", "wbr", "source", "area", "base"]
    static let bullets = ["•", "◦", "▪"]

    private static func isNote(_ attributes: [String: String]) -> Bool {
        let type = (attributes["type"] ?? "") + " " + (attributes["role"] ?? "")
        let words = type.lowercased().split(whereSeparator: { $0 == " " }).map(String.init)
        return words.contains { ["footnote", "endnote", "rearnote", "footnotes", "endnotes", "rearnotes", "note", "doc-footnote", "doc-endnote", "doc-endnotes"].contains($0) }
    }

    private static func isNoteRef(_ attributes: [String: String]) -> Bool {
        let type = ((attributes["type"] ?? "") + " " + (attributes["role"] ?? "")).lowercased()
        return type.contains("noteref")
    }

    private static func isSmallCaps(_ attributes: [String: String]) -> Bool {
        let style = (attributes["style"] ?? "").lowercased().replacingOccurrences(of: " ", with: "")
        if style.contains("font-variant:small-caps") { return true }
        let classes = (attributes["class"] ?? "").lowercased().split(separator: " ").map(String.init)
        return classes.contains { $0 == "sc" || $0.contains("smallcap") || $0.contains("small-cap") }
    }

    mutating func add(_ tokens: [HTMLToken]) {
        for token in tokens {
            switch token {
            case let .start(name, attributes, selfClosing):
                if ["head", "script", "style", "title"].contains(name) { if !selfClosing { skip += 1 }; continue }
                if skip > 0 { continue }
                // A new block ends the one before, so an id on it marks the new one.
                if (Self.blockTags.contains(name) || name == "hr") && !inRow { flush() }
                for key in ["id", "name"] where key == "id" || name == "a" {
                    if let id = attributes[key], !id.isEmpty, pendingAnchors.count < 50 {
                        pendingAnchors.append(id)
                        if !runs.isEmpty { pendingOffsets[id] = runs.reduce(0) { $0 + $1.text.count } }
                    }
                }
                if !selfClosing && !Self.voidTags.contains(name) {
                    var element = Open(name: name)
                    element.note = Self.isNote(attributes) && !Self.isNoteRef(attributes)
                    element.sup = name == "sup"
                    element.smallCaps = Self.isSmallCaps(attributes)
                    if name == "a", let href = attributes["href"], !href.isEmpty {
                        element.noteRef = Self.isNoteRef(attributes)
                        if let key = resolveLink(href) { element.link = key }
                        else if href.lowercased().hasPrefix("http://") || href.lowercased().hasPrefix("https://") { element.url = href }
                    }
                    open.append(element)
                }
                switch name {
                case "br": append("\n")
                case "hr": flush(); appendBlock(BookBlock(kind: .separator))
                case "img", "image":
                    let source = attributes["src"] ?? attributes["href"] ?? ""
                    if let name = resolveImage(source) {
                        flush()
                        var block = BookBlock(kind: .image)
                        block.image = name
                        if let alt = attributes["alt"], !alt.trimmingCharacters(in: .whitespaces).isEmpty { block.runs = [BookRun(text: alt)] }
                        appendBlock(block)
                    }
                case "i", "em", "cite", "var", "dfn": if !selfClosing { italic += 1 }
                case "b", "strong": if !selfClosing { bold += 1 }
                case "thead": inHead = !selfClosing
                case "td", "th":
                    guard inRow else { continue }
                    if rowHasCell {
                        if let last = runs.last {
                            let trimmed = String(last.text.reversed().drop { $0 == " " }.reversed())
                            if trimmed.isEmpty { runs.removeLast() } else { runs[runs.count - 1].text = trimmed }
                        }
                        runs.append(BookRun(text: "\t"))
                    }
                    rowHasCell = true
                    if name == "th" || inHead { rowHeader = true }
                case "ul", "ol":
                    flush()
                    if !selfClosing {
                        let start = attributes["start"].flatMap { Int($0) } ?? 1
                        lists.append((name == "ol", start))
                    }
                case "li":
                    flush()
                    let depth = max(1, min(3, lists.count))
                    var marker = Self.bullets[depth - 1]
                    if let last = lists.last, last.ordered {
                        marker = "\(last.next)."
                        lists[lists.count - 1].next += 1
                    }
                    pendingItem = (depth, marker)
                case "tr":
                    flush()
                    inRow = true; rowHeader = false; rowHasCell = false
                default:
                    guard Self.blockTags.contains(name), !inRow else { continue }
                    flush()
                    if name.count == 2, name.hasPrefix("h"), let n = Int(name.dropFirst()) {
                        kind = .heading; level = min(3, n)
                    } else if name == "blockquote" {
                        if !selfClosing { quote += 1 }
                    } else if name == "pre" {
                        if !selfClosing { pre += 1 }
                    }
                }
            case let .end(name):
                if ["head", "script", "style", "title"].contains(name) { skip = max(0, skip - 1); continue }
                if skip > 0 { continue }
                switch name {
                case "i", "em", "cite", "var", "dfn": italic = max(0, italic - 1)
                case "b", "strong": bold = max(0, bold - 1)
                case "thead": inHead = false
                case "tr":
                    flushRow()
                case "ul", "ol":
                    flush()
                    if !lists.isEmpty { lists.removeLast() }
                    pendingItem = nil
                default:
                    if Self.blockTags.contains(name), !inRow {
                        flush()
                        if name == "blockquote" { quote = max(0, quote - 1) }
                        if name == "pre" { pre = max(0, pre - 1) }
                        if name == "li" { pendingItem = nil }
                    }
                }
                if let i = open.lastIndex(where: { $0.name == name }) { open.removeSubrange(i...) }
            case let .text(text):
                if skip > 0 { continue }
                append(text)
            }
        }
    }

    private mutating func append(_ text: String) {
        var t = text
        if pre == 0 && text != "\n" {
            // Whitespace in HTML collapses to one space.
            var collapsed = ""
            var space = false
            for c in text {
                // "\r\n" is one Character; non-breaking spaces are kept.
                if c.unicodeScalars.allSatisfy({ $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" }) {
                    if !space { collapsed.append(" ") }
                    space = true
                } else { collapsed.append(c); space = false }
            }
            t = collapsed
        }
        guard !t.isEmpty else { return }
        if runs.isEmpty, t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        if runs.isEmpty, let pending = pendingItem { item = pending; pendingItem = nil }
        let previous = runs.last?.text.last
        if t.first == " ", previous == nil || previous == " " || previous == "\n" || previous == "\t" { t.removeFirst() }
        guard !t.isEmpty else { return }
        let link = open.last { $0.link != nil || $0.url != nil }
        let raised = open.contains { $0.sup }
        var run = BookRun(text: t, italic: italic > 0 ? true : nil, bold: bold > 0 ? true : nil)
        run.smallCaps = open.contains { $0.smallCaps } ? true : nil
        run.superscript = raised ? true : nil
        // Links carry their key in `url` until the book is put together; see EPUBImport.
        if let key = link?.link { run.url = EPUBImport.internalPrefix + key } else { run.url = link?.url }
        // A raised number inside a link is a note reference, even without the EPUB type.
        if link != nil, link?.noteRef == true || (raised && t.count <= 4) { run.noteRef = true }
        if let last = runs.last, last.joins(run) {
            runs[runs.count - 1].text += t
        } else {
            runs.append(run)
        }
    }

    private mutating func appendBlock(_ block: BookBlock, trimmed: Int = 0) {
        var block = block
        if open.contains(where: { $0.note }) { block.note = true }
        for id in pendingAnchors where anchors[id] == nil {
            anchors[id] = blocks.count
            if let offset = pendingOffsets[id] { anchorOffsets[id] = min(block.text.count, max(0, offset - trimmed)) }
        }
        pendingAnchors = []; pendingOffsets = [:]
        blocks.append(block)
    }

    private mutating func flushRow() {
        inRow = false
        guard runs.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { runs = []; return }
        let header = rowHeader
        kind = .tableRow
        flush()
        if let last = blocks.last, last.kind == .tableRow { blocks[blocks.count - 1].header = header ? true : nil }
    }

    mutating func flush() {
        defer { runs = []; kind = .paragraph; level = nil; item = nil }
        // Trim the block's outer whitespace, keeping line breaks and cell tabs inside.
        let rowKind = kind == .tableRow
        var leading = 0
        while let first = runs.first, first.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !(rowKind && first.text == "\t") { leading += first.text.count; runs.removeFirst() }
        while let last = runs.last, last.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !(rowKind && last.text == "\t") { runs.removeLast() }
        guard !runs.isEmpty else { pendingOffsets = [:]; return }
        let firstLength = runs[0].text.count
        runs[0].text = String(runs[0].text.drop { $0 == " " || $0 == "\u{00A0}" })
        let trimmed = leading + firstLength - runs[0].text.count
        runs[runs.count - 1].text = String(runs[runs.count - 1].text.reversed().drop { $0 == " " || $0 == "\n" }.reversed())
        let blockKind: BookBlock.Kind
        if kind == .heading { blockKind = .heading }
        else if rowKind { blockKind = .tableRow }
        else if item != nil { blockKind = .listItem }
        else { blockKind = quote > 0 ? .quote : .paragraph }
        var block = BookBlock(kind: blockKind, runs: runs)
        block.level = kind == .heading ? (level ?? 1) : item?.level
        block.marker = blockKind == .listItem ? item?.marker : nil
        appendBlock(block, trimmed: trimmed)
    }

    mutating func finish() -> [BookBlock] {
        flush()
        // Ids after the last block point at its end.
        if !blocks.isEmpty { for id in pendingAnchors where anchors[id] == nil { anchors[id] = blocks.count - 1 } }
        pendingAnchors = []; pendingOffsets = [:]
        return blocks
    }
}

// MARK: - EPUB

enum EPUBImport {
    enum Failure: LocalizedError {
        case notEPUB, protected, empty
        var errorDescription: String? {
            switch self {
            case .notEPUB: return "The file is not a readable EPUB."
            case .protected: return "This EPUB is protected by DRM and cannot be opened. Import a DRM-free copy."
            case .empty: return "The EPUB has no readable text."
            }
        }
    }
    static let maxImageBytes = 60_000_000
    /// Marks a link's key inside the book while it is being read, before it becomes a place.
    static let internalPrefix = "grimoire-internal:"

    /// Reads an EPUB through `read`, which returns a file inside the archive by its path.
    /// `names` lists the archive's files, so a book whose container.xml is missing or wrong can
    /// still be found (KAN-78).
    static func book(title fallback: String, names: [String] = [], read: @escaping (String) throws -> Data?) throws -> (book: ReflowBook, images: [String: Data]) {
        func text(_ path: String) throws -> String? {
            guard let data = try read(path) else { return nil }
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        }
        if let encryption = try text("META-INF/encryption.xml") {
            // Font obfuscation is allowed; anything else means DRM.
            let uris = HTMLScanner.tokens(encryption).compactMap { token -> String? in
                if case let .start("cipherreference", attributes, _) = token { return attributes["uri"] }
                return nil
            }
            if uris.contains(where: { uri in !["ttf", "otf", "woff", "woff2"].contains((uri as NSString).pathExtension.lowercased()) }) {
                throw Failure.protected
            }
        }
        // The package file named by container.xml, else the first .opf in the archive.
        let named = try text("META-INF/container.xml").flatMap { container in
            HTMLScanner.tokens(container).lazy.compactMap({ token -> String? in
                if case let .start("rootfile", attributes, _) = token { return attributes["full-path"] }
                return nil
            }).first
        }
        let candidates = ([named].compactMap { $0 } + names.filter { $0.lowercased().hasSuffix(".opf") })
        var opfPath = "", opf = ""
        for candidate in candidates { if let found = try? text(candidate) { opfPath = candidate; opf = found; break } }
        guard !opf.isEmpty || !names.isEmpty else { throw Failure.notEPUB }
        let base = (opfPath as NSString).deletingLastPathComponent

        var manifest: [String: (href: String, type: String)] = [:]
        var navPath: String?, ncxPath: String?
        var manifestOrder: [String] = []
        var spine: [String] = []
        var title: String?, author: String?
        var capture: String?
        var captured = ""
        for token in HTMLScanner.tokens(opf) {
            switch token {
            case let .start(name, attributes, selfClosing):
                if name == "item", let id = attributes["id"], let href = attributes["href"] {
                    if manifest[id] == nil { manifestOrder.append(id) }
                    manifest[id] = (resolve(href, against: base), attributes["media-type"] ?? "")
                    if (attributes["properties"] ?? "").split(separator: " ").contains("nav") { navPath = manifest[id]?.href }
                    if attributes["media-type"] == "application/x-dtbncx+xml" { ncxPath = manifest[id]?.href }
                } else if name == "itemref", let id = attributes["idref"] {
                    spine.append(id)
                } else if (name == "title" && title == nil) || (name == "creator" && author == nil), !selfClosing {
                    capture = name; captured = ""
                }
            case let .text(t): if capture != nil { captured += t }
            case let .end(name):
                if name == capture {
                    let value = captured.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !value.isEmpty { if name == "title" { title = value } else { author = value } }
                    capture = nil
                }
            }
        }

        // No spine: read the manifest's pages in order. No package file at all: every page in
        // the archive by name, so a damaged book still opens (KAN-78).
        if spine.filter({ manifest[$0] != nil }).isEmpty { spine = manifestOrder }
        if manifest.isEmpty {
            for name in names where ["xhtml", "html", "htm"].contains((name as NSString).pathExtension.lowercased()) {
                manifest[name] = (name, "application/xhtml+xml"); spine.append(name)
            }
        }
        guard !spine.isEmpty else { throw Failure.notEPUB }

        var images: [String: Data] = [:]
        var imageNames: [String: String] = [:]
        var imageBytes = 0
        var chapters: [BookChapter] = []
        // Where each file and element id ended up, for links and notes (E13).
        var places: [String: BookPosition] = [:]
        // Ids inside a paragraph, to the character: page break markers usually are (KAN-72).
        var pageBreaks: [String: BookPosition] = [:]
        for id in spine {
            guard let item = manifest[id], item.type.contains("html") || item.href.hasSuffix("html") || item.href.hasSuffix("htm"),
                  let html = try text(item.href) else { continue }
            let folder = (item.href as NSString).deletingLastPathComponent
            var builder = HTMLBlockBuilder()
            builder.resolveImage = { source in
                let path = resolve(source, against: folder)
                if let known = imageNames[path] { return known }
                let ext = (path as NSString).pathExtension.lowercased()
                guard ReflowBookImages.extensions.contains(ext), images.count < BookLibrary.maxImages,
                      let data = try? read(path), imageBytes + data.count <= maxImageBytes else { return nil }
                let name = "image\(images.count + 1).\(ext)"
                images[name] = data; imageNames[path] = name; imageBytes += data.count
                return name
            }
            let file = item.href
            builder.resolveLink = { href in
                let lower = href.lowercased()
                if lower.hasPrefix("http:") || lower.hasPrefix("https:") || lower.hasPrefix("mailto:") || lower.hasPrefix("data:") { return nil }
                let fragment = href.firstIndex(of: "#").map { String(href[href.index(after: $0)...]) }
                let path = href.hasPrefix("#") ? file : resolve(href, against: folder)
                return fragment.map { path + "#" + ($0.removingPercentEncoding ?? $0) } ?? path
            }
            builder.add(HTMLScanner.tokens(html))
            let blocks = builder.finish()
            guard blocks.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.kind == .image }) else { continue }
            let heading = blocks.first { $0.kind == .heading }?.text
            let index = chapters.count
            places[file] = BookPosition(chapter: index, block: 0, offset: 0)
            for (anchor, block) in builder.anchors {
                places[file + "#" + anchor] = BookPosition(chapter: index, block: block, offset: 0)
                if let offset = builder.anchorOffsets[anchor] { pageBreaks[file + "#" + anchor] = BookPosition(chapter: index, block: block, offset: offset) }
            }
            chapters.append(BookChapter(title: String((heading ?? "Part \(chapters.count + 1)").prefix(200)), blocks: blocks))
        }
        guard !chapters.isEmpty else { throw Failure.empty }
        // Links become places in the book; links to places that were not kept stay as plain text.
        for c in chapters.indices {
            for b in chapters[c].blocks.indices {
                for r in chapters[c].blocks[b].runs.indices {
                    guard let url = chapters[c].blocks[b].runs[r].url, url.hasPrefix(internalPrefix) else { continue }
                    let key = String(url.dropFirst(internalPrefix.count))
                    chapters[c].blocks[b].runs[r].url = nil
                    chapters[c].blocks[b].runs[r].target = places[key] ?? places[String(key.split(separator: "#").first ?? "")]
                    if chapters[c].blocks[b].runs[r].target == nil { chapters[c].blocks[b].runs[r].noteRef = nil }
                }
            }
        }
        var book = ReflowBook(title: String((title ?? fallback).prefix(300)), author: author.map { String($0.prefix(200)) }, source: .epub, chapters: chapters)
        guard book.valid else { throw Failure.empty }
        // The printed page numbers, from the navigation document or else the NCX (KAN-72).
        var pages: [(label: String, href: String)] = []
        var listFolder = ""
        if let navPath, let nav = try? text(navPath) {
            pages = BookPageLabel.navPageList(nav); listFolder = (navPath as NSString).deletingLastPathComponent
        }
        if pages.isEmpty, let ncxPath, let ncx = try? text(ncxPath) {
            pages = BookPageLabel.ncxPageList(ncx); listFolder = (ncxPath as NSString).deletingLastPathComponent
        }
        let labels = pages.compactMap { page -> BookPageLabel? in
            let path = resolve(page.href, against: listFolder)
            let fragment = page.href.firstIndex(of: "#").map { String(page.href[page.href.index(after: $0)...]) }
            let key = fragment.map { path + "#" + ($0.removingPercentEncoding ?? $0) } ?? path
            guard let position = pageBreaks[key] ?? places[key] ?? places[path] else { return nil }
            return BookPageLabel(label: page.label, position: book.clamped(position) ?? position)
        }
        let list = BookPageLabel.cleaned(labels)
        if !list.isEmpty { book.pageList = list }
        return (book, images)
    }

    /// A path inside the archive from a link relative to a folder; fragments and queries dropped.
    static func resolve(_ href: String, against folder: String) -> String {
        var link = href
        if let cut = link.firstIndex(where: { $0 == "#" || $0 == "?" }) { link = String(link[..<cut]) }
        link = link.removingPercentEncoding ?? link
        var parts = link.hasPrefix("/") ? [] : folder.split(separator: "/").map(String.init)
        for piece in link.split(separator: "/") {
            if piece == ".." { if !parts.isEmpty { parts.removeLast() } } else if piece != "." { parts.append(String(piece)) }
        }
        return parts.joined(separator: "/")
    }
}

// MARK: - PDF reflow

/// One line of text taken from a PDF page, with its look and place (points from the page's top-left).
struct PDFTextLine: Equatable {
    var text: String
    var size: Double
    var bold = false
    var italic = false
    var x: Double
    var y: Double
    var width: Double
    var page: Int
    var pageWidth: Double
    var pageHeight: Double
    /// The pictures standing in for the line's U+FFFC characters, in order (E16).
    var images: [String] = []
    /// Which column of its page the line is in, from the left; 0 on a one-column page (KAN-73).
    var column = 0
}

/// Reading order for pages set in columns, after k2pdfopt: find a gutter (a vertical gap that
/// text does not cross, in the middle of the page, with text on both sides at the same
/// heights), then read each band column by column. Lines running across the gutter, such as
/// a full-width heading, end one band and start the next (KAN-73).
enum PDFColumns {
    static func ordered(_ lines: [PDFTextLine]) -> [PDFTextLine] {
        var pages: [Int: [PDFTextLine]] = [:]
        var order: [Int] = []
        for line in lines {
            if pages[line.page] == nil { order.append(line.page) }
            pages[line.page, default: []].append(line)
        }
        return order.flatMap { page(pages[$0]!) }
    }

    /// The x of the gutter on a page, or nil when it is set in one column.
    static func gutter(_ lines: [PDFTextLine]) -> Double? {
        guard lines.count >= 8, let width = lines.first?.pageWidth, width > 0 else { return nil }
        let bins = 200
        var cover = [Int](repeating: 0, count: bins)
        for l in lines {
            let a = max(0, min(bins - 1, Int(l.x / width * Double(bins))))
            let b = max(0, min(bins - 1, Int((l.x + l.width) / width * Double(bins))))
            if a <= b { for i in a...b { cover[i] += 1 } }
        }
        // The least-crossed stretch of the middle of the page; a few full-width lines may cross it.
        let lo = bins * 3 / 10, hi = bins * 7 / 10
        let least = cover[lo...hi].min() ?? 0
        guard least <= max(2, lines.count / 6) else { return nil }
        var best: (start: Int, length: Int)?
        var i = lo
        while i <= hi {
            guard cover[i] == least else { i += 1; continue }
            var j = i
            while j + 1 <= hi && cover[j + 1] == least { j += 1 }
            if (j - i + 1) > (best?.length ?? 0) { best = (i, j - i + 1) }
            i = j + 1
        }
        guard let run = best else { return nil }
        let g = (Double(run.start) + Double(run.length) / 2) / Double(bins) * width
        let left = lines.filter { $0.x + $0.width <= g }, right = lines.filter { $0.x >= g }
        guard left.count >= 3, right.count >= 3 else { return nil }
        // Text columns run up to the gutter; short cells of a table or form stop well before it.
        let ends = left.map { $0.x + $0.width }.sorted()
        guard ends[ends.count / 2] >= Double(run.start) / Double(bins) * width - width * 0.08 else { return nil }
        // Both sides must hold text at the same heights, or it is a single column beside a margin note.
        let top = max(left.map(\.y).min()!, right.map(\.y).min()!)
        let bottom = min(left.map(\.y).max()!, right.map(\.y).max()!)
        let span = (lines.map(\.y).max()! - lines.map(\.y).min()!)
        guard span > 0, (bottom - top) / span >= 0.3 else { return nil }
        return g
    }

    static func page(_ lines: [PDFTextLine]) -> [PDFTextLine] {
        let byY = lines.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        guard let g = gutter(lines) else { return lines }
        var result: [PDFTextLine] = []
        var left: [PDFTextLine] = [], right: [PDFTextLine] = []
        func flush() {
            result += left.map { var l = $0; l.column = 0; return l }
            result += right.map { var l = $0; l.column = 1; return l }
            left = []; right = []
        }
        for line in byY {
            if line.x + line.width <= g { left.append(line) }
            else if line.x >= g { right.append(line) }
            else { flush(); result.append(line) }   // across the gutter: a band ends here
        }
        flush()
        return result
    }
}

/// A picture on a PDF page, in points from the page's top-left, saved in the book's images
/// folder under `name` (E16).
struct PDFFigure: Equatable {
    var name: String
    var page: Int
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var pageWidth: Double
    var pageHeight: Double
}

/// Rebuilds paragraphs and headings from a PDF's lines, as Calibre does: running headers, footers
/// and page numbers are dropped, lines are rejoined and words split at line ends are mended.
enum PDFReflow {
    /// The character that stands for a picture in the text.
    static let pictureMark: Character = "\u{FFFC}"

    /// The pictures worth keeping: not a page-sized picture under the text (the paper, or the
    /// scan under recognised text) and not a logo or border repeated at a page's edge (E16).
    static func keptFigures(_ figures: [PDFFigure], lines: [PDFTextLine]) -> [PDFFigure] {
        let pageCount = Set(lines.map(\.page)).count
        // A broken crop box or image placement can report impossible numbers; those pictures go.
        var kept = figures.filter { f in
            f.width >= 4 && f.height >= 4 && f.pageWidth > 0 && f.pageHeight > 0 &&
            [f.x, f.y, f.width, f.height, f.pageWidth, f.pageHeight].allSatisfy { $0.isFinite && abs($0) < 1e9 }
        }
        func underText(_ f: PDFFigure) -> Bool {
            let area: Double = f.width * f.height
            guard area >= f.pageWidth * f.pageHeight * 0.4 else { return false }
            var inside = 0
            for l in lines where l.page == f.page {
                let centre: Double = l.x + l.width / 2
                let across = centre >= f.x && centre <= f.x + f.width
                let down = l.y >= f.y && l.y <= f.y + f.height
                if across && down { inside += 1 }
            }
            return inside >= 3
        }
        kept.removeAll(where: underText)
        func atEdge(_ f: PDFFigure) -> Bool {
            let bottom: Double = f.y + f.height
            return bottom < f.pageHeight * 0.12 || f.y > f.pageHeight * 0.88
        }
        func place(_ f: PDFFigure) -> String { String(format: "%.0f/%.0f/%.0f/%.0f", f.x, f.y, f.width, f.height) }
        var seen: [String: Set<Int>] = [:]
        for f in kept where atEdge(f) { seen[place(f), default: []].insert(f.page) }
        let repeatAt = max(3, min(5, pageCount / 2))
        kept.removeAll { atEdge($0) && (seen[place($0)]?.count ?? 0) >= repeatAt }
        return kept
    }

    static func chapters(from input: [PDFTextLine], figures pictures: [PDFFigure] = [], title: String) -> [BookChapter] {
        var lines = input.filter {
            !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && $0.size > 0
                && [$0.x, $0.y, $0.width, $0.size, $0.pageWidth, $0.pageHeight].allSatisfy { $0.isFinite && abs($0) < 1e9 }
        }
        guard !lines.isEmpty else { return [] }
        lines = PDFColumns.ordered(lines)
        let pageCount = Set(lines.map(\.page)).count
        var figures = keptFigures(pictures, lines: lines)

        // Running heads and feet: text near the top or bottom repeated on many pages, or a bare page number.
        func edge(_ l: PDFTextLine) -> Bool { l.y < l.pageHeight * 0.09 || l.y > l.pageHeight * 0.91 }
        func key(_ text: String) -> String { text.lowercased().filter { !$0.isNumber && !$0.isWhitespace } }
        var seen: [String: Set<Int>] = [:]
        for l in lines where edge(l) { seen[key(l.text), default: []].insert(l.page) }
        // A chapter's own running head repeats only on that chapter's pages, so three pages are
        // enough at the edges (E16); the book's title repeats on many more.
        let repeatAt = min(3, max(2, pageCount / 2))
        lines.removeAll { l in
            guard edge(l) else { return false }
            let k = key(l.text)
            return isPageNumber(l.text) || (k.count >= 2 && (seen[k]?.count ?? 0) >= repeatAt)
        }
        guard !lines.isEmpty else { return [] }

        // Body size: the size most characters are set in.
        var weight: [Double: Int] = [:]
        for l in lines { weight[(l.size * 2).rounded() / 2, default: 0] += l.text.count }
        let body = weight.max { $0.value < $1.value }?.key ?? 11

        // A picture no taller than the type, level with a line, is set in that line (E16).
        let linesOnPage = Dictionary(grouping: lines.indices, by: { lines[$0].page })
        figures = figures.filter { f in
            guard f.height <= body * 2.2, f.width <= max(body * 6, f.pageWidth * 0.2) else { return true }
            let middle = f.y + f.height / 2
            var nearest: (index: Int, distance: Double)?
            for i in linesOnPage[f.page] ?? [] {
                let l = lines[i]
                let top: Double = l.y - l.size * 0.3
                let bottom: Double = l.y + l.size * 1.4
                guard middle >= top, middle <= bottom else { continue }
                let start: Double = l.x - body * 4
                let end: Double = l.x + l.width + body * 4
                guard f.x + f.width >= start, f.x <= end else { continue }
                let distance: Double = abs(l.y + l.size * 0.55 - middle)
                if nearest.map({ distance < $0.distance }) ?? true { nearest = (i, distance) }
            }
            guard let i = nearest?.index else { return true }
            insertPicture(f, into: &lines[i])
            return false
        }
        figures.sort { ($0.page, $0.y, $0.x) < ($1.page, $1.y, $1.x) }

        // A decorated first letter set large on its own line belongs to the paragraph after it.
        var mended: [PDFTextLine] = []
        var capital: PDFTextLine?
        for l in lines {
            let text = l.text.trimmingCharacters(in: .whitespaces)
            if text.count <= 2, text.allSatisfy(\.isLetter), l.size >= body * 1.6 {
                if let pending = capital { mended.append(pending) }
                capital = l
                continue
            }
            if var pending = capital {
                capital = nil
                // Beside the first line, level with it: a chapter's numeral stands apart, above.
                if pending.page == l.page && !isHeading(l, body: body) && pending.x <= l.x + 2 && abs(l.y - pending.y) < body * 2 {
                    var joined = l
                    joined.text = pending.text.trimmingCharacters(in: .whitespaces) + text
                    joined.x = min(l.x, pending.x)
                    mended.append(joined)
                    continue
                }
                pending.text = pending.text.trimmingCharacters(in: .whitespaces)
                mended.append(pending)
            }
            mended.append(l)
        }
        if let pending = capital { mended.append(pending) }
        lines = mended

        // Footnotes: the small lines at the foot of a page, below its body text. They are kept
        // apart and set after the paragraph that was running on their page, as notes (E16).
        var footnotes: [Int: [PDFTextLine]] = [:]
        var footnoteLines = Set<Int>()
        let byPage = Dictionary(grouping: lines.indices, by: { lines[$0].page })
        for (page, indices) in byPage {
            let ordered = indices.sorted { lines[$0].y < lines[$1].y }
            var foot: [Int] = []
            for i in ordered.reversed() {
                let l = lines[i]
                guard l.size <= body * 0.88, l.y > l.pageHeight * 0.55, !isHeading(l, body: body) else { break }
                foot.insert(i, at: 0)
            }
            // Only when body text stands above them on the page.
            guard !foot.isEmpty, foot.count < ordered.count,
                  ordered.contains(where: { !foot.contains($0) && abs(lines[$0].size - body) < 0.6 }) else { continue }
            footnotes[page] = foot.map { lines[$0] }
            footnoteLines.formUnion(foot)
        }
        lines = lines.indices.filter { !footnoteLines.contains($0) }.map { lines[$0] }
        guard !lines.isEmpty else { return [] }
        // Heading sizes, largest first, at most three levels.
        let headingSizes = Array(Set(lines.filter { sizedHeading($0, body: body) }.map { ($0.size * 2).rounded() / 2 })).sorted(by: >).prefix(3)
        func level(_ l: PDFTextLine) -> Int {
            if let i = headingSizes.firstIndex(of: (l.size * 2).rounded() / 2) { return i + 1 }
            // "Chapter 3" set at the body size still opens a chapter.
            return isChapterLabel(l.text) ? 1 : 3
        }

        // Usual distance between body lines, and each page's left edge and line width.
        var gaps: [Double] = []
        for (a, b) in zip(lines, lines.dropFirst()) where a.page == b.page && abs(a.size - body) < 0.6 && abs(b.size - body) < 0.6 {
            let gap = b.y - a.y
            if gap > 0 && gap < body * 3 { gaps.append(gap) }
        }
        let lineGap = gaps.isEmpty ? body * 1.3 : gaps.sorted()[gaps.count / 2]
        // Measured per column, so a second column's lines do not all read as indented (KAN-73).
        struct Column: Hashable { let page: Int; let column: Int }
        func column(_ l: PDFTextLine) -> Column { Column(page: l.page, column: l.column) }
        var left: [Column: Double] = [:], measure: [Column: Double] = [:]
        for key in Set(lines.map(column)) {
            let bodyLines = lines.filter { column($0) == key && abs($0.size - body) < 0.6 }
            let xs = bodyLines.map(\.x).sorted()
            left[key] = xs.isEmpty ? 0 : xs[xs.count / 4]
            let widths = bodyLines.map(\.width).sorted()
            measure[key] = widths.isEmpty ? 0 : widths[widths.count * 3 / 4]
        }

        var blocks: [BookBlock] = []
        var current: BookBlock?
        var previous: PDFTextLine?
        func close() { if let c = current, !c.text.trimmingCharacters(in: .whitespaces).isEmpty { blocks.append(c) }; current = nil }
        // A picture is set where it stands on the page; one that interrupts a sentence waits
        // for the paragraph to end (E16).
        var pendingFigures = figures[...]
        var waiting: [PDFFigure] = []
        func picture(_ f: PDFFigure) {
            var block = BookBlock(kind: .image)
            block.image = f.name
            block.sourcePage = f.page + 1
            blocks.append(block)
        }
        func setWaiting() { waiting.forEach(picture); waiting = [] }
        for line in lines {
            while let f = pendingFigures.first, (f.page, f.y) < (line.page, line.y) {
                pendingFigures.removeFirst()
                if let c = current, c.kind == .paragraph, let p = previous, !endsSentence(p.text) {
                    waiting.append(f)
                } else {
                    close()
                    setWaiting()
                    picture(f)
                    previous = nil
                }
            }
            let text = line.text.trimmingCharacters(in: .whitespaces)
            let heading = isHeading(line, body: body)
            var startsNew = current == nil
            if let p = previous, let c = current {
                let wasHeading = c.kind == .heading
                if heading != wasHeading { startsNew = true }
                else if heading { startsNew = line.page != p.page || line.y - p.y > line.size * 2 || level(line) != (c.level ?? 1) }
                else if column(line) == column(p) {
                    let gap = line.y - p.y
                    let indented = line.x - (left[column(line)] ?? 0) > body * 0.9
                    let shortBefore = p.width < (measure[column(p)] ?? 0) * 0.8 && endsSentence(p.text)
                    startsNew = gap > lineGap * 1.6 || gap < 0 || indented || shortBefore
                } else {
                    // A paragraph carries over the page or column break unless it had ended.
                    startsNew = endsSentence(p.text) && (p.width < (measure[column(p)] ?? 0) * 0.8 || line.x - (left[column(line)] ?? 0) > body * 0.9)
                }
            }
            if startsNew {
                close()
                setWaiting()
                var block = BookBlock(kind: heading ? .heading : .paragraph)
                block.level = heading ? level(line) : nil
                block.sourcePage = line.page + 1
                current = block
            }
            append(text, style: line, to: &current!)
            previous = line
        }
        close()
        setWaiting()
        pendingFigures.forEach(picture)

        // Each page's footnotes follow the paragraph that was running on that page.
        if !footnotes.isEmpty {
            var placed: [BookBlock] = []
            var pending = footnotes.keys.sorted()
            func flush(before page: Int?) {
                while let next = pending.first, page.map({ next + 1 < $0 }) ?? true {
                    pending.removeFirst()
                    var note = BookBlock(kind: .paragraph)
                    note.note = true
                    note.sourcePage = next + 1
                    for l in footnotes[next] ?? [] {
                        let text = l.text.trimmingCharacters(in: .whitespaces)
                        // Each note starts with its number or mark.
                        if !note.text.isEmpty, let first = text.first, first.isNumber || "*†‡§".contains(first) {
                            placed.append(note)
                            note = BookBlock(kind: .paragraph)
                            note.note = true
                            note.sourcePage = next + 1
                        }
                        append(text, style: l, to: &note)
                    }
                    if !note.text.trimmingCharacters(in: .whitespaces).isEmpty { placed.append(note) }
                }
            }
            for block in blocks {
                flush(before: block.sourcePage)
                placed.append(block)
            }
            flush(before: nil)
            blocks = placed
        }

        // Chapters at the highest heading level that marks several; otherwise every 25 pages. A
        // book whose title is its only largest heading has its chapters one level down (E16).
        let headed = blocks.indices.filter { blocks[$0].kind == .heading }
        let levels = (1...3).map { level in headed.filter { (blocks[$0].level ?? 1) == level } }
        let tops = levels.first { $0.count >= 3 } ?? levels.first { $0.count >= 2 } ?? []
        var chapters: [BookChapter] = []
        if tops.count >= 2 {
            if tops[0] > 0 { chapters.append(BookChapter(title: title, blocks: Array(blocks[..<tops[0]]))) }
            for (i, start) in tops.enumerated() {
                let end = i + 1 < tops.count ? tops[i + 1] : blocks.count
                let heading = blocks[start].text.filter { $0 != pictureMark }.trimmingCharacters(in: .whitespaces)
                chapters.append(BookChapter(title: String((heading.isEmpty ? title : heading).prefix(200)), blocks: Array(blocks[start..<end])))
            }
        } else {
            var chunk: [BookBlock] = []
            var firstPage = blocks.first?.sourcePage ?? 1
            for block in blocks {
                if let page = block.sourcePage, page - firstPage >= 25, !chunk.isEmpty {
                    chapters.append(BookChapter(title: "Pages \(firstPage)–\(page - 1)", blocks: chunk))
                    chunk = []; firstPage = page
                }
                chunk.append(block)
            }
            if !chunk.isEmpty {
                let last = chunk.last?.sourcePage ?? firstPage
                chapters.append(BookChapter(title: chapters.isEmpty ? title : "Pages \(firstPage)–\(last)", blocks: chunk))
            }
        }
        return chapters
    }

    static func isHeading(_ l: PDFTextLine, body: Double) -> Bool {
        let text = l.text.trimmingCharacters(in: .whitespaces)
        guard text.count <= 120, text.contains(where: \.isLetter) else { return false }
        return sizedHeading(l, body: body) || isChapterLabel(text)
    }

    /// A heading by its size or weight alone.
    static func sizedHeading(_ l: PDFTextLine, body: Double) -> Bool {
        let text = l.text.trimmingCharacters(in: .whitespaces)
        guard text.count <= 120, text.contains(where: \.isLetter) else { return false }
        return l.size >= body * 1.18 || (l.bold && l.size >= body * 1.05)
    }

    /// "Chapter 3", "CHAPTER THREE", "Part II", "Book One", "Liber 7": a line that opens a chapter.
    static func isChapterLabel(_ raw: String) -> Bool {
        let words = raw.trimmingCharacters(in: .whitespaces).lowercased().split(separator: " ")
        guard (2...4).contains(words.count), raw.count <= 40, ["chapter", "part", "book", "liber"].contains(String(words[0])) else { return false }
        let number = String(words[1]).trimmingCharacters(in: CharacterSet(charactersIn: ".:"))
        let spelled = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
                       "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "the", "first",
                       "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "last"]
        return (!number.isEmpty && number.allSatisfy(\.isNumber)) || (!number.isEmpty && number.allSatisfy { "ivxlc".contains($0) })
            || spelled.contains(number)
    }

    static func isPageNumber(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if !t.isEmpty, t.count <= 6, t.allSatisfy(\.isNumber) { return true }
        if !t.isEmpty, t.count <= 7, t.allSatisfy({ "ivxlc".contains($0) }) { return true }
        return t.hasPrefix("page ") && t.dropFirst(5).allSatisfy { $0.isNumber || $0 == " " || $0 == "o" || $0 == "f" }
    }

    static func endsSentence(_ text: String) -> Bool {
        guard let last = text.trimmingCharacters(in: .whitespaces).last else { return true }
        return ".?!:;\"”’)]…".contains(last)
    }

    private static func append(_ text: String, style: PDFTextLine, to block: inout BookBlock) {
        var addition = text
        var joined = block.text
        if !joined.isEmpty {
            // A word split at the line's end: "reflow-" + "able" is "reflowable".
            let chars = Array(joined)
            // The hyphen may be a plain one, a soft hyphen or the Unicode hyphen.
            if chars.count >= 2, let end = chars.last, ["-", "\u{00AD}", "\u{2010}"].contains(end), chars[chars.count - 2].isLetter,
               addition.first?.isLowercase == true {
                removeLastCharacter(&block)
                joined.removeLast()
            } else if !joined.hasSuffix(" ") && !joined.hasSuffix("\u{2014}") {
                addition = " " + addition
            }
        }
        let italic: Bool? = style.italic ? true : nil
        let bold: Bool? = style.bold && block.kind != .heading ? true : nil
        // The line's pictures stand in its U+FFFC characters, one run each.
        var pieces: [BookRun] = []
        var names = style.images[...]
        var buffer = ""
        for character in addition {
            guard character == pictureMark else { buffer.append(character); continue }
            guard let name = names.popFirst() else { continue }
            if !buffer.isEmpty { pieces.append(BookRun(text: buffer, italic: italic, bold: bold)); buffer = "" }
            pieces.append(BookRun(text: String(pictureMark), image: name))
        }
        if !buffer.isEmpty { pieces.append(BookRun(text: buffer, italic: italic, bold: bold)) }
        for run in pieces {
            if var last = block.runs.last, last.joins(run) {
                last.text += run.text
                block.runs[block.runs.count - 1] = last
            } else {
                block.runs.append(run)
            }
        }
    }

    /// Sets a small picture into a line, between the words nearest where it stands.
    static func insertPicture(_ f: PDFFigure, into line: inout PDFTextLine) {
        guard [f.x, f.width, line.x, line.width].allSatisfy({ $0.isFinite }), line.width > 0 else { return }
        var characters = Array(line.text)
        let middle = f.x + f.width / 2
        var at: Int
        if middle <= line.x { at = 0 } else if middle >= line.x + line.width { at = characters.count } else {
            let fraction = (middle - line.x) / max(1, line.width)
            guard fraction.isFinite else { return }
            at = Int((Double(characters.count) * min(1, max(0, fraction))).rounded())
            at = min(characters.count, max(0, at))
            // The nearest gap between words, if one is close.
            var best: Int?
            for i in 0...characters.count {
                var gap = i == 0 || i == characters.count
                if !gap && characters[i - 1] == " " { gap = true }
                if !gap && characters[i] == " " { gap = true }
                guard gap else { continue }
                let distance: Int = abs(i - at)
                if distance <= 6, best.map({ distance < abs($0 - at) }) ?? true { best = i }
            }
            if let best { at = best }
        }
        let before = characters[..<at].filter { $0 == pictureMark }.count
        var mark = [pictureMark]
        if at > 0, characters[at - 1] != " " { mark.insert(" ", at: 0) }
        if at < characters.count, characters[at] != " " { mark.append(" ") }
        characters.insert(contentsOf: mark, at: at)
        line.text = String(characters)
        line.images.insert(f.name, at: min(before, line.images.count))
    }

    private static func removeLastCharacter(_ block: inout BookBlock) {
        while let last = block.runs.last {
            if last.text.isEmpty { block.runs.removeLast(); continue }
            block.runs[block.runs.count - 1].text.removeLast()
            if block.runs[block.runs.count - 1].text.isEmpty { block.runs.removeLast() }
            return
        }
    }
}

/// A place where the search text was found (E8).
struct BookSearchHit: Equatable, Identifiable {
    var start: BookPosition
    var end: BookPosition
    var chapterTitle: String
    var before: String
    var match: String
    var after: String
    var id: String { "\(start.chapter).\(start.block).\(start.offset)" }
}

/// Search inside every book from the Library (E10): a few passages from each book that has
/// the words, books with the most first.
struct LibraryBookResult: Equatable, Identifiable {
    var bookID: UUID
    var title: String
    var hits: [BookSearchHit]
    var total: Int
    var id: UUID { bookID }
}

extension BookSearch {
    static func library(_ books: [ReflowBook], for query: String, perBook: Int = 3, maxBooks: Int = 20) -> [LibraryBookResult] {
        var out: [LibraryBookResult] = []
        for book in books {
            let hits = BookSearch.hits(in: book, for: query, limit: 200)
            guard !hits.isEmpty else { continue }
            out.append(LibraryBookResult(bookID: book.id, title: book.title, hits: Array(hits.prefix(perBook)), total: hits.count))
        }
        out.sort { $0.total != $1.total ? $0.total > $1.total : $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return Array(out.prefix(maxBooks))
    }
}

/// Search inside a book, ignoring case and accents (E8).
enum BookSearch {
    static let maxHits = 500
    static let context = 48

    static func hits(in book: ReflowBook, for raw: String, limit: Int = maxHits) -> [BookSearchHit] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2, limit > 0 else { return [] }
        var hits: [BookSearchHit] = []
        for (c, chapter) in book.chapters.enumerated() {
            for (b, block) in chapter.blocks.enumerated() {
                let text = block.text
                guard !text.isEmpty else { continue }
                var from = text.startIndex
                while from < text.endIndex,
                      let found = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: from..<text.endIndex) {
                    let start = text.distance(from: text.startIndex, to: found.lowerBound)
                    let end = text.distance(from: text.startIndex, to: found.upperBound)
                    let lead = text.index(found.lowerBound, offsetBy: -context, limitedBy: text.startIndex) ?? text.startIndex
                    let tail = text.index(found.upperBound, offsetBy: context, limitedBy: text.endIndex) ?? text.endIndex
                    hits.append(BookSearchHit(
                        start: BookPosition(chapter: c, block: b, offset: start),
                        end: BookPosition(chapter: c, block: b, offset: end),
                        chapterTitle: chapter.title,
                        before: (lead > text.startIndex ? "…" : "") + String(text[lead..<found.lowerBound]),
                        match: String(text[found]),
                        after: String(text[found.upperBound..<tail]) + (tail < text.endIndex ? "…" : "")))
                    if hits.count >= limit { return hits }
                    from = found.upperBound > found.lowerBound ? found.upperBound : text.index(after: found.lowerBound)
                }
            }
        }
        return hits
    }
}

/// A PDF notebook read as a reflowed book (E8). Its PDF pages, in order, are the book's
/// source pages: written pages added between them are left out.
enum NotebookBook {
    static func pdfPages(_ document: DomainDocument) -> [UUID] {
        document.pages.filter { $0.pdfBackground != nil }.map(\.id)
    }

    /// The book's source page (from 1) for a notebook page, when it is a PDF page.
    static func sourcePage(of pageID: UUID, in document: DomainDocument) -> Int? {
        pdfPages(document).firstIndex(of: pageID).map { $0 + 1 }
    }

    /// The notebook page showing a source page of the book.
    static func page(forSourcePage number: Int, in document: DomainDocument) -> UUID? {
        let pages = pdfPages(document)
        return pages.indices.contains(number - 1) ? pages[number - 1] : nil
    }
}
