import SwiftUI
import UIKit

// MARK: - Themes

enum BookTheme {
    typealias Colors = (background: UIColor, text: UIColor, secondary: UIColor)

    /// Links, note numbers and the selection.
    static let tint = UIColor(red: 0.44, green: 0.28, blue: 0.56, alpha: 1)
    /// The red of rubricated first letters and ornaments in the old-volume look (E16).
    static let rubric = UIColor(red: 0.55, green: 0.17, blue: 0.11, alpha: 1)

    /// The page itself: old paper has a faint grain, made here from a fixed seed.
    static func page(_ theme: BookTypography.Theme) -> UIColor {
        theme == .vellum ? grain : colors(theme).background
    }

    private static let grain: UIColor = {
        let base = colors(.vellum).background
        let side = 192
        var random = SeededRandom(seed: 1_601)
        func next(_ n: Int) -> CGFloat { CGFloat(random.next() % UInt64(n)) }
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            base.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            // Specks, darker and lighter than the page.
            for _ in 0..<3_200 {
                let dark = random.next() % 3 != 0
                let alpha = 0.015 + next(100) / 100 * 0.045
                (dark ? UIColor(red: 0.36, green: 0.25, blue: 0.12, alpha: alpha) : UIColor(white: 1, alpha: alpha)).setFill()
                context.fill(CGRect(x: next(side), y: next(side), width: 1 + next(2), height: 1))
            }
            // A few faint fibres.
            UIColor(red: 0.42, green: 0.3, blue: 0.16, alpha: 0.05).setStroke()
            for _ in 0..<26 {
                let path = UIBezierPath()
                let x = next(side), y = next(side)
                path.move(to: CGPoint(x: x, y: y))
                path.addQuadCurve(to: CGPoint(x: x + 6 + next(14), y: y + next(5) - 2), controlPoint: CGPoint(x: x + 5, y: y + next(4) - 2))
                path.lineWidth = 0.6
                path.stroke()
            }
        }
        return UIColor(patternImage: image)
    }()

    private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    static func colors(_ theme: BookTypography.Theme) -> Colors {
        guard theme != .system else {
            let light = colors(.paper), dark = colors(.night)
            return (dynamic(light: light.background, dark: dark.background), dynamic(light: light.text, dark: dark.text),
                    dynamic(light: light.secondary, dark: dark.secondary))
        }
        let hex = ReaderThemePalette.hex(theme, dark: false)
        return (rgb(hex.background), rgb(hex.text), rgb(hex.secondary))
    }

    /// A highlight soft enough to read through, lighter on a dark page.
    static func highlight(_ tint: UIColor, dark: Bool?) -> UIColor {
        switch dark {
        case true?: return tint.withAlphaComponent(0.35)
        case false?: return tint.withAlphaComponent(0.55)
        case nil: return dynamic(light: tint.withAlphaComponent(0.55), dark: tint.withAlphaComponent(0.35))
        }
    }

    static func indicator(_ theme: BookTypography.Theme) -> UIScrollView.IndicatorStyle {
        switch BookTypography(theme: theme).dark {
        case true?: return .white
        case false?: return .black
        case nil: return .default
        }
    }

    static func color(hex: String) -> UIColor {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return .systemYellow }
        return rgb(value)
    }
}

// MARK: - Links in the text

/// A tap inside the book: another place, a note shown in place, or a picture (E13).
enum BookReaderLink: Equatable {
    case go(BookPosition)
    case note(BookPosition)
    case picture(String)

    static let scheme = "grimoire-book"

    var url: URL? {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        switch self {
        case .go(let p):
            parts.host = "go"
            parts.path = "/\(p.chapter)/\(p.block)/\(p.offset)"
        case .note(let p):
            parts.host = "note"
            parts.path = "/\(p.chapter)/\(p.block)/\(p.offset)"
        case .picture(let name):
            parts.host = "picture"
            parts.path = "/" + name
        }
        return parts.url
    }

    init?(_ url: URL) {
        guard url.scheme == Self.scheme, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), let host = parts.host else { return nil }
        let pieces = parts.path.split(separator: "/").map(String.init)
        switch host {
        case "picture":
            guard let name = pieces.first, ReflowBookImages.validName(name) else { return nil }
            self = .picture(name)
        case "go", "note":
            let numbers = pieces.compactMap { Int($0) }
            guard numbers.count == 3 else { return nil }
            let p = BookPosition(chapter: numbers[0], block: numbers[1], offset: numbers[2])
            self = host == "go" ? .go(p) : .note(p)
        default:
            return nil
        }
    }
}

/// A picture in the text, with its file name so a tap can open it full screen.
final class BookPictureAttachment: NSTextAttachment {
    var name = ""
}

/// Finding what lies under a tap in a TextKit 1 text view.
enum BookTextHits {
    /// Whether a link or a picture is under the point (in the text view's own coordinates).
    static func isLink(at point: CGPoint, in view: UITextView) -> Bool {
        let manager = view.layoutManager
        let inner = CGPoint(x: point.x - view.textContainerInset.left, y: point.y - view.textContainerInset.top)
        guard manager.numberOfGlyphs > 0 else { return false }
        let glyph = manager.glyphIndex(for: inner, in: view.textContainer)
        guard glyph < manager.numberOfGlyphs else { return false }
        let rect = manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: view.textContainer)
        guard rect.insetBy(dx: -10, dy: -10).contains(inner) else { return false }
        let index = manager.characterIndexForGlyph(at: glyph)
        guard index < view.textStorage.length else { return false }
        return view.textStorage.attribute(.link, at: index, effectiveRange: nil) != nil
            || view.textStorage.attribute(.attachment, at: index, effectiveRange: nil) != nil
    }

    /// The book link a text item stands for, if any.
    static func link(_ item: UITextItem) -> BookReaderLink? {
        switch item.content {
        case .link(let url): return BookReaderLink(url)
        case .textAttachment(let attachment):
            guard let picture = attachment as? BookPictureAttachment, !picture.name.isEmpty else { return nil }
            return .picture(picture.name)
        default: return nil
        }
    }
}

// MARK: - Layout

/// One or more chapters laid out as attributed text, with each block's place so selections and
/// scrolling map back into the book. Scrolling holds the chapters either side, so reading runs
/// on from one chapter into the next (E13).
struct BookTextLayout {
    struct Piece {
        let chapter: Int
        let block: Int
        /// Where the block's line begins, before a list marker.
        let lead: Int
        /// UTF-16 start of the block's own text.
        let start: Int
        /// The text shown for the block (an image is one attachment character).
        let shown: String
    }

    /// The chapter the reader is in.
    let chapter: Int
    let string: NSAttributedString
    let pieces: [Piece]
    private let firstPiece: [Int: Int]
    // These UTF-16 ranges belong to this exact layout and are replaced with it on reflow.
    private(set) var markedRanges: [NSRange] = []
    private(set) var quotedRanges: [(mark: BookAnnotation, range: NSRange)] = []

    init(chapter: Int, string: NSAttributedString, pieces: [Piece]) {
        self.chapter = chapter
        self.string = string
        self.pieces = pieces
        var first: [Int: Int] = [:]
        for (i, piece) in pieces.enumerated() where first[piece.chapter] == nil { first[piece.chapter] = i }
        firstPiece = first
    }

    func contains(chapter c: Int) -> Bool { firstPiece[c] != nil }

    static func shownText(_ block: BookBlock) -> String {
        switch block.kind {
        case .image: return "\u{FFFC}"
        case .separator: return "⁂"
        default: return block.text
        }
    }

    private static func utf16(_ text: String, characters: Int) -> Int { text.prefix(max(0, characters)).utf16.count }
    private static func characters(_ text: String, utf16: Int) -> Int {
        var count = 0, units = 0
        for c in text {
            let width = c.utf16.count
            if units + width > utf16 { break }
            units += width; count += 1
        }
        return count
    }

    private func index(of p: BookPosition) -> Int? {
        guard let base = firstPiece[p.chapter], p.block >= 0 else { return nil }
        let i = base + p.block
        guard pieces.indices.contains(i), pieces[i].chapter == p.chapter, pieces[i].block == p.block else { return nil }
        return i
    }

    func location(of p: BookPosition) -> Int? {
        guard let i = index(of: p) else { return nil }
        let text = pieces[i].shown
        return pieces[i].start + Self.utf16(text, characters: min(max(0, p.offset), text.count))
    }

    func position(at location: Int) -> BookPosition {
        guard !pieces.isEmpty else { return BookPosition(chapter: chapter, block: 0, offset: 0) }
        var low = 0, high = pieces.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if pieces[mid].lead <= location { low = mid } else { high = mid - 1 }
        }
        let piece = pieces[low]
        let within = max(0, location - piece.start)
        return BookPosition(chapter: piece.chapter, block: piece.block,
                            offset: min(piece.shown.count, Self.characters(piece.shown, utf16: within)))
    }

    /// The range an annotation covers in this text, clipped to it.
    func range(from start: BookPosition, to end: BookPosition) -> NSRange? {
        guard let first = pieces.first, let last = pieces.last else { return nil }
        let lower = BookPosition(chapter: first.chapter, block: first.block, offset: 0)
        let upper = BookPosition(chapter: last.chapter, block: last.block, offset: last.shown.count)
        guard start < upper, end > lower else { return nil }
        let a = start <= lower ? first.lead : (location(of: start) ?? first.lead)
        let b = end >= upper ? last.start + last.shown.utf16.count : (location(of: end) ?? a)
        return b > a ? NSRange(location: a, length: b - a) : nil
    }

    private static func linkURL(_ run: BookRun) -> URL? {
        if let target = run.target { return (run.noteRef == true ? BookReaderLink.note(target) : .go(target)).url }
        guard let text = run.url, let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme) else { return nil }
        return url
    }

    /// A picture set in a line (E16): as tall as the type, a symbol drawn from a PDF page
    /// in the text's colour, and a see-through picture on white on a dark page.
    @MainActor static func inlinePicture(_ name: String, image: UIImage?, size: CGFloat, color: UIColor, style: NSParagraphStyle,
                                         family: String, dark: Bool?, width: CGFloat) -> NSAttributedString {
        let font = BookFonts.font(family, size: size)
        let attachment = BookPictureAttachment()
        if let picture = image, picture.size.width > 0, picture.size.height > 0 {
            var shown = picture
            let onDark = dark ?? (UITraitCollection.current.userInterfaceStyle == .dark)
            if name.hasPrefix("glyph") {
                shown = picture.withTintColor(color.resolvedColor(with: UITraitCollection.current), renderingMode: .alwaysOriginal)
            } else if onDark && name.hasSuffix(".png") {
                shown = UIGraphicsImageRenderer(size: picture.size, format: picture.imageRendererFormat).image { _ in
                    UIColor.white.setFill()
                    UIRectFill(CGRect(origin: .zero, size: picture.size))
                    picture.draw(at: .zero)
                }
            }
            attachment.image = shown
            var height = font.ascender - font.descender
            var across = picture.size.width * height / picture.size.height
            if across > width { height *= width / across; across = width }
            attachment.bounds = CGRect(x: 0, y: font.descender, width: across, height: height)
        }
        let piece = NSMutableAttributedString(attachment: attachment)
        piece.addAttributes([.paragraphStyle: style, .font: font, .foregroundColor: color], range: NSRange(location: 0, length: piece.length))
        return piece
    }

    @MainActor static func make(book: ReflowBook, chapters window: ClosedRange<Int>, center: Int, typography t: BookTypography,
                                annotations: [BookAnnotation], image: (String) -> UIImage?, width: CGFloat,
                                pageHeight: CGFloat? = nil) -> BookTextLayout {
        let colors = BookTheme.colors(t.theme)
        let size = CGFloat(t.size)
        let curly = t.curlyQuotes != false
        var hyphenation = Float(min(1, max(0, t.hyphenation ?? (t.justified ? 0.85 : 0.4))))
        let old = t.oldBook == true
        // About how many letters fit a line. A narrow column cannot be justified without wide
        // gaps between words, so it is set ragged; a fairly narrow one hyphenates more (E16).
        let perLine = width / max(1, size * 0.5)
        let justified = t.justified && perLine >= 45
        if t.justified && perLine < 62 { hyphenation = max(hyphenation, 0.95) }
        func face(_ font: UIFont) -> UIFont { old ? BookFonts.oldStyle(font) : font }
        // Red reads poorly on a dark page; there the ornaments take the quieter colour.
        let rubric = t.dark == true ? colors.secondary : BookTheme.rubric
        let out = NSMutableAttributedString()
        var pieces: [Piece] = []
        for c in window where book.chapters.indices.contains(c) {
            let blocks = book.chapters[c].blocks
            let initialBlock: Int? = t.largeInitial == true
                ? blocks.firstIndex(where: { $0.kind == .paragraph && $0.note != true && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                : nil
            var previousKind: BookBlock.Kind?
            for (b, block) in blocks.enumerated() {
                let style = NSMutableParagraphStyle()
                style.lineHeightMultiple = CGFloat(t.lineSpacing)
                style.paragraphSpacing = size * 0.55
                style.alignment = justified ? .justified : .natural
                style.hyphenationFactor = hyphenation
                var fontSize = size
                var color = colors.text
                var bold = false
                var italic = false
                var prefix = ""
                switch block.kind {
                case .heading:
                    fontSize = size * [1.55, 1.3, 1.12][max(0, min(2, (block.level ?? 1) - 1))]
                    bold = true
                    style.alignment = .natural
                    style.hyphenationFactor = 0
                    style.paragraphSpacingBefore = size * 1.1
                    style.paragraphSpacing = size * 0.7
                    style.lineHeightMultiple = 1.15
                case .quote:
                    style.firstLineHeadIndent = size * 1.4
                    style.headIndent = size * 1.4
                    style.tailIndent = -size * 1.0
                    italic = true
                    color = colors.secondary
                case .separator, .image:
                    style.alignment = .center
                    style.paragraphSpacingBefore = size * 0.5
                    color = colors.secondary
                case .paragraph:
                    // Book-style paragraphs: the first line indented and no space between,
                    // except after a heading, a break or a picture.
                    if t.indented == true {
                        style.paragraphSpacing = size * 0.12
                        if previousKind == .paragraph && b != initialBlock { style.firstLineHeadIndent = size * 1.5 }
                    }
                case .listItem:
                    let depth = CGFloat(max(1, block.level ?? 1) - 1)
                    let begin = size * 0.6 + depth * size * 1.6
                    let hang = begin + size * 1.7
                    style.firstLineHeadIndent = begin
                    style.headIndent = hang
                    style.tabStops = [NSTextTab(textAlignment: .natural, location: hang)]
                    style.defaultTabInterval = size
                    style.alignment = .natural
                    style.paragraphSpacing = size * 0.25
                    prefix = (block.marker ?? "•") + "\t"
                case .tableRow:
                    // Cells line up on even tab stops; a long cell wraps under its row.
                    let cells = max(1, block.text.components(separatedBy: "\t").count)
                    let column = max(40, width / CGFloat(cells))
                    style.tabStops = (1..<max(2, cells)).map { NSTextTab(textAlignment: .natural, location: CGFloat($0) * column) }
                    style.defaultTabInterval = column
                    style.alignment = .natural
                    style.hyphenationFactor = 0
                    style.paragraphSpacing = size * 0.3
                    fontSize = size * 0.9
                    bold = block.header == true
                }
                if block.note == true {
                    fontSize *= 0.86
                    color = colors.secondary
                }
                // A chapter that follows another in the same scroll starts well clear of it.
                if b == 0 && c != window.lowerBound && !old {
                    style.paragraphSpacingBefore = max(style.paragraphSpacingBefore, size * 4)
                }
                // An old volume opens each chapter lower on the page, under an ornament.
                if b == 0 && old {
                    let head = NSMutableParagraphStyle()
                    head.alignment = .center
                    head.paragraphSpacingBefore = c != window.lowerBound ? size * 6 : size * 2.5
                    head.paragraphSpacing = size * 1.4
                    out.append(NSAttributedString(string: "\u{2766}\n", attributes: [.font: BookFonts.font(t.family, size: size * 1.7),
                                                                                    .foregroundColor: rubric, .paragraphStyle: head]))
                    if block.kind == .heading { style.alignment = .center; style.paragraphSpacingBefore = 0 }
                }

                let lead = out.length
                if !prefix.isEmpty {
                    out.append(NSAttributedString(string: prefix, attributes: [.font: BookFonts.font(t.family, size: fontSize),
                                                                               .foregroundColor: colors.secondary, .paragraphStyle: style]))
                }
                let text = shownText(block)
                pieces.append(Piece(chapter: c, block: b, lead: lead, start: out.length, shown: text))

                if block.kind == .image {
                    let attachment = BookPictureAttachment()
                    if let name = block.image, let picture = image(name) {
                        attachment.image = picture
                        // A see-through picture from a PDF is line art for a white page.
                        if name.hasPrefix("pdf-"), name.hasSuffix(".png"), t.dark ?? (UITraitCollection.current.userInterfaceStyle == .dark) {
                            attachment.image = UIGraphicsImageRenderer(size: picture.size, format: picture.imageRendererFormat).image { _ in
                                UIColor.white.setFill()
                                UIRectFill(CGRect(origin: .zero, size: picture.size))
                                picture.draw(at: .zero)
                            }
                        }
                        attachment.name = name
                        // A picture too tall for an empty page stops TextKit paginating the chapter.
                        var limit = size * 28
                        if let pageHeight {
                            let spacing = style.paragraphSpacingBefore + style.paragraphSpacing + size
                            limit = min(limit, max(1, (pageHeight - spacing) / max(1, style.lineHeightMultiple)))
                        }
                        let scale = min(1, max(40, width) / max(1, picture.size.width), limit / max(1, picture.size.height))
                        attachment.bounds = CGRect(x: 0, y: 0, width: picture.size.width * scale, height: picture.size.height * scale)
                    }
                    let piece = NSMutableAttributedString(attachment: attachment)
                    let all = NSRange(location: 0, length: piece.length)
                    piece.addAttribute(.paragraphStyle, value: style, range: all)
                    if !attachment.name.isEmpty, let url = BookReaderLink.picture(attachment.name).url {
                        piece.addAttribute(.link, value: url, range: all)
                    }
                    out.append(piece)
                } else if block.kind == .separator {
                    // The old volume's break is a leaf; one character for one, so places hold.
                    let mark = old && text.utf16.count == 1 ? "\u{2766}" : text
                    out.append(NSAttributedString(string: mark, attributes: [.font: BookFonts.font(t.family, size: size),
                                                                             .foregroundColor: color, .paragraphStyle: style]))
                } else {
                    let blockStart = out.length
                    var previous: Character?
                    for run in block.runs {
                        if let name = run.image {
                            out.append(inlinePicture(name, image: image(name), size: fontSize, color: color, style: style,
                                                     family: t.family, dark: t.dark, width: width))
                            continue
                        }
                        var piece = run.text
                        // Curly quotes change one character for one, so places in the text hold.
                        if curly && block.kind != .tableRow { piece = BookTypesetting.curled(piece, after: previous) }
                        if let last = piece.last { previous = last }
                        let raised = run.superscript == true
                        var font = BookFonts.font(t.family, size: raised ? fontSize * 0.68 : fontSize,
                                                  bold: bold || run.bold == true, italic: italic != (run.italic == true))
                        if run.smallCaps == true { font = BookFonts.smallCaps(font) }
                        font = face(font)
                        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
                        if raised { attributes[.baselineOffset] = fontSize * 0.34 }
                        if let url = linkURL(run) { attributes[.link] = url }
                        out.append(NSAttributedString(string: piece, attributes: attributes))
                    }
                    if b == initialBlock, out.length > blockStart {
                        let first = out.mutableString.rangeOfComposedCharacterSequence(at: blockStart)
                        out.addAttribute(.font, value: face(BookFonts.font(t.family, size: fontSize * 2.6)), range: first)
                        if old { out.addAttribute(.foregroundColor, value: rubric, range: first) }
                    }
                }
                out.append(NSAttributedString(string: "\n", attributes: [.font: BookFonts.font(t.family, size: fontSize), .paragraphStyle: style]))
                previousKind = block.kind
            }
        }
        if out.length == 0 {
            out.append(NSAttributedString(string: " ", attributes: [.font: BookFonts.font(t.family, size: size)]))
        }
        var layout = BookTextLayout(chapter: center, string: out, pieces: pieces)
        for mark in annotations {
            guard let range = layout.range(from: mark.start, to: mark.end), NSMaxRange(range) <= out.length else { continue }
            layout.markedRanges.append(range)
            if mark.colorHex == BookMarkColors.quote { layout.quotedRanges.append((mark, range)) }
            let tint = BookTheme.color(hex: mark.colorHex)
            switch mark.style {
            case .highlight:
                out.addAttribute(.backgroundColor, value: BookTheme.highlight(tint, dark: t.dark), range: range)
            case .underline:
                out.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: range)
                out.addAttribute(.underlineColor, value: tint, range: range)
            }
        }
        return layout
    }
}

// MARK: - Text view

enum BookMarkAction { case highlight, underline, quote, reference, annotate, linkNote, remove, openNote, attach }

/// A place to bring into view, with a token so the same place can be asked for again.
typealias BookTarget = (location: Int, length: Int, token: UUID)

struct BookTextView: UIViewRepresentable {
    let layout: BookTextLayout
    /// Changes whenever the text must be replaced.
    let key: String
    let typography: BookTypography
    let margin: CGFloat
    /// A UTF-16 location to bring into view; a length selects it.
    let target: BookTarget?
    let hasMark: (NSRange) -> Bool
    let onMark: (NSRange, BookMarkAction) -> Void
    var isQuoted: (NSRange) -> Bool = { _ in false }
    let onScroll: (Int) -> Void
    var onLink: (BookReaderLink) -> Void = { _ in }
    /// A tap on the text that is not on a link or clearing a selection.
    var onTap: () -> Void = {}
    /// The reader started scrolling.
    var onReading: () -> Void = {}
    /// Selected text dragged out becomes this linked quote; nil drags plain text.
    var quoteForDrag: ((NSRange) -> BookQuoteDrag?)? = nil
    /// The text on screen, after scrolling stops.
    var onVisible: (NSRange) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        // TextKit 1: the layout manager places the reader at a passage.
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.alwaysBounceVertical = true
        view.delegate = context.coordinator
        view.textDragDelegate = context.coordinator.dragSource
        view.dataDetectorTypes = []
        view.adjustsFontForContentSizeCategory = false
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let c = context.coordinator
        c.parent = self
        c.dragSource.quote = quoteForDrag
        let colors = BookTheme.colors(typography.theme)
        view.backgroundColor = colors.background
        view.tintColor = BookTheme.tint
        view.linkTextAttributes = [.foregroundColor: BookTheme.tint]
        view.indicatorStyle = BookTheme.indicator(typography.theme)
        // The header and footer float over the text, so it starts below one and can scroll clear of the other.
        let inset = UIEdgeInsets(top: 28 + BookReaderView.headerHeight, left: margin, bottom: 80 + BookReaderView.footerHeight, right: margin)
        if view.textContainerInset != inset { view.textContainerInset = inset }
        if c.key != key {
            let sameChapter = c.chapter == layout.chapter
            let offset = view.contentOffset
            view.attributedText = layout.string
            if sameChapter && c.target == target?.token {
                view.layoutIfNeeded()
                view.setContentOffset(CGPoint(x: 0, y: min(offset.y, max(0, view.contentSize.height - view.bounds.height))), animated: false)
            } else if target == nil {
                view.setContentOffset(.zero, animated: false)
            }
            c.key = key
            c.chapter = layout.chapter
        }
        if let target, c.target != target.token {
            c.target = target.token
            // At once when the view has its size, so a chapter joining the scroll does not flash.
            if view.bounds.height > 0 { Self.scroll(view, to: target) }
            else {
                DispatchQueue.main.async {
                    guard c.target == target.token else { return }
                    Self.scroll(view, to: target)
                }
            }
        }
    }

    static func scroll(_ view: UITextView, to target: BookTarget) {
        let total = view.attributedText.length
        guard total > 0 else { return }
        let location = max(0, min(target.location, total - 1))
        view.layoutIfNeeded()
        view.layoutManager.ensureLayout(for: view.textContainer)
        let glyphs = view.layoutManager.glyphRange(forCharacterRange: NSRange(location: location, length: 0), actualCharacterRange: nil)
        let rect = view.layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphs.location, length: 1), in: view.textContainer)
        let content = view.layoutManager.usedRect(for: view.textContainer).height + view.textContainerInset.top + view.textContainerInset.bottom
        let y = max(0, min(rect.minY, content - view.bounds.height))
        view.setContentOffset(CGPoint(x: 0, y: location == 0 ? 0 : y), animated: false)
        if target.length > 0 {
            // A search result: select the match so it stands out and can be marked at once.
            let length = min(target.length, total - location)
            if length > 0 { view.selectedRange = NSRange(location: location, length: length) }
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: BookTextView?
        var key = ""
        var chapter = -1
        var target: UUID?
        let dragSource = BookTextDragSource()
        private var selectionLength = 0
        private var cleared = Date.distantPast

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let parent else { return UIMenu(children: suggestedActions) }
            return BookMarkMenu.menu(for: range, suggested: suggestedActions, hasMark: parent.hasMark, isQuoted: parent.isQuoted, onMark: parent.onMark)
        }

        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard let link = BookTextHits.link(textItem) else { return defaultAction }
            return UIAction { [weak self] _ in self?.parent?.onLink(link) }
        }

        func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
            BookTextHits.link(textItem) == nil ? UITextItem.MenuConfiguration(menu: defaultMenu) : nil
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            if selectionLength > 0 && textView.selectedRange.length == 0 { cleared = Date() }
            selectionLength = textView.selectedRange.length
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, let view = gesture.view as? UITextView else { return }
            // A tap that only clears a selection, or opens a link, leaves the controls alone.
            guard view.selectedRange.length == 0, Date().timeIntervalSince(cleared) > 0.35 else { return }
            guard !BookTextHits.isLink(at: gesture.location(in: view), in: view) else { return }
            parent?.onTap()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { parent?.onReading() }
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { report(scrollView) }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { if !decelerate { report(scrollView) } }

        private func report(_ scrollView: UIScrollView) {
            guard let view = scrollView as? UITextView else { return }
            let point = CGPoint(x: view.textContainerInset.left + 4, y: view.contentOffset.y + view.textContainerInset.top + 4)
            guard let position = view.closestPosition(to: point) else { return }
            let start = view.offset(from: view.beginningOfDocument, to: position)
            parent?.onScroll(start)
            let bottom = CGPoint(x: view.bounds.width - view.textContainerInset.right - 4,
                                 y: view.contentOffset.y + view.bounds.height - view.textContainerInset.bottom)
            if let foot = view.closestPosition(to: bottom) {
                let end = view.offset(from: view.beginningOfDocument, to: foot)
                if end > start { parent?.onVisible(NSRange(location: start, length: end - start)) }
            }
        }
    }
}

/// The reader's chrome colors from the book's theme (KAN-131): the bar, controls and sheets follow
/// the page, not the app palette.
struct ReaderChrome {
    let scheme: ColorScheme?
    let background: Color
    let text: Color
    let secondary: Color

    init(_ theme: BookTypography.Theme) {
        switch theme {
        case .system: scheme = nil
        case .night, .dusk, .black, .graphite, .midnight: scheme = .dark
        case .paper, .white, .sepia, .vellum: scheme = .light
        }
        let colors = BookTheme.colors(theme)
        background = Color(uiColor: colors.background)
        text = Color(uiColor: colors.text)
        secondary = Color(uiColor: colors.secondary)
    }
}
