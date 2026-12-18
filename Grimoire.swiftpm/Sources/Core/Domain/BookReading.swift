import Foundation

// The reading experience (E13): where you are in a book and how long is left, the way back after
// a jump, contents with sections, bookmarks, picking a book up again, and typesetting helpers.

// MARK: - Places in the whole book

extension BookProgress {
    /// Characters before a place, counted through the whole book.
    func characters(at p: BookPosition, in book: ReflowBook) -> Int {
        guard book.chapters.indices.contains(p.chapter), chapterStarts.indices.contains(p.chapter) else {
            return p.chapter >= book.chapters.count ? total : 0
        }
        let blocks = book.chapters[p.chapter].blocks
        var n = chapterStarts[p.chapter]
        for b in 0..<max(0, min(p.block, blocks.count)) { n += max(1, blocks[b].text.count) }
        if blocks.indices.contains(p.block) { n += min(max(0, p.offset), blocks[p.block].text.count) }
        return min(total, n)
    }

    func chapterLength(_ chapter: Int) -> Int {
        guard chapterStarts.indices.contains(chapter) else { return 0 }
        let end = chapter + 1 < chapterStarts.count ? chapterStarts[chapter + 1] : total
        return max(0, end - chapterStarts[chapter])
    }

    /// The place a fraction of the way through the book, for the scrubber.
    func position(atFraction fraction: Double, in book: ReflowBook) -> BookPosition {
        guard total > 0, !book.chapters.isEmpty else { return BookPosition(chapter: 0, block: 0, offset: 0) }
        let wanted = Int((min(1, max(0, fraction)) * Double(total)).rounded(.down))
        var chapter = 0
        for (i, start) in chapterStarts.enumerated() where start <= wanted && chapterLength(i) > 0 { chapter = i }
        let blocks = book.chapters[chapter].blocks
        var n = chapterStarts[chapter]
        for (b, block) in blocks.enumerated() {
            let length = max(1, block.text.count)
            if n + length > wanted { return BookPosition(chapter: chapter, block: b, offset: min(block.text.count, max(0, wanted - n))) }
            n += length
        }
        let last = max(0, blocks.count - 1)
        return BookPosition(chapter: chapter, block: last, offset: blocks.isEmpty ? 0 : blocks[last].text.count)
    }

    /// How much of a chapter lies before the furthest place reached, 0 to 1.
    func chapterRead(_ chapter: Int, furthest: BookPosition?, in book: ReflowBook) -> Double {
        guard let furthest else { return 0 }
        if furthest.chapter > chapter { return 1 }
        guard furthest.chapter == chapter else { return 0 }
        let length = chapterLength(chapter)
        guard length > 0 else { return 1 }
        return min(1, max(0, Double(characters(at: furthest, in: book) - chapterStarts[chapter]) / Double(length)))
    }
}

// MARK: - Reading pace

/// A reading speed learned from turning and scrolling, for the time left.
struct ReadingPace: Equatable {
    /// Characters a minute; about 200 words.
    static let typical = 1000.0
    var charactersPerMinute: Double?

    var speed: Double { charactersPerMinute ?? Self.typical }

    /// Learns from moving forward `characters` in `seconds`. Pauses, jumps, skimming and going
    /// back are left out, and each reading counts for a fifth, so the pace settles gently.
    mutating func record(characters: Int, seconds: Double) {
        guard characters > 0, seconds >= 4, seconds <= 600 else { return }
        let rate = Double(characters) / (seconds / 60)
        guard rate >= 150, rate <= 5000 else { return }
        charactersPerMinute = charactersPerMinute.map { $0 * 0.8 + rate * 0.2 } ?? rate
    }

    func minutes(for characters: Int) -> Double { Double(max(0, characters)) / speed }

    /// "Under a minute", "12 min", "3 h 5 min".
    static func label(minutes: Double) -> String {
        let total = Int(minutes.rounded())
        if total < 1 { return "Under a minute" }
        if total < 60 { return "\(total) min" }
        let hours = total / 60, rest = total % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

// MARK: - Back to where you were

/// Places left by jumping (contents, search, links, notes, the scrubber, bookmarks), newest last.
struct BookTrail: Equatable {
    static let maxPlaces = 20
    private(set) var places: [BookPosition] = []

    var last: BookPosition? { places.last }

    /// Remembers `from` before going to `destination`; nearby moves are not worth a way back.
    mutating func leave(_ from: BookPosition, for destination: BookPosition) {
        guard from.chapter != destination.chapter || abs(from.block - destination.block) > 2 else { return }
        if places.last == from { return }
        places.append(from)
        if places.count > Self.maxPlaces { places.removeFirst(places.count - Self.maxPlaces) }
    }

    mutating func back() -> BookPosition? { places.popLast() }
    mutating func clear() { places = [] }
}

// MARK: - Contents

struct BookContentsEntry: Equatable, Identifiable {
    var position: BookPosition
    var title: String
    /// 1 for chapters, 2 and 3 for sections inside them.
    var level: Int
    var id: String { "\(position.chapter)-\(position.block)" }
}

enum BookContents {
    static let maxSectionsPerChapter = 60

    /// Chapters, with the headings inside each as sections.
    static func entries(_ book: ReflowBook) -> [BookContentsEntry] {
        var out: [BookContentsEntry] = []
        for (c, chapter) in book.chapters.enumerated() {
            out.append(BookContentsEntry(position: BookPosition(chapter: c, block: 0, offset: 0), title: chapter.title, level: 1))
            let headings = chapter.blocks.indices.filter { chapter.blocks[$0].kind == .heading }
            // The chapter's own title heading is the chapter entry.
            let titleBlock = headings.first { chapter.blocks[$0].text.trimmingCharacters(in: .whitespacesAndNewlines) == chapter.title }
            var added = 0
            for b in headings where b != titleBlock && added < maxSectionsPerChapter {
                let text = chapter.blocks[b].text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { continue }
                out.append(BookContentsEntry(position: BookPosition(chapter: c, block: b, offset: 0), title: String(text.prefix(200)),
                                             level: min(3, max(2, chapter.blocks[b].level ?? 2))))
                added += 1
            }
        }
        return out
    }

    /// The entry the reader is in: the last one at or before the place.
    static func current(_ entries: [BookContentsEntry], at p: BookPosition) -> Int? {
        entries.lastIndex { $0.position <= p }
    }
}

// MARK: - Bookmarks

struct BookBookmark: Codable, Equatable, Identifiable {
    var id = UUID()
    var position: BookPosition
    var excerpt: String
    var created: Date
}

enum BookBookmarks {
    static let maxCount = 500

    /// A bookmark on the paragraph the place is in.
    static func at(_ p: BookPosition, in marks: [BookBookmark]) -> BookBookmark? {
        marks.first { $0.position.chapter == p.chapter && $0.position.block == p.block }
    }

    /// Removes the bookmark on that paragraph, or adds one, keeping reading order.
    static func toggled(_ marks: [BookBookmark], at p: BookPosition, excerpt: String, now: Date = Date()) -> [BookBookmark] {
        if let found = at(p, in: marks) { return marks.filter { $0.id != found.id } }
        guard marks.count < maxCount else { return marks }
        return (marks + [BookBookmark(position: p, excerpt: String(excerpt.prefix(200)), created: now)]).sorted { $0.position < $1.position }
    }
}

// MARK: - Picking up again

extension ReflowBook {
    /// A few words from a place on, for bookmarks and the way back.
    func snippet(at p: BookPosition, length: Int = 80) -> String {
        guard let p = clamped(p) else { return "" }
        var text = String(chapters[p.chapter].blocks[p.block].text.dropFirst(p.offset))
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = chapters[p.chapter].blocks[p.block].text }
        text = text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ").trimmingCharacters(in: .whitespaces)
        guard text.count > length else { return text }
        let cut = text.prefix(length)
        return (cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)) + "…"
    }

    /// The sentence at a place, to show where the reader stopped (E13). Pictures and empty
    /// paragraphs are passed over, back to the nearest text.
    func sentence(at p: BookPosition, maxLength: Int = 260) -> String? {
        guard var p = clamped(p) else { return nil }
        while chapters[p.chapter].blocks[p.block].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || chapters[p.chapter].blocks[p.block].kind == .image {
            if p.block > 0 { p = BookPosition(chapter: p.chapter, block: p.block - 1, offset: Int.max / 2) }
            else if p.chapter > 0 { p = BookPosition(chapter: p.chapter - 1, block: max(0, chapters[p.chapter - 1].blocks.count - 1), offset: Int.max / 2) }
            else { return nil }
            guard let next = clamped(p) else { return nil }
            p = next
        }
        let text = Array(chapters[p.chapter].blocks[p.block].text)
        let at = min(p.offset, max(0, text.count - 1))
        func ends(_ i: Int) -> Bool { ".!?".contains(text[i]) && (i + 1 >= text.count || text[i + 1] == " " || text[i + 1] == "\n" || "”’\")".contains(text[i + 1])) }
        var start = 0
        var i = at - 1
        while i >= 0 {
            if text[i] == "\n" || ends(i) { start = i + 1; break }
            i -= 1
        }
        var end = text.count
        var j = at
        while j < text.count {
            if text[j] == "\n" { end = j; break }
            if ends(j) { end = j + 1; while end < text.count, "”’\")".contains(text[end]) { end += 1 }; break }
            j += 1
        }
        let sentence = String(text[start..<max(start, end)]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return nil }
        guard sentence.count > maxLength else { return sentence }
        return String(sentence.prefix(maxLength)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

// MARK: - Refreshing a book from its file

/// Brings marks, bookmarks and the reading place onto a new import of the same book, by finding
/// their text again near where they were (E13). A list item's old "• " is looked past.
enum BookReanchor {
    private static func find(_ line: String, in book: ReflowBook, near chapter: Int) -> BookPosition? {
        let needle = line.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return nil }
        if let exact = findExact(needle, in: book, near: chapter) { return exact }
        // Read again, the text can differ in a few places: a symbol that was missing or unreadable
        // is now a small picture, and spacing around it can change (E16). Look for the longest
        // plain stretch of the words instead, and step back to where the excerpt began.
        for (piece, at) in pieces(of: needle) {
            guard let found = findExact(piece, in: book, near: chapter) else { continue }
            return BookPosition(chapter: found.chapter, block: found.block, offset: max(0, found.offset - at))
        }
        return nil
    }

    /// Whether a character is one a newer reading may show differently: a picture, a stand-in
    /// for an unreadable character, or a private font symbol.
    static func unsettled(_ c: Character) -> Bool {
        for scalar in c.unicodeScalars {
            let v = scalar.value
            if v == 0xFFFC || v == 0xFFFD { return true }
            if v >= 0xE000 && v <= 0xF8FF { return true }
            if v >= 0xF0000 { return true }
        }
        return false
    }

    /// Stretches of the excerpt to look for when the whole of it is not found, earliest first,
    /// each with where it starts in the excerpt. Short stretches would match the wrong place.
    static func pieces(of needle: String) -> [(String, Int)] {
        let chars = Array(needle)
        var found: [(String, Int)] = []
        var start = 0
        var i = 0
        while i <= chars.count {
            let ends = i == chars.count || unsettled(chars[i])
            if ends {
                let piece = String(chars[start..<i])
                let trimmed = piece.trimmingCharacters(in: .whitespaces)
                if trimmed.count >= 12 && trimmed.count < chars.count {
                    let lead = piece.count - piece.drop(while: { $0 == " " }).count
                    found.append((trimmed, start + lead))
                }
                start = i + 1
            }
            i += 1
        }
        // The first and the last half of the words, for a symbol that was dropped before.
        let words = needle.split(separator: " ", omittingEmptySubsequences: false)
        if words.count >= 6 {
            let half = words.count / 2
            let first = words[0..<half].joined(separator: " ")
            let last = words[half...].joined(separator: " ")
            if first.count >= 12 { found.append((first, 0)) }
            if last.count >= 12 { found.append((last, chars.count - last.count)) }
        }
        // Earlier stretches first: the fewer changed characters lie before a stretch, the
        // closer its step back lands to where the excerpt began.
        return found
    }

    private static func findExact(_ needle: String, in book: ReflowBook, near chapter: Int) -> BookPosition? {
        let order = [chapter, chapter - 1, chapter + 1, chapter - 2, chapter + 2] + Array(book.chapters.indices)
        var seen = Set<Int>()
        for c in order where book.chapters.indices.contains(c) && seen.insert(c).inserted {
            for (b, block) in book.chapters[c].blocks.enumerated() {
                let text = block.text
                if let range = text.range(of: needle) {
                    return BookPosition(chapter: c, block: b, offset: text.distance(from: text.startIndex, to: range.lowerBound))
                }
            }
        }
        return nil
    }

    private static func cleaned(_ line: String) -> String {
        for bullet in ["• ", "◦ ", "▪ "] where line.hasPrefix(bullet) { return String(line.dropFirst(bullet.count)) }
        return line
    }

    /// Where an excerpt lies in the new book, starting near `chapter`.
    static func range(of excerpt: String, near chapter: Int, in book: ReflowBook) -> (start: BookPosition, end: BookPosition)? {
        let lines = excerpt.components(separatedBy: "\n").map(cleaned)
        guard let first = lines.first, let start = find(first, in: book, near: chapter) else { return nil }
        if lines.count == 1 {
            return (start, BookPosition(chapter: start.chapter, block: start.block, offset: start.offset + first.trimmingCharacters(in: .whitespaces).count))
        }
        let blocks = book.chapters[start.chapter].blocks
        let lastBlock = min(blocks.count - 1, start.block + lines.count - 1)
        let lastLine = lines[lines.count - 1]
        let lastText = blocks[lastBlock].text
        let endOffset = lastText.range(of: lastLine).map { lastText.distance(from: lastText.startIndex, to: $0.upperBound) } ?? lastText.count
        return (start, BookPosition(chapter: start.chapter, block: lastBlock, offset: endOffset))
    }

    static func annotations(_ marks: [BookAnnotation], in book: ReflowBook) -> (kept: [BookAnnotation], lost: Int) {
        var kept: [BookAnnotation] = []
        for mark in marks {
            guard let found = range(of: mark.excerpt, near: mark.start.chapter, in: book) else { continue }
            var moved = mark
            moved.start = found.start
            moved.end = found.end
            kept.append(moved)
        }
        return (kept, marks.count - kept.count)
    }

    static func bookmarks(_ marks: [BookBookmark], in book: ReflowBook) -> [BookBookmark] {
        marks.compactMap { mark in
            let probe = String(mark.excerpt.replacingOccurrences(of: "…", with: "").prefix(40))
            if let found = find(probe, in: book, near: mark.position.chapter) { var moved = mark; moved.position = found; return moved }
            return book.clamped(mark.position).map { var moved = mark; moved.position = $0; return moved }
        }
    }

    /// The reading place, found by the words at it in the old book.
    static func place(_ p: BookPosition, from old: ReflowBook, to new: ReflowBook) -> BookPosition {
        let probe = String(old.snippet(at: p, length: 60).replacingOccurrences(of: "…", with: "").prefix(40))
        if let found = find(cleaned(probe), in: new, near: p.chapter) { return found }
        return new.clamped(p) ?? BookPosition(chapter: 0, block: 0, offset: 0)
    }
}

// MARK: - Typesetting

enum BookTypesetting {
    /// Curly quotes, apostrophes and a spaced hyphen as an en dash. One character becomes one
    /// character of the same length, so places in the text stay where they are.
    static func curled(_ text: String, after previous: Character?) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        var before = previous
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            let opens = before == nil || before!.isWhitespace || "([{“‘—–-/".contains(before!)
            switch c {
            case "\"": out.append(opens ? "“" : "”")
            case "'": out.append(opens ? "‘" : "’")
            case "-" where before == " " && i + 1 < chars.count && chars[i + 1] == " ": out.append("–")
            default: out.append(c)
            }
            before = c
        }
        return out
    }

    /// Side margin that keeps lines to `characters` at this text size, never below `margin`.
    static func margin(width: Double, size: Double, characters: Double?, margin: Double) -> Double {
        guard let characters, width > 0 else { return margin }
        // A character is about half the type size wide in book faces.
        let measure = characters * size * 0.5
        return max(margin, (width - measure) / 2)
    }
}

/// Local layout preferences only. A passage, note text and zoom are never part of the key.
struct ReadingSplit: Codable, Equatable {
    let book: UUID
    let notebook: UUID
    var width: Double
    var height: Double
    var below: Bool

    var zoom: Double? = nil
    var viewport: StoredPassage? = nil
    var fittedPage: UUID? = nil

    enum Layout: String, CaseIterable {
        case read = "Read", study = "Study", write = "Write"
        var notesShare: Double {
            switch self {
            case .read: return 0.35
            case .study: return 0.60
            case .write: return 0.80
            }
        }
    }

    mutating func apply(_ layout: Layout) {
        width = layout.notesShare
        height = min(Self.heights.upperBound, layout.notesShare)
    }

    static let widths = 0.25...0.8
    static let heights = 0.3...0.75

    private static func entries(_ data: Data) -> [Self] {
        guard !data.isEmpty else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }

    func restored(from data: Data) -> Self {
        Self.entries(data).first { $0.book == book && $0.notebook == notebook } ?? self
    }

    func saving(to data: Data) -> Data {
        var entries = Self.entries(data)
        entries.removeAll { $0.book == book && $0.notebook == notebook }
        entries.insert(self, at: 0)
        return (try? JSONEncoder().encode(Array(entries.prefix(64)))) ?? data
    }
}

/// The pin's anchor is a fraction of the free space, so a corner stays put on rotation.
struct PassagePanelLayout: Equatable {
    var anchor = CGPoint(x: 1, y: 0)
    var preferred = CGSize(width: 380, height: 192)

    func frame(in area: CGSize, folded: Bool) -> CGRect {
        guard area.width.isFinite, area.height.isFinite, area.width > 0, area.height > 0 else { return .zero }
        let margin = min(8, max(0, (area.width - 220) / 2), max(0, (area.height - 44) / 2))
        let width = min(area.width - margin * 2, folded ? 220 : max(280, preferred.width))
        let height = min(area.height - margin * 2, folded ? 44 : max(140, preferred.height))
        return CGRect(x: margin + max(0, area.width - 2 * margin - width) * min(1, max(0, anchor.x)),
                      y: margin + max(0, area.height - 2 * margin - height) * min(1, max(0, anchor.y)),
                      width: width, height: height)
    }

    func moved(by delta: CGSize, in area: CGSize, folded: Bool) -> Self {
        let current = frame(in: area, folded: folded)
        guard !current.isEmpty, delta.width.isFinite, delta.height.isFinite else { return self }
        var start = self
        start.anchor = .zero
        let origin = start.frame(in: area, folded: folded).origin
        let horizontal = area.width - current.width - 2 * origin.x
        let vertical = area.height - current.height - 2 * origin.y
        var result = self
        if horizontal > 0 { result.anchor.x = min(1, max(0, anchor.x + delta.width / horizontal)) }
        if vertical > 0 { result.anchor.y = min(1, max(0, anchor.y + delta.height / vertical)) }
        return result
    }

    func resized(by delta: CGSize, in area: CGSize) -> Self {
        let current = frame(in: area, folded: false)
        guard !current.isEmpty, delta.width.isFinite, delta.height.isFinite else { return self }
        var result = self
        result.preferred = CGSize(width: min(area.width, max(280, current.width + delta.width)),
                                  height: min(area.height, max(140, current.height + delta.height)))
        let next = result.frame(in: area, folded: false)
        return result.moved(by: CGSize(width: current.minX - next.minX, height: current.minY - next.minY),
                            in: area, folded: false)
    }
}

extension BookLink {
    /// Match anchors directly, without decoding or sorting the text of unrelated notes.
    /// Two pages are enough to disqualify automatic following.
    func notePageIDs(in pages: [DomainPage], limit: Int = .max) -> [UUID] {
        guard limit > 0 else { return [] }
        func matches(_ layers: [DomainLayer]) -> Bool {
            for layer in layers {
                if layer.kind == .text, let source = layer.bookLink, source.bookID == bookID,
                   source.start < end && start < source.end { return true }
                if !layer.children.isEmpty && matches(layer.children) { return true }
            }
            return false
        }
        var ids: [UUID] = []
        for page in pages where matches(page.layers) {
            ids.append(page.id)
            if ids.count == limit { break }
        }
        return ids
    }
}

extension BookState {
    enum QuoteStatus { case available, existing, full, invalid }

    func quoteStatus(_ link: BookLink, in book: ReflowBook) -> QuoteStatus {
        guard link.bookID == book.id, link.start < link.end,
              book.clamped(link.start) == link.start, book.clamped(link.end) == link.end else { return .invalid }
        if annotations.contains(where: {
            $0.colorHex == BookMarkColors.quote && $0.start == link.start && $0.end == link.end
        }) { return .existing }
        return annotations.count < Self.maxAnnotations ? .available : .full
    }
}

extension DomainPage {
    /// Only user-authored text visible through its entire group hierarchy can receive a link.
    func linkableNotes(for link: BookLink) -> [DomainLayer] {
        var targets: [DomainLayer] = []
        func visit(_ siblings: [DomainLayer]) {
            for layer in siblings.reversed() where layer.visible && layer.opacity > 0 {
                if layer.kind == .text, layer.indexText != true, layer.bookLink != link,
                   layer.bookLink == nil || layer.bookLink?.bookID == link.bookID {
                    targets.append(layer)
                }
                if !layer.children.isEmpty { visit(layer.children) }
            }
        }
        visit(layers)
        return targets
    }
}
