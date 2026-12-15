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

extension PDFTextMatch {
    /// The letters and digits of a text, folded, each with the range of Characters it came from.
    static func letters(_ text: String) -> [(scalar: Unicode.Scalar, start: Int, end: Int)] {
        var out: [(scalar: Unicode.Scalar, start: Int, end: Int)] = []
        var offset = 0
        for character in text {
            let folded = String(character).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            for scalar in folded.unicodeScalars where CharacterSet.alphanumerics.contains(scalar) {
                out.append((scalar: scalar, start: offset, end: offset + 1))
            }
            offset += 1
        }
        return out
    }
}

extension ReflowBook {
    /// Where text chosen on a page of the original PDF is in the reflowed text (E10), so a mark
    /// made on the Original shows in both layouts. Blocks from the pages either side are tried
    /// first, then a wider stretch. Nil when the text cannot be found.
    func range(of excerpt: String, onSourcePage page: Int) -> (start: BookPosition, end: BookPosition)? {
        let needle = PDFTextMatch.letters(excerpt).map(\.scalar)
        guard needle.count >= 2 else { return nil }
        // Each block's page: its own, or the last one given before it.
        var blocks: [(position: BookPosition, page: Int, text: String)] = []
        var current = 0
        for (c, chapter) in chapters.enumerated() {
            for (b, block) in chapter.blocks.enumerated() {
                if let own = block.sourcePage { current = own }
                blocks.append((BookPosition(chapter: c, block: b, offset: 0), current, block.text))
            }
        }
        for spread in [1, 4] {
            let near = blocks.filter { abs($0.page - page) <= spread }
            var hay: [(scalar: Unicode.Scalar, position: BookPosition, end: Int)] = []
            for block in near {
                for item in PDFTextMatch.letters(block.text) {
                    var position = block.position
                    position.offset = item.start
                    hay.append((item.scalar, position, item.end))
                }
            }
            guard hay.count >= needle.count else { continue }
            outer: for i in 0...(hay.count - needle.count) where hay[i].scalar == needle[0] {
                for j in 1..<needle.count where hay[i + j].scalar != needle[j] { continue outer }
                var end = hay[i + needle.count - 1].position
                end.offset = hay[i + needle.count - 1].end
                return (hay[i].position, end)
            }
        }
        return nil
    }
}
