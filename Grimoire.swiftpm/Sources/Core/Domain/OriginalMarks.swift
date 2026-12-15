import Foundation

/// A stretch of one original PDF page's text, in UTF-16 units of that page's string.
struct PDFTextSpan: Equatable {
    var page: Int
    var location: Int
    var length: Int
}

/// Finds a reflowed excerpt again in the original page text (E8), so highlights made in the
/// reflowed view can be drawn on the original pages. Line breaks, hyphens at line ends,
/// punctuation, case and accents are ignored: only letters and digits are compared.
enum PDFTextMatch {
    /// The letters and digits of a text, folded, each with the UTF-16 range it came from.
    private static func significant(_ text: String) -> [(scalar: Unicode.Scalar, start: Int, end: Int)] {
        var out: [(scalar: Unicode.Scalar, start: Int, end: Int)] = []
        var offset = 0
        for character in text {
            let width = String(character).utf16.count
            let folded = String(character).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            for scalar in folded.unicodeScalars where CharacterSet.alphanumerics.contains(scalar) {
                out.append((scalar: scalar, start: offset, end: offset + width))
            }
            offset += width
        }
        return out
    }

    /// Where the excerpt is in the given pages, read as one run of text. Returns one span per page
    /// it covers, or nothing when it is not found.
    static func spans(of excerpt: String, in pages: [(page: Int, text: String)]) -> [PDFTextSpan] {
        let needle = significant(excerpt).map(\.scalar)
        guard needle.count >= 2 else { return [] }
        var hay: [(scalar: Unicode.Scalar, page: Int, start: Int, end: Int)] = []
        for (page, text) in pages {
            for item in significant(text) { hay.append((scalar: item.scalar, page: page, start: item.start, end: item.end)) }
        }
        guard hay.count >= needle.count else { return [] }
        let first = needle[0]
        var found: Int?
        outer: for i in 0...(hay.count - needle.count) where hay[i].scalar == first {
            for j in 1..<needle.count where hay[i + j].scalar != needle[j] { continue outer }
            found = i
            break
        }
        guard let start = found else { return [] }
        var spans: [PDFTextSpan] = []
        for item in hay[start..<(start + needle.count)] {
            if let last = spans.last, last.page == item.page {
                spans[spans.count - 1].length = max(last.length, item.end - last.location)
            } else {
                spans.append(PDFTextSpan(page: item.page, location: item.start, length: item.end - item.start))
            }
        }
        return spans
    }
}
