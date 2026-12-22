import Foundation

/// Use the reader pane's dimensions, including when a notebook shares the screen.
struct ReaderSpread {
    let columns: Int
    let pageWidth: Double
    let side: Double

    init(width: Double, height: Double, typography t: BookTypography) {
        let half = width / 2
        let gutter = BookTypesetting.margin(width: half, size: t.size, characters: t.lineLength,
                                            margin: min(t.margin, 72))
        // BookTypesetting estimates half an em per character. Leave room for about
        // 32 characters plus TextKit's five points of padding at either end.
        let fits = half - 2 * gutter - 10 >= max(260, t.size * 16)
        // Whole points, so a pane that settles on a fraction does not change its columns.
        let across = width.rounded(), down = height.rounded()
        let requested = t.columns == 2 || (t.columns == nil && across >= 900)
        let spread = requested && across > down && height > 0 && fits
        columns = spread ? 2 : 1
        pageWidth = spread ? half : width
        side = spread ? gutter : Self.singleMargin(width: width, typography: t)
    }

    /// Notes following a spread should stay with a citation on the second page.
    static func visibleQuote(in range: NSRange, at position: BookPosition,
                             quotes: [(mark: BookAnnotation, range: NSRange)]) -> BookAnnotation? {
        var first: BookAnnotation?
        for quote in quotes where NSIntersectionRange(quote.range, range).length > 0 {
            if quote.mark.start == position { return quote.mark }
            if let first, first.start <= quote.mark.start { continue }
            first = quote.mark
        }
        return first
    }

    static func singleMargin(width: Double, typography t: BookTypography) -> Double {
        // Keep wide custom margins from consuming a narrow Split View pane.
        let minimumLine = min(max(0, width - 24), max(260, t.size * 16) + 10)
        let desired = BookTypesetting.margin(width: width, size: t.size, characters: t.lineLength, margin: t.margin)
        return min(desired, max(0, (width - minimumLine) / 2))
    }
}

extension ReflowBook {
    /// A round trip through the original PDF should retain the exact block and offset.
    /// Only a turn to another source page requires finding a new text anchor.
    func readingPosition(onPDFPage page: Int, keeping saved: BookPosition?) -> BookPosition? {
        guard source == .pdf, page > 0 else { return nil }
        if let saved, let position = clamped(saved), sourcePage(at: position) == page { return position }
        return position(forSourcePage: page)
    }
}
