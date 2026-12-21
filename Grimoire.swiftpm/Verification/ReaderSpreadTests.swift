import Foundation

func readerSpreadTest() {
    var type = BookTypography()
    func shape(_ width: Double, _ height: Double) -> ReaderSpread {
        ReaderSpread(width: width, height: height, typography: type)
    }
    precondition(shape(1180, 820).columns == 2 && shape(1180, 820).pageWidth == 590)
    precondition(shape(820, 1180).columns == 1 && shape(820, 640).columns == 1)
    type.columns = 1
    precondition(shape(1180, 820).columns == 1)
    type.columns = 2
    precondition(shape(820, 640).columns == 2 && shape(820, 1180).columns == 1)
    precondition(shape(680, 430).columns == 1)
    type.size = 48
    precondition(shape(1180, 820).columns == 1)
    type.margin = 160
    precondition(shape(320, 500).side == 12)
    print("PASS: reader spreads follow pane orientation, text size and available line width")

    let blocks = [2, 3].map {
        BookBlock(kind: .paragraph, runs: [BookRun(text: "🌊 coastal birds")], sourcePage: $0)
    }
    let pdf = ReflowBook(title: "Field guide", source: .pdf, chapters: [BookChapter(title: "Sea", blocks: blocks)])
    let saved = BookPosition(chapter: 0, block: 1, offset: 2)
    precondition(pdf.readingPosition(onPDFPage: 3, keeping: saved) == saved)
    precondition(pdf.readingPosition(onPDFPage: 2, keeping: saved) == BookPosition(chapter: 0, block: 0, offset: 0))
    precondition(pdf.range(of: "coastal", onSourcePage: 3)?.start == saved)
    let spans = PDFTextMatch.spans(of: "coastal", in: [(page: 3, text: "🌊 coastal birds")])
    precondition(spans == [PDFTextSpan(page: 3, location: 3, length: 7)])
    print("PASS: PDF selections prefer their source page and distinguish UTF-16 spans from text offsets")

    var epub = pdf
    epub.source = .epub
    epub.chapters[0].blocks[1].sourcePage = nil
    let end = BookPosition(chapter: 0, block: 1, offset: 9)
    let link = BookLocator.link(book: epub.id, loc: BookLocator.encode(start: saved, end: end))
    precondition(epub.readingPosition(onPDFPage: 3, keeping: saved) == nil)
    precondition(link.start == saved && epub.excerpt(from: link.start, to: link.end) == "coastal")
    let right = BookAnnotation(style: .highlight, colorHex: BookMarkColors.quote, start: saved, end: end,
                               excerpt: "coastal", created: Date())
    var left = right
    left.id = UUID()
    left.start.block = 0
    left.end.block = 0
    let quotes = [(left, NSRange(location: 3, length: 7)), (right, NSRange(location: 20, length: 7))]
    precondition(ReaderSpread.visibleQuote(in: NSRange(location: 0, length: 30), at: saved, quotes: quotes) == right)
    precondition(ReaderSpread.visibleQuote(in: NSRange(location: 0, length: 15), at: saved, quotes: quotes) == left)
    print("PASS: EPUB quote links retain character offsets independently of PDF page numbers")
}
