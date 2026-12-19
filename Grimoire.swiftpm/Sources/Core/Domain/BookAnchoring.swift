import Foundation

/// One chapter's text as a single run of characters, its blocks joined by line breaks as
/// `ReflowBook.excerpt` joins them, so a passage across paragraphs is one stretch to search.
struct ChapterText {
    let chars: [Character]
    /// Where each block starts in `chars`.
    let starts: [Int]

    init(_ chapter: BookChapter) {
        var chars: [Character] = []
        var starts: [Int] = []
        for (i, block) in chapter.blocks.enumerated() {
            if i > 0 { chars.append("\n") }
            starts.append(chars.count)
            chars.append(contentsOf: Array(block.text))
        }
        self.chars = chars
        self.starts = starts
    }

    func blockLength(_ b: Int) -> Int {
        (b + 1 < starts.count ? starts[b + 1] - 1 : chars.count) - starts[b]
    }

    /// The place in `chars` of a position in this chapter; nil when its block is not here.
    func flat(_ p: BookPosition) -> Int? {
        guard starts.indices.contains(p.block) else { return nil }
        return starts[p.block] + min(max(0, p.offset), blockLength(p.block))
    }

    /// The position of a place in `chars`. A line break between blocks counts as the end of
    /// the block before it.
    func position(_ flat: Int, chapter: Int) -> BookPosition {
        guard !starts.isEmpty else { return BookPosition(chapter: chapter, block: 0, offset: 0) }
        var lo = 0, hi = starts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if starts[mid] <= flat { lo = mid } else { hi = mid - 1 }
        }
        return BookPosition(chapter: chapter, block: lo, offset: max(0, min(flat - starts[lo], blockLength(lo))))
    }

    func text(_ from: Int, _ to: Int) -> String {
        let a = max(0, min(from, chars.count)), b = max(a, min(to, chars.count))
        return String(chars[a..<b])
    }
}

/// Finds marks again after a book's text changed, after Hypothesis's fuzzy anchoring: the
/// stored position if its words are still there, then the exact words (the surrounding text
/// choosing between several), then the words between their surroundings with small changes,
/// then the words alone with fewer changes allowed. A mark found nowhere is orphaned, never
/// attached to lookalike text.
enum BookAnchoring {
    static let contextLength = 32
    /// How alike the words must be when found between their surroundings, and when found alone.
    static let contextSimilarity = 0.85
    static let quoteSimilarity = 0.9
    /// The most the found words' length may differ from the marked words', as a fraction.
    static let lengthChange = 0.2
    /// Fuzzy matches less alike than this are offered for review, not attached (KAN-81): between
    /// the surroundings, and for the words alone, where nothing else confirms the place.
    static let confidentWithContext = 0.9
    static let confidentAlone = 0.95

    /// What looking for a mark found.
    enum Found: Equatable {
        case at(start: BookPosition, end: BookPosition, fuzzy: Bool)
        case review(start: BookPosition, end: BookPosition, reason: BookAnnotation.Unanchored)
        case none
    }

    struct Outcome {
        var kept: [BookAnnotation] = []
        var orphans: [BookAnnotation] = []
        /// How many of the kept marks were found with small changes to their words.
        var fuzzy = 0
        /// How many were confirmed by the cheap check: their words still at their position.
        var byPosition = 0
    }

    /// Chapter texts made once and reused for every mark.
    final class Texts {
        let book: ReflowBook
        private var made: [Int: ChapterText] = [:]
        init(_ book: ReflowBook) { self.book = book }
        func chapter(_ c: Int) -> ChapterText? {
            guard book.chapters.indices.contains(c) else { return nil }
            if let text = made[c] { return text }
            let text = ChapterText(book.chapters[c])
            made[c] = text
            return text
        }
    }

    // MARK: Context

    /// The words just before and after a passage, within its chapter.
    static func context(start: BookPosition, end: BookPosition, in texts: Texts) -> (prefix: String, suffix: String)? {
        guard start.chapter == end.chapter, let text = texts.chapter(start.chapter),
              let a = text.flat(start), let b = text.flat(end), a <= b else { return nil }
        return (text.text(a - contextLength, a), text.text(b, b + contextLength))
    }

    static func context(start: BookPosition, end: BookPosition, in book: ReflowBook) -> (prefix: String, suffix: String)? {
        context(start: start, end: end, in: Texts(book))
    }

    /// Marks with their surrounding words filled in where missing, from a book whose text at
    /// each mark still reads as it was marked. Marks made before context was kept get it here.
    static func withContext(_ marks: [BookAnnotation], in book: ReflowBook) -> [BookAnnotation] {
        let texts = Texts(book)
        return marks.map { mark in
            guard mark.prefix == nil || mark.suffix == nil, matchesPosition(mark, in: texts),
                  let found = context(start: mark.start, end: mark.end, in: texts) else { return mark }
            var filled = mark
            filled.prefix = found.prefix
            filled.suffix = found.suffix
            return filled
        }
    }

    // MARK: Re-anchoring

    /// Finds every mark in `book`. `old` is the book the marks were made in, to fill in the
    /// surroundings of older marks before the text changes under them.
    static func reanchor(_ marks: [BookAnnotation], from old: ReflowBook? = nil, in book: ReflowBook) -> Outcome {
        let prepared = old.map { withContext(marks, in: $0) } ?? marks
        let texts = Texts(book)
        var outcome = Outcome()
        for mark in prepared {
            if matchesPosition(mark, in: texts) {
                var kept = mark
                if kept.anchor == .orphaned { kept.anchor = nil }
                kept.unanchored = nil; kept.suggestedStart = nil; kept.suggestedEnd = nil
                outcome.byPosition += 1
                outcome.kept.append(kept)
                continue
            }
            let start: BookPosition, end: BookPosition, fuzzy: Bool
            switch find(mark, in: texts) {
            case let .at(s, e, f): (start, end, fuzzy) = (s, e, f)
            case let .review(s, e, reason):
                outcome.orphans.append(orphaned(mark, reason, suggestion: (s, e)))
                continue
            case .none:
                outcome.orphans.append(orphaned(mark, .noMatch, suggestion: nil))
                continue
            }
            var moved = mark
            moved.start = start
            moved.end = end
            moved.anchor = fuzzy ? .fuzzy : (mark.anchor == .fuzzy ? .fuzzy : nil)
            moved.unanchored = nil; moved.suggestedStart = nil; moved.suggestedEnd = nil
            if fuzzy {
                moved.excerpt = String(book.excerpt(from: start, to: end).prefix(2000))
                outcome.fuzzy += 1
            }
            if let context = context(start: start, end: end, in: texts) {
                moved.prefix = context.prefix
                moved.suffix = context.suffix
            }
            outcome.kept.append(moved)
        }
        return outcome
    }

    private static func orphaned(_ mark: BookAnnotation, _ reason: BookAnnotation.Unanchored,
                                 suggestion: (BookPosition, BookPosition)?) -> BookAnnotation {
        var orphan = mark
        orphan.anchor = .orphaned
        orphan.unanchored = reason
        orphan.suggestedStart = suggestion?.0
        orphan.suggestedEnd = suggestion?.1
        return orphan
    }

    /// Attaches an unanchored mark to a passage the reader chose: its words, place and
    /// surroundings become the chosen passage's; its style, color and note are kept.
    static func reattach(_ orphan: BookAnnotation, start: BookPosition, end: BookPosition, in book: ReflowBook) -> BookAnnotation? {
        guard start < end, book.clamped(start) == start, book.clamped(end) == end else { return nil }
        var mark = orphan
        mark.start = start
        mark.end = end
        mark.excerpt = String(book.excerpt(from: start, to: end).prefix(2000))
        mark.anchor = nil
        mark.unanchored = nil; mark.suggestedStart = nil; mark.suggestedEnd = nil
        let found = context(start: start, end: end, in: book)
        mark.prefix = found?.prefix
        mark.suffix = found?.suffix
        mark.modified = Date()
        return mark
    }

    /// Where a mark's words are in the book, and whether they were found with changes; nil when
    /// they were not found with confidence.
    static func locate(_ mark: BookAnnotation, in texts: Texts) -> (start: BookPosition, end: BookPosition, fuzzy: Bool)? {
        if case let .at(start, end, fuzzy) = find(mark, in: texts) { return (start, end, fuzzy) }
        return nil
    }

    /// Hypothesis's chain: the position, the exact words, the words between their surroundings,
    /// the words alone. Weak or ambiguous results come back for review instead of attached.
    static func find(_ mark: BookAnnotation, in texts: Texts) -> Found {
        let book = texts.book
        guard !book.chapters.isEmpty, !mark.excerpt.isEmpty else { return .none }
        let home = min(max(0, mark.start.chapter), book.chapters.count - 1)
        // 1. The position, if the words there are still the marked words.
        if matchesPosition(mark, in: texts) { return .at(start: mark.start, end: mark.end, fuzzy: false) }
        // 2. The exact words, nearest chapters first; the surroundings choose among several.
        let near = [home, home - 1, home + 1, home - 2, home + 2].filter { book.chapters.indices.contains($0) }
        var order = near
        for c in book.chapters.indices where !near.contains(c) { order.append(c) }
        let needles = [Array(mark.excerpt), Array(cleaned(mark.excerpt))].reduce(into: [[Character]]()) { list, n in
            if !n.isEmpty && !list.contains(n) { list.append(n) }
        }
        for c in order {
            guard let text = texts.chapter(c) else { continue }
            for needle in needles {
                let hits = occurrences(of: needle, in: text.chars, from: 0, to: text.chars.count, limit: 200)
                guard !hits.isEmpty else { continue }
                let expected = c == mark.start.chapter ? text.flat(mark.start) : nil
                let scored = hits.map { ($0, score($0, $0 + needle.count, mark: mark, text: text, expected: expected)) }
                    .sorted { $0.1 > $1.1 }
                let best = scored[0].0
                let start = text.position(best, chapter: c), end = text.position(best + needle.count, chapter: c)
                // Several equal places and nothing to tell them apart: let the reader choose.
                if scored.count > 1 && scored[0].1 - scored[1].1 < 1e-9 {
                    return .review(start: start, end: end, reason: .ambiguous)
                }
                return .at(start: start, end: end, fuzzy: false)
            }
        }
        // 3. Between the surrounding words, with small changes.
        let needle = Array(mark.excerpt)
        for c in near {
            guard let text = texts.chapter(c),
                  let found = betweenContext(needle, mark: mark, in: text, expected: c == mark.start.chapter ? text.flat(mark.start) : nil)
            else { continue }
            let start = text.position(found.start, chapter: c), end = text.position(found.end, chapter: c)
            if found.similarity < confidentWithContext { return .review(start: start, end: end, reason: .needsReview) }
            return .at(start: start, end: end, fuzzy: true)
        }
        // 4. The words alone, with fewer changes allowed.
        for c in near {
            guard let text = texts.chapter(c),
                  let found = alone(needle, in: text, expected: c == mark.start.chapter ? text.flat(mark.start) : nil)
            else { continue }
            let start = text.position(found.start, chapter: c), end = text.position(found.end, chapter: c)
            if found.similarity < confidentAlone { return .review(start: start, end: end, reason: .needsReview) }
            return .at(start: start, end: end, fuzzy: true)
        }
        return .none
    }

    /// Whether the words at a mark's position are the marked words. A long mark keeps only its
    /// first 2,000 characters, so those are compared.
    static func matchesPosition(_ mark: BookAnnotation, in texts: Texts) -> Bool {
        guard mark.start.chapter == mark.end.chapter, let text = texts.chapter(mark.start.chapter),
              text.starts.indices.contains(mark.start.block), text.starts.indices.contains(mark.end.block),
              mark.start.offset <= text.blockLength(mark.start.block), mark.end.offset <= text.blockLength(mark.end.block),
              let a = text.flat(mark.start), let b = text.flat(mark.end), a < b else {
            // Across chapters: compare the book's excerpt directly.
            return mark.start.chapter != mark.end.chapter && mark.start < mark.end
                && texts.book.clamped(mark.start) == mark.start && texts.book.clamped(mark.end) == mark.end
                && texts.book.excerpt(from: mark.start, to: mark.end).hasPrefix(mark.excerpt)
        }
        let here = text.text(a, b)
        return here == mark.excerpt || (mark.excerpt.count >= 2000 && here.hasPrefix(mark.excerpt))
    }

    // MARK: Matching

    /// Bullets that older imports set in the text of a list item.
    static func cleaned(_ excerpt: String) -> String {
        excerpt.components(separatedBy: "\n").map { line in
            for bullet in ["• ", "◦ ", "▪ "] where line.hasPrefix(bullet) { return String(line.dropFirst(bullet.count)) }
            return line
        }.joined(separator: "\n")
    }

    static func occurrences(of needle: [Character], in chars: [Character], from lo: Int, to hi: Int, limit: Int) -> [Int] {
        let lo = max(0, lo), hi = min(chars.count, hi)
        guard !needle.isEmpty, hi - lo >= needle.count else { return [] }
        var found: [Int] = []
        let first = needle[0]
        var i = lo
        while i <= hi - needle.count {
            if chars[i] == first {
                var j = 1
                while j < needle.count && chars[i + j] == needle[j] { j += 1 }
                if j == needle.count {
                    found.append(i)
                    if found.count >= limit { break }
                }
            }
            i += 1
        }
        return found
    }

    /// How well a stretch's surroundings match the mark's, with nearness to where it was as a
    /// small tie-breaker.
    private static func score(_ a: Int, _ b: Int, mark: BookAnnotation, text: ChapterText, expected: Int?) -> Double {
        var s = 0.0
        if let prefix = mark.prefix, !prefix.isEmpty {
            s += Double(commonSuffix(Array(prefix), Array(text.text(a - prefix.count, a)))) / Double(prefix.count)
        }
        if let suffix = mark.suffix, !suffix.isEmpty {
            s += Double(commonPrefix(Array(suffix), Array(text.text(b, b + suffix.count)))) / Double(suffix.count)
        }
        if let expected { s += 0.5 / (1 + Double(abs(a - expected)) / 100) }
        return s
    }

    private static func commonPrefix(_ a: [Character], _ b: [Character]) -> Int {
        var n = 0
        while n < a.count && n < b.count && a[n] == b[n] { n += 1 }
        return n
    }

    private static func commonSuffix(_ a: [Character], _ b: [Character]) -> Int {
        var n = 0
        while n < a.count && n < b.count && a[a.count - 1 - n] == b[b.count - 1 - n] { n += 1 }
        return n
    }

    /// Accepts a found stretch when it is alike enough and about as long.
    private static func accept(_ needle: [Character], _ found: (start: Int, end: Int, distance: Int), threshold: Double) -> Bool {
        let length = found.end - found.start
        guard length > 0, Double(abs(length - needle.count)) <= lengthChange * Double(needle.count) else { return false }
        return 1 - Double(found.distance) / Double(max(length, needle.count)) >= threshold
    }

    private static func betweenContext(_ needle: [Character], mark: BookAnnotation, in text: ChapterText,
                                       expected: Int?) -> (start: Int, end: Int, similarity: Double)? {
        let prefix = Array(mark.prefix ?? ""), suffix = Array(mark.suffix ?? "")
        let slack = max(4, Int(Double(needle.count) * lengthChange) + 2)
        var candidates: [(start: Int, end: Int, distance: Int)] = []
        if prefix.count >= 8 {
            for p in occurrences(of: prefix, in: text.chars, from: 0, to: text.chars.count, limit: 20) {
                let start = p + prefix.count
                var end = start + needle.count
                if suffix.count >= 8,
                   let s = occurrences(of: suffix, in: text.chars, from: start, to: start + needle.count + slack + suffix.count, limit: 1).first {
                    end = s
                }
                guard end > start, end <= text.chars.count else { continue }
                let found = (start: start, end: end, distance: distance(needle, Array(text.chars[start..<end])))
                if accept(needle, found, threshold: contextSimilarity) { candidates.append(found) }
            }
        }
        if candidates.isEmpty && suffix.count >= 8 {
            for s in occurrences(of: suffix, in: text.chars, from: 0, to: text.chars.count, limit: 20) {
                let lo = max(0, s - needle.count - slack)
                guard let found = bestSubstring(needle, in: text.chars, from: lo, to: s), found.end == s || s - found.end <= 2
                else { continue }
                if accept(needle, found, threshold: contextSimilarity) { candidates.append(found) }
            }
        }
        return pick(candidates, expected: expected, needle: needle.count)
    }

    private static func alone(_ needle: [Character], in text: ChapterText, expected: Int?) -> (start: Int, end: Int, similarity: Double)? {
        guard needle.count >= 8 else { return nil }
        let slack = max(4, Int(Double(needle.count) * lengthChange) + 2)
        // Seeds: stretches of the words that may have survived unchanged.
        var seeds = BookReanchor.pieces(of: String(needle)).map { (Array($0.0), $0.1) }
        let parts = min(4, max(1, needle.count / 12))
        let size = needle.count / parts
        for k in 0..<parts { seeds.append((Array(needle[(k * size)..<min(needle.count, (k + 1) * size)]), k * size)) }
        var tried = Set<Int>()
        var candidates: [(start: Int, end: Int, distance: Int)] = []
        for (seed, at) in seeds where seed.count >= 8 {
            for o in occurrences(of: seed, in: text.chars, from: 0, to: text.chars.count, limit: 10) {
                let guess = o - at
                guard tried.insert(guess).inserted, tried.count <= 40 else { continue }
                guard let found = bestSubstring(needle, in: text.chars, from: max(0, guess - slack),
                                                to: min(text.chars.count, guess + needle.count + slack)) else { continue }
                if accept(needle, found, threshold: quoteSimilarity) { candidates.append(found) }
            }
        }
        return pick(candidates, expected: expected, needle: needle.count)
    }

    private static func pick(_ candidates: [(start: Int, end: Int, distance: Int)], expected: Int?, needle: Int) -> (start: Int, end: Int, similarity: Double)? {
        let best = candidates.min { a, b in
            if a.distance != b.distance { return a.distance < b.distance }
            guard let expected else { return a.start < b.start }
            return abs(a.start - expected) < abs(b.start - expected)
        }
        return best.map { ($0.start, $0.end, 1 - Double($0.distance) / Double(max($0.end - $0.start, needle))) }
    }

    /// Edit distance between two runs of characters.
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        var cur = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            cur[0] = i
            for j in 1...b.count {
                cur[j] = min(prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1), prev[j] + 1, cur[j - 1] + 1)
            }
            swap(&prev, &cur)
        }
        return prev[b.count]
    }

    /// The stretch of `chars[lo..<hi]` closest to `needle`, by edit distance, where it may start
    /// and end anywhere in the range.
    static func bestSubstring(_ needle: [Character], in chars: [Character], from lo: Int, to hi: Int) -> (start: Int, end: Int, distance: Int)? {
        let m = needle.count
        guard m > 0, lo < hi, lo >= 0, hi <= chars.count else { return nil }
        // d[i]: distance of needle[0..<i] to the best stretch ending here; s[i]: where it starts.
        var d = Array(0...m), s = [Int](repeating: lo, count: m + 1)
        var nd = d, ns = s
        var best = (start: lo, end: lo, distance: m)
        for j in lo..<hi {
            nd[0] = 0
            ns[0] = j + 1
            for i in 1...m {
                var v = d[i - 1] + (needle[i - 1] == chars[j] ? 0 : 1), from = s[i - 1]
                if d[i] + 1 < v { v = d[i] + 1; from = s[i] }
                if nd[i - 1] + 1 < v { v = nd[i - 1] + 1; from = ns[i - 1] }
                nd[i] = v
                ns[i] = from
            }
            if nd[m] < best.distance { best = (ns[m], j + 1, nd[m]) }
            swap(&d, &nd)
            swap(&s, &ns)
        }
        return best.end > best.start ? best : nil
    }
}
