import Foundation

// Forgiving search (KAN-113): accents and case ignored for English and Portuguese, small typos
// tolerated, "exact phrases" in quotes and -words left out. Offline and deterministic: the same
// query finds the same things on every device.

enum SearchFold {
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// Lower case without accents: "Coração" and "coracao" fold the same.
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: posix)
    }

    static func isWordCharacter(_ c: Character) -> Bool { c.isLetter || c.isNumber }

    /// Folded words in reading order. Apostrophes and hyphens split words, so "d'água" gives
    /// "d" and "agua", and "rose-mary" gives "rose" and "mary".
    static func words(_ text: String) -> [String] {
        wordRanges(in: text).map(\.word)
    }

    /// Each folded word with where it sits in the original text, for marking matches in a snippet.
    static func wordRanges(in text: String) -> [(word: String, range: Range<String.Index>)] {
        var out: [(String, Range<String.Index>)] = []
        var start: String.Index? = nil
        var i = text.startIndex
        while i < text.endIndex {
            if isWordCharacter(text[i]) {
                if start == nil { start = i }
            } else if let s = start {
                out.append((fold(String(text[s..<i])), s..<i)); start = nil
            }
            i = text.index(after: i)
        }
        if let s = start { out.append((fold(String(text[s..<text.endIndex])), s..<text.endIndex)) }
        return out
    }
}

/// A search typed in the box: plain words (all must match, typos allowed), "exact phrases"
/// (these words in this order) and -excluded words or -"excluded phrases".
struct SearchQuery: Equatable {
    var terms: [String] = []
    var phrases: [[String]] = []
    var excluded: [[String]] = []

    init(_ raw: String) {
        var chars = Array(raw)
        // An unclosed quote reads to the end, as if it were closed there.
        if chars.filter({ $0 == "\"" || $0 == "“" || $0 == "”" }).count % 2 == 1 { chars.append("\"") }
        func isQuote(_ c: Character) -> Bool { c == "\"" || c == "“" || c == "”" }
        var i = 0
        while i < chars.count {
            if chars[i].isWhitespace { i += 1; continue }
            var negative = false
            if chars[i] == "-" || chars[i] == "−" {
                if i + 1 < chars.count, !chars[i + 1].isWhitespace { negative = true; i += 1 } else { i += 1; continue }
            }
            if i < chars.count, isQuote(chars[i]) {
                var j = i + 1
                while j < chars.count, !isQuote(chars[j]) { j += 1 }
                let words = SearchFold.words(String(chars[(i + 1)..<min(j, chars.count)]))
                if !words.isEmpty {
                    if negative { excluded.append(words) }
                    else if words.count == 1 { terms.append(words[0]) }
                    else { phrases.append(words) }
                }
                i = j + 1
                continue
            }
            var j = i
            while j < chars.count, !chars[j].isWhitespace, !isQuote(chars[j]) { j += 1 }
            let words = SearchFold.words(String(chars[i..<j]))
            if negative { if !words.isEmpty { excluded.append(words) } }
            else { terms += words }
            i = j
        }
    }

    /// Nothing to look for: only exclusions, or only spaces and punctuation.
    var isEmpty: Bool { terms.isEmpty && phrases.isEmpty }

    /// Every folded word the results should mark.
    var markedWords: [String] { terms + phrases.flatMap { $0 } }
}

/// How well one query word matches one word of the text. Higher is better.
enum WordMatch: Int, Comparable {
    case none = 0, fuzzy, infix, prefix, exact
    static func < (a: WordMatch, b: WordMatch) -> Bool { a.rawValue < b.rawValue }
}

enum SearchText {
    /// Typos allowed for a word of this length: none up to 3 letters, one up to 7, then two.
    static func allowedEdits(_ length: Int) -> Int { length <= 3 ? 0 : length <= 7 ? 1 : 2 }

    /// Both words folded. A prefix counts from 2 letters, a match inside a word from 3, and
    /// typos only as `allowedEdits` allows.
    static func match(_ term: String, _ word: String) -> WordMatch {
        if term == word { return .exact }
        if term.count >= 2, word.hasPrefix(term) { return .prefix }
        if term.count >= 3, word.contains(term) { return .infix }
        let limit = allowedEdits(term.count)
        guard limit > 0, abs(term.count - word.count) <= limit else { return .none }
        return distance(Array(term.unicodeScalars), Array(word.unicodeScalars), limit: limit) != nil ? .fuzzy : .none
    }

    /// Edit distance with swapped neighbours counted once (optimal string alignment), or nil
    /// when it is more than `limit`. Stops early once every path is over the limit.
    static func distance(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar], limit: Int) -> Int? {
        if abs(a.count - b.count) > limit { return nil }
        if a.isEmpty { return b.count <= limit ? b.count : nil }
        if b.isEmpty { return a.count <= limit ? a.count : nil }
        var before = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            var best = current[0]
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { value = min(value, before[j - 2] + 1) }
                current[j] = value
                best = min(best, value)
            }
            if best > limit { return nil }
            (before, previous, current) = (previous, current, before)
        }
        return previous[b.count] <= limit ? previous[b.count] : nil
    }

    /// Whether the folded words hold the phrase as consecutive words. The last word may be the
    /// start of a longer word, so "rose oil" while typing still finds "rose oils".
    static func contains(phrase: [String], in words: [String]) -> Bool {
        guard !phrase.isEmpty, words.count >= phrase.count else { return false }
        outer: for start in 0...(words.count - phrase.count) {
            for (k, p) in phrase.enumerated() {
                let w = words[start + k]
                if k == phrase.count - 1 ? !(w == p || (p.count >= 2 && w.hasPrefix(p))) : w != p { continue outer }
            }
            return true
        }
        return false
    }

    /// Where in the original text the query's words match, for marking them in a snippet.
    static func matchRanges(in text: String, query: SearchQuery) -> [Range<String.Index>] {
        let wanted = query.markedWords
        guard !wanted.isEmpty else { return [] }
        return SearchFold.wordRanges(in: text).filter { item in
            wanted.contains { SearchText.match($0, item.word) != .none }
        }.map(\.range)
    }

    /// About `radius` characters either side of the first match, on one line, with ellipses
    /// where cut. The start of the text when nothing matches.
    static func snippet(_ text: String, query: SearchQuery, radius: Int = 60) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        let first = matchRanges(in: flat, query: query).first
        let anchor = first?.lowerBound ?? flat.startIndex
        let start = flat.index(anchor, offsetBy: -radius / 2, limitedBy: flat.startIndex) ?? flat.startIndex
        let end = flat.index(start, offsetBy: radius * 2, limitedBy: flat.endIndex) ?? flat.endIndex
        let body = flat[start..<end].split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return (start > flat.startIndex ? "…" : "") + body + (end < flat.endIndex ? "…" : "")
    }
}
