import SwiftUI
import UIKit
import PDFKit
import CoreText
import UniformTypeIdentifiers

/// A passage sent from the book to the notes page.
struct BookQuote {
    let book: ReflowBook
    let link: BookLink
    let text: String
    let chapter: String
    let sourcePage: Int?
}

// MARK: - Import

enum BookImport {
    enum Failure: LocalizedError {
        case invalid, locked, tooLarge, noText
        var errorDescription: String? {
            switch self {
            case .invalid: return "The file is not a readable PDF."
            case .locked: return "Unlock the PDF before importing it."
            case .tooLarge: return "Books can have up to 3,000 pages and 300 MB."
            case .noText: return "This PDF has no text to reflow, which usually means it is a scan. Text recognition for scans comes later; import it as a PDF to annotate its pages."
            }
        }
    }

    static func epub(_ url: URL, fallback: String) throws -> (book: ReflowBook, images: [String: Data]) {
        let zip = try ZipReader(url)
        return try EPUBImport.book(title: fallback) { path in try zip.read(path) }
    }

    /// Reads every line of the PDF with its font, then rebuilds paragraphs and headings.
    static func pdf(_ data: Data, title fallback: String) throws -> ReflowBook {
        guard data.count <= 300_000_000 else { throw Failure.tooLarge }
        guard let pdf = PDFDocument(data: data) else { throw Failure.invalid }
        guard !pdf.isLocked else { throw Failure.locked }
        guard pdf.pageCount > 0 else { throw Failure.invalid }
        guard pdf.pageCount <= 3000 else { throw Failure.tooLarge }
        var lines: [PDFTextLine] = []
        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index) else { continue }
            let box = page.bounds(for: .cropBox)
            guard let selection = page.selection(for: box) else { continue }
            for line in selection.selectionsByLine() {
                guard let text = line.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { continue }
                let rect = line.bounds(for: page)
                var size = Double(rect.height) * 0.8
                var bold = false, italic = false
                if let attributed = line.attributedString, attributed.length > 0,
                   let font = attributed.attribute(.font, at: 0, effectiveRange: nil) as? UIFont {
                    size = Double(font.pointSize)
                    let traits = font.fontDescriptor.symbolicTraits
                    bold = traits.contains(.traitBold) || font.fontName.localizedCaseInsensitiveContains("bold")
                    italic = traits.contains(.traitItalic) || font.fontName.localizedCaseInsensitiveContains("italic")
                }
                lines.append(PDFTextLine(text: text, size: size, bold: bold, italic: italic,
                                         x: Double(rect.minX - box.minX), y: Double(box.maxY - rect.maxY), width: Double(rect.width),
                                         page: index, pageWidth: Double(box.width), pageHeight: Double(box.height)))
            }
        }
        guard lines.reduce(0, { $0 + $1.text.count }) >= 200 else { throw Failure.noText }
        let attributes = pdf.documentAttributes ?? [:]
        let named = (attributes[PDFDocumentAttribute.titleAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (named?.isEmpty == false ? named! : fallback)
        let author = (attributes[PDFDocumentAttribute.authorAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let book = ReflowBook(title: String(title.prefix(300)), author: author?.isEmpty == false ? String(author!.prefix(200)) : nil,
                              source: .pdf, chapters: PDFReflow.chapters(from: lines, title: title))
        guard book.valid else { throw Failure.noText }
        return book
    }
}

// MARK: - Fonts

/// The built-in reading fonts and fonts the person imports (.ttf, .otf), kept in fonts/.
@MainActor enum BookFonts {
    static let builtIn = ["New York", "San Francisco", "Charter", "Georgia", "Iowan Old Style", "Palatino", "Baskerville",
                          "Hoefler Text", "Athelas", "Cochin", "Seravek", "Avenir Next", "Optima", "Times New Roman"]
    private static var registered = Set<String>()

    static func folder(_ root: URL) -> URL { root.appendingPathComponent("fonts", isDirectory: true) }

    private static func files(_ root: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder(root), includingPropertiesForKeys: nil)) ?? [])
            .filter { ["ttf", "otf", "ttc"].contains($0.pathExtension.lowercased()) }
    }

    private static func families(in url: URL) -> [String] {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else { return [] }
        return descriptors.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }
    }

    static func registerAll(_ root: URL) {
        for url in files(root) where !registered.contains(url.lastPathComponent) {
            var error: Unmanaged<CFError>?
            _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
            registered.insert(url.lastPathComponent)
        }
    }

    static func imported(_ root: URL) -> [String] {
        var names: [String] = []
        for url in files(root) { for family in families(in: url) where !names.contains(family) { names.append(family) } }
        return names.sorted()
    }

    static func available(_ root: URL) -> [String] {
        let system = Set(UIFont.familyNames)
        let builtIn = builtIn.filter { $0 == "New York" || $0 == "San Francisco" || system.contains($0) }
        return builtIn + imported(root).filter { !builtIn.contains($0) }
    }

    /// Copies a font into the app and makes it available; returns its family names.
    static func importFont(_ source: URL, root: URL) throws -> [String] {
        let found = families(in: source)
        guard !found.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: folder(root), withIntermediateDirectories: true)
        let target = folder(root).appendingPathComponent(source.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
        try FileManager.default.copyItem(at: source, to: target)
        registered.remove(target.lastPathComponent)
        registerAll(root)
        return found
    }

    static func font(_ family: String, size: CGFloat, bold: Bool = false, italic: Bool = false) -> UIFont {
        var base: UIFont
        switch family {
        case "New York":
            let system = UIFont.systemFont(ofSize: size)
            base = system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        case "San Francisco":
            base = UIFont.systemFont(ofSize: size)
        default:
            let descriptor = UIFontDescriptor(fontAttributes: [.family: family])
            let candidate = UIFont(descriptor: descriptor, size: size)
            base = candidate.familyName == family ? candidate : UIFont.systemFont(ofSize: size)
        }
        var traits = base.fontDescriptor.symbolicTraits
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        if let styled = base.fontDescriptor.withSymbolicTraits(traits) { return UIFont(descriptor: styled, size: size) }
        return base
    }
}

// MARK: - Layout

enum BookTheme {
    static func colors(_ theme: BookTypography.Theme) -> (background: UIColor, text: UIColor, secondary: UIColor) {
        func rgb(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        switch theme {
        case .paper: return (rgb(0xFAF2E6), rgb(0x2A2228), rgb(0x6B5E68))
        case .white: return (rgb(0xFFFFFF), rgb(0x1C1A1D), rgb(0x66606A))
        case .sepia: return (rgb(0xF4ECD8), rgb(0x4B3A2A), rgb(0x7A6650))
        case .night: return (rgb(0x1E1B1F), rgb(0xDAD2CE), rgb(0x9C928F))
        }
    }

    static func color(hex: String) -> UIColor {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return .systemYellow }
        return UIColor(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

/// One chapter laid out as attributed text, with each block's place so selections map back into the book.
struct BookTextLayout {
    let chapter: Int
    let string: NSAttributedString
    /// UTF-16 start of each block's text in `string`.
    let starts: [Int]
    /// The text shown for each block (an image is one attachment character).
    let shown: [String]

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

    func location(of p: BookPosition) -> Int? {
        guard p.chapter == chapter, starts.indices.contains(p.block) else { return nil }
        let text = shown[p.block]
        return starts[p.block] + Self.utf16(text, characters: min(p.offset, text.count))
    }

    func position(at location: Int) -> BookPosition {
        guard !starts.isEmpty else { return BookPosition(chapter: chapter, block: 0, offset: 0) }
        var block = 0
        for (i, start) in starts.enumerated() where start <= location { block = i }
        let text = shown[block]
        let within = max(0, location - starts[block])
        return BookPosition(chapter: chapter, block: block, offset: min(text.count, Self.characters(text, utf16: within)))
    }

    /// The range an annotation covers in this chapter, clipped to it.
    func range(from start: BookPosition, to end: BookPosition) -> NSRange? {
        guard start.chapter <= chapter, end.chapter >= chapter, !starts.isEmpty else { return nil }
        let a = start.chapter < chapter ? 0 : (location(of: start) ?? 0)
        let lastBlock = starts.count - 1
        let b = end.chapter > chapter ? starts[lastBlock] + shown[lastBlock].utf16.count : (location(of: end) ?? a)
        return b > a ? NSRange(location: a, length: b - a) : nil
    }

    @MainActor static func make(book: ReflowBook, chapter index: Int, typography t: BookTypography, annotations: [BookAnnotation],
                                image: (String) -> UIImage?, width: CGFloat) -> BookTextLayout {
        let colors = BookTheme.colors(t.theme)
        let size = CGFloat(t.size)
        let out = NSMutableAttributedString()
        var starts: [Int] = []
        var shown: [String] = []
        let blocks = book.chapters.indices.contains(index) ? book.chapters[index].blocks : []
        for block in blocks {
            let style = NSMutableParagraphStyle()
            style.lineHeightMultiple = CGFloat(t.lineSpacing)
            style.paragraphSpacing = size * 0.55
            style.alignment = t.justified ? .justified : .natural
            style.hyphenationFactor = t.justified ? 0.85 : 0.4
            var fontSize = size
            var color = colors.text
            var headingBold = false
            var forceItalic = false
            switch block.kind {
            case .heading:
                fontSize = size * [1.55, 1.3, 1.12][max(0, min(2, (block.level ?? 1) - 1))]
                headingBold = true
                style.alignment = .natural
                style.hyphenationFactor = 0
                style.paragraphSpacingBefore = size * 1.1
                style.paragraphSpacing = size * 0.7
                style.lineHeightMultiple = 1.15
            case .quote:
                style.firstLineHeadIndent = size * 1.4
                style.headIndent = size * 1.4
                style.tailIndent = -size * 1.0
                forceItalic = true
                color = colors.secondary
            case .separator, .image:
                style.alignment = .center
                style.paragraphSpacingBefore = size * 0.5
                color = colors.secondary
            case .paragraph, .listItem, .tableRow:
                break
            }
            starts.append(out.length)
            let text = shownText(block)
            shown.append(text)
            if block.kind == .image {
                let attachment = NSTextAttachment()
                if let name = block.image, let picture = image(name) {
                    attachment.image = picture
                    let scale = min(1, max(40, width) / max(1, picture.size.width), (size * 28) / max(1, picture.size.height))
                    attachment.bounds = CGRect(x: 0, y: 0, width: picture.size.width * scale, height: picture.size.height * scale)
                }
                let piece = NSMutableAttributedString(attachment: attachment)
                piece.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: piece.length))
                out.append(piece)
            } else if block.kind == .separator {
                out.append(NSAttributedString(string: text, attributes: [.font: BookFonts.font(t.family, size: size), .foregroundColor: color, .paragraphStyle: style]))
            } else {
                for run in block.runs {
                    let font = BookFonts.font(t.family, size: fontSize, bold: headingBold || run.bold == true, italic: forceItalic != (run.italic == true))
                    out.append(NSAttributedString(string: run.text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style]))
                }
            }
            out.append(NSAttributedString(string: "\n", attributes: [.font: BookFonts.font(t.family, size: fontSize), .paragraphStyle: style]))
        }
        if blocks.isEmpty {
            out.append(NSAttributedString(string: " ", attributes: [.font: BookFonts.font(t.family, size: size)]))
        }
        let layout = BookTextLayout(chapter: index, string: out, starts: starts, shown: shown)
        for mark in annotations {
            guard let range = layout.range(from: mark.start, to: mark.end), NSMaxRange(range) <= out.length else { continue }
            let tint = BookTheme.color(hex: mark.colorHex)
            switch mark.style {
            case .highlight:
                out.addAttribute(.backgroundColor, value: tint.withAlphaComponent(t.theme == .night ? 0.35 : 0.55), range: range)
            case .underline:
                out.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: range)
                out.addAttribute(.underlineColor, value: tint, range: range)
            }
        }
        return BookTextLayout(chapter: index, string: out, starts: starts, shown: shown)
    }
}

// MARK: - Text view

enum BookMarkAction { case highlight, underline, quote, remove }

struct BookTextView: UIViewRepresentable {
    let layout: BookTextLayout
    /// Changes whenever the text must be replaced.
    let key: String
    let typography: BookTypography
    /// A UTF-16 location to bring into view, with a token so the same place can be asked for again.
    let target: (location: Int, length: Int, token: UUID)?
    let hasMark: (NSRange) -> Bool
    let onMark: (NSRange, BookMarkAction) -> Void
    let onScroll: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        // TextKit 1: the layout manager places the reader at a passage.
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.alwaysBounceVertical = true
        view.delegate = context.coordinator
        view.dataDetectorTypes = []
        view.adjustsFontForContentSizeCategory = false
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let c = context.coordinator
        c.parent = self
        let colors = BookTheme.colors(typography.theme)
        view.backgroundColor = colors.background
        view.tintColor = UIColor(red: 0.44, green: 0.28, blue: 0.56, alpha: 1)
        view.indicatorStyle = typography.theme == .night ? .white : .black
        let margin = CGFloat(typography.margin)
        view.textContainerInset = UIEdgeInsets(top: 28, left: margin, bottom: 80, right: margin)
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
            let location = min(target.location, max(0, view.attributedText.length - 1))
            DispatchQueue.main.async {
                view.layoutManager.ensureLayout(for: view.textContainer)
                let glyphs = view.layoutManager.glyphRange(forCharacterRange: NSRange(location: location, length: 0), actualCharacterRange: nil)
                let rect = view.layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphs.location, length: 1), in: view.textContainer)
                let y = max(0, min(rect.minY, view.contentSize.height - view.bounds.height + view.textContainerInset.bottom))
                view.setContentOffset(CGPoint(x: 0, y: location == 0 ? 0 : y), animated: false)
                if target.length > 0 {
                    // A search result: select the match so it stands out and can be marked at once.
                    let length = min(target.length, view.attributedText.length - location)
                    if length > 0 { view.selectedRange = NSRange(location: location, length: length) }
                }
            }
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: BookTextView?
        var key = ""
        var chapter = -1
        var target: UUID?

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let parent else { return UIMenu(children: suggestedActions) }
            return BookMarkMenu.menu(for: range, suggested: suggestedActions, hasMark: parent.hasMark, onMark: parent.onMark)
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { report(scrollView) }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { if !decelerate { report(scrollView) } }

        private func report(_ scrollView: UIScrollView) {
            guard let view = scrollView as? UITextView else { return }
            let point = CGPoint(x: view.textContainerInset.left + 4, y: view.contentOffset.y + view.textContainerInset.top + 4)
            guard let position = view.closestPosition(to: point) else { return }
            parent?.onScroll(view.offset(from: view.beginningOfDocument, to: position))
        }
    }
}

/// A highlight or underline to draw on the original pages, with the pages it was made on.
struct OriginalMark: Equatable {
    var id: UUID
    var style: BookAnnotation.Style
    var colorHex: String
    var excerpt: String
    var firstPage: Int
    var lastPage: Int
}

/// The original pages of a book imported from PDF.
/// Text chosen on a page of the original PDF (E10), to mark or quote.
struct OriginalSelection: Equatable {
    var text: String
    var page: Int
}

struct BookOriginalView: UIViewRepresentable {
    let url: URL
    let page: Int
    var marks: [OriginalMark] = []
    /// The text chosen now; set to nil from outside to clear the selection.
    var selection: OriginalSelection? = nil
    var onSelect: (OriginalSelection?) -> Void = { _ in }
    let onPage: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPage: onPage) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(url: url)
        if let target = view.document?.page(at: max(0, page - 1)) { view.go(to: target) }
        context.coordinator.shownPage = page
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.changed(_:)), name: .PDFViewPageChanged, object: view)
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.selected(_:)), name: .PDFViewSelectionChanged, object: view)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        let c = context.coordinator
        c.onPage = onPage
        c.onSelect = onSelect
        if selection == nil, c.reported != nil {
            c.reported = nil
            view.clearSelection()
        }
        if c.marks != marks, let document = view.document {
            c.marks = marks
            c.draw(marks, in: document)
        }
        // A jump asked for from outside (search, a quote, a highlight in the list).
        if c.shownPage != page, let target = view.document?.page(at: max(0, page - 1)) {
            c.shownPage = page
            view.go(to: target)
        }
    }

    static func dismantleUIView(_ view: PDFView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
    }

    final class Coordinator: NSObject {
        var onPage: (Int) -> Void
        var shownPage = 0
        var marks: [OriginalMark] = []
        var onSelect: (OriginalSelection?) -> Void = { _ in }
        var reported: OriginalSelection?
        private var drawn: [(PDFPage, PDFAnnotation)] = []
        init(onPage: @escaping (Int) -> Void) { self.onPage = onPage }

        @objc func selected(_ note: Notification) {
            guard let view = note.object as? PDFView else { return }
            var next: OriginalSelection?
            if let selection = view.currentSelection, let first = selection.pages.first,
               let index = view.document?.index(for: first),
               let text = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                next = OriginalSelection(text: String(text.prefix(4000)), page: index + 1)
            }
            guard next != reported else { return }
            reported = next
            onSelect(next)
        }

        @objc func changed(_ note: Notification) {
            guard let view = note.object as? PDFView, let page = view.currentPage, let index = view.document?.index(for: page) else { return }
            shownPage = index + 1
            onPage(index + 1)
        }

        /// Draws the marks as annotations on the open document only; the file is never changed.
        func draw(_ marks: [OriginalMark], in document: PDFDocument) {
            for (page, annotation) in drawn { page.removeAnnotation(annotation) }
            drawn = []
            var texts: [Int: String] = [:]
            func text(_ number: Int) -> String {
                if let known = texts[number] { return known }
                let value = document.page(at: number - 1)?.string ?? ""
                texts[number] = value
                return value
            }
            for mark in marks.prefix(BookState.maxAnnotations) {
                let count = document.pageCount
                let first = max(1, min(mark.firstPage, count)), last = max(first, min(mark.lastPage, count))
                // The pages it was made on, then one page either side for text that runs over.
                var spans = PDFTextMatch.spans(of: mark.excerpt, in: (first...last).map { (page: $0, text: text($0)) })
                if spans.isEmpty {
                    let wide = max(1, first - 1)...min(count, last + 1)
                    spans = PDFTextMatch.spans(of: mark.excerpt, in: wide.map { (page: $0, text: text($0)) })
                }
                let color = BookTheme.color(hex: mark.colorHex)
                for span in spans {
                    guard let page = document.page(at: span.page - 1),
                          let selection = page.selection(for: NSRange(location: span.location, length: span.length)) else { continue }
                    for line in selection.selectionsByLine() {
                        let bounds = line.bounds(for: page)
                        guard bounds.width > 0, bounds.height > 0 else { continue }
                        let annotation = PDFAnnotation(bounds: bounds, forType: mark.style == .underline ? .underline : .highlight, withProperties: nil)
                        annotation.color = mark.style == .underline ? color : color.withAlphaComponent(0.55)
                        page.addAnnotation(annotation)
                        drawn.append((page, annotation))
                    }
                }
            }
        }
    }
}

// MARK: - Reader

struct BookReaderView: View {
    let library: BookLibrary
    let fontsRoot: URL
    let bookID: UUID
    @Binding var jump: BookLink?
    let onQuote: (BookQuote) -> Void
    let onClose: () -> Void
    /// Adds the highlights as notes pages (E12): the book's title and each page's text.
    var onNotesPages: ((String, [String]) -> Void)? = nil

    @AppStorage("grimoire.book.typography") private var defaultTypographyJSON = ""
    @State private var book: ReflowBook?
    @State private var state = BookState()
    @State private var chapter = 0
    @State private var layout: BookTextLayout?
    @State private var layoutKey = ""
    @State private var width: CGFloat = 600
    @State private var target: (location: Int, length: Int, token: UUID)?
    @State private var originalPage = 1
    @State private var originalSelection: OriginalSelection?
    @State private var showingType = false
    @State private var showingMarks = false
    @AppStorage("grimoire.book.paged") private var paged = false
    @State private var pageNumber = 1
    @State private var pageCount = 1
    @State private var showingSearch = false
    @State private var searchText = ""
    @State private var searchHits: [BookSearchHit] = []
    @State private var searching = false
    @State private var message = ""
    @State private var progressIndex: BookProgress?

    static let highlightColors = ["#F3E2A6", "#CDE7C4", "#F2C9C9", "#C9DDF2"]
    static let quoteColor = "#DCC8EC"
    @AppStorage("grimoire.book.markColor") private var markColor = "#F3E2A6"

    private var defaultTypography: BookTypography {
        (try? JSONDecoder().decode(BookTypography.self, from: Data(defaultTypographyJSON.utf8))).flatMap { $0.valid ? $0 : nil } ?? BookTypography()
    }
    private var typography: BookTypography { state.typography ?? defaultTypography }
    private var hasOriginal: Bool { book?.source == .pdf && FileManager.default.fileExists(atPath: library.originalURL(bookID).path) }
    private var showsOriginal: Bool { hasOriginal && state.showsOriginal == true }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            GeometryReader { geometry in
                Group {
                    if book == nil {
                        VStack(spacing: 12) {
                            ProgressView()
                            if !message.isEmpty { Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if showsOriginal {
                        BookOriginalView(url: library.originalURL(bookID), page: originalPage, marks: originalMarks,
                                         selection: originalSelection, onSelect: { originalSelection = $0 }) { originalPage = $0 }
                            .overlay(alignment: .bottom) { if originalSelection != nil { originalMarkBar } }
                    } else if let layout, paged {
                        BookPagedView(layout: layout, key: layoutKey, typography: typography, target: target,
                                      hasMark: { hasMark(in: $0) }, onMark: mark, onScroll: scrolled,
                                      onPage: { pageNumber = $0; pageCount = $1 }, onPastEnd: turnChapter)
                    } else if let layout {
                        BookTextView(layout: layout, key: layoutKey, typography: typography, target: target,
                                     hasMark: { hasMark(in: $0) }, onMark: mark, onScroll: scrolled)
                    }
                }
                .onAppear { width = geometry.size.width; rebuild() }
                .onChange(of: geometry.size.width) { _, value in
                    if abs(value - width) > 1 { width = value; rebuild() }
                }
            }
            if book != nil && !showsOriginal { footer }
        }
        .background(Color(uiColor: BookTheme.colors(typography.theme).background))
        .task(id: bookID) { load() }
        .onChange(of: jump) { _, link in if let link { go(to: link.start); jump = nil } }
        .sheet(isPresented: $showingType) {
            BookTypographySheet(typography: typography, fontsRoot: fontsRoot,
                                markColor: $markColor, colors: Self.highlightColors) { updated, everywhere in
                state.typography = updated
                if everywhere, let data = try? JSONEncoder().encode(updated) { defaultTypographyJSON = String(decoding: data, as: UTF8.self) }
                persist(); rebuild()
            }
        }
        .sheet(isPresented: $showingMarks) { marksSheet }
        .sheet(isPresented: $showingSearch) { searchSheet }
        .alert("Book", isPresented: Binding(get: { book != nil && !message.isEmpty }, set: { if !$0 { message = "" } })) {
            Button("OK") { message = "" }
        } message: { Text(message) }
        .onChange(of: showsOriginal) { _, _ in originalSelection = nil }
    }

    private var header: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(book?.title ?? "Book").font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if hasOriginal {
                Picker("Layout", selection: Binding(get: { showsOriginal }, set: switchLayout)) {
                    Text("Reflowed").tag(false)
                    Text("Original").tag(true)
                }.pickerStyle(.segmented).frame(width: 190)
            }
            if book != nil {
                Button { showingSearch = true } label: { Image(systemName: "magnifyingglass").frame(width: 40, height: 40) }
                    .accessibilityLabel("Search in book")
                    .keyboardShortcut("f", modifiers: .command)
            }
            if let book {
                Menu {
                    ForEach(book.chapters.indices, id: \.self) { i in
                        Button(book.chapters[i].title) { go(to: BookPosition(chapter: i, block: 0, offset: 0)) }
                    }
                } label: { Image(systemName: "list.bullet").frame(width: 40, height: 40) }
                    .accessibilityLabel("Contents")
                Button { showingMarks = true } label: { Image(systemName: "highlighter").frame(width: 40, height: 40) }
                    .accessibilityLabel("Highlights")
                if !showsOriginal {
                    Button {
                        paged.toggle()
                        // Open the other view where the reader is now.
                        if let p = state.position, let location = layout?.location(of: p) { target = (location, 0, UUID()) }
                    } label: { Image(systemName: paged ? "scroll" : "book.pages").frame(width: 40, height: 40) }
                        .accessibilityLabel(paged ? "Scroll the text" : "Read page by page")
                    Button { showingType = true } label: { Image(systemName: "textformat.size").frame(width: 40, height: 40) }
                        .accessibilityLabel("Text and font")
                }
            }
            Button(action: onClose) { Image(systemName: "xmark").frame(width: 40, height: 40) }
                .accessibilityLabel("Close book")
        }
        .padding(.horizontal, 10)
        .frame(height: 52)
        .background(ReleaseAppearance.chrome)
    }

    /// The marks made in the reflowed view, placed on the pages they came from.
    private var originalMarks: [OriginalMark] {
        guard let book else { return [] }
        return state.annotations.compactMap { mark in
            guard let first = book.sourcePage(at: mark.start) else { return nil }
            let last = max(first, book.sourcePage(at: mark.end) ?? first)
            return OriginalMark(id: mark.id, style: mark.style, colorHex: mark.colorHex, excerpt: mark.excerpt, firstPage: first, lastPage: last)
        }
    }

    private var subtitle: String {
        guard let book else { return "Opening…" }
        if showsOriginal { return "Original · page \(originalPage)" }
        let title = book.chapters.indices.contains(chapter) ? book.chapters[chapter].title : ""
        return "\(chapter + 1) of \(book.chapters.count) · \(title)"
    }

    private var footer: some View {
        HStack {
            Button { go(to: BookPosition(chapter: chapter - 1, block: 0, offset: 0)) } label: {
                Label("Previous chapter", systemImage: "chevron.left")
            }.disabled(chapter == 0)
            Spacer()
            if paged {
                Text("Page \(pageNumber) of \(pageCount)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
            }
            Button { go(to: BookPosition(chapter: chapter + 1, block: 0, offset: 0)) } label: {
                Label("Next chapter", systemImage: "chevron.right").labelStyle(TrailingIconLabel())
            }.disabled(chapter + 1 >= (book?.chapters.count ?? 0))
        }
        .font(.callout)
        .padding(.horizontal, 16).frame(height: 44)
        .background(ReleaseAppearance.chrome)
    }

    private var marksSheet: some View {
        NavigationStack {
            List {
                if state.annotations.isEmpty {
                    Text("Select text to highlight, underline or quote it to your notes.").foregroundStyle(.secondary)
                }
                ForEach(state.annotations.sorted { $0.start < $1.start }) { mark in
                    Button {
                        showingMarks = false
                        go(to: mark.start)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(mark.excerpt)
                                .underline(mark.style == .underline, color: Color(uiColor: BookTheme.color(hex: mark.colorHex)))
                                .lineLimit(3)
                                .padding(.horizontal, 4)
                                .background(mark.style == .highlight ? Color(uiColor: BookTheme.color(hex: mark.colorHex)).opacity(0.5) : Color.clear)
                            Text(book.map { $0.chapters.indices.contains(mark.start.chapter) ? $0.chapters[mark.start.chapter].title : "" } ?? "")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                }
                .onDelete { offsets in
                    let sorted = state.annotations.sorted { $0.start < $1.start }
                    let ids = Set(offsets.map { sorted[$0].id })
                    state.annotations.removeAll { ids.contains($0.id) }
                    persist(); rebuild()
                }
            }
            .navigationTitle("Highlights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showingMarks = false } }
                ToolbarItem(placement: .primaryAction) {
                    if let book, !state.annotations.isEmpty {
                        let entries = BookNotesExport.entries(book: book, annotations: state.annotations, quoteColor: Self.quoteColor)
                        Menu {
                            ShareLink(item: BookNotesExport.markdown(book: book, entries: entries),
                                      preview: SharePreview(book.title + " highlights")) {
                                Label("Share as Markdown", systemImage: "square.and.arrow.up")
                            }
                            if let onNotesPages {
                                Button("Add as notes pages", systemImage: "doc.text") {
                                    showingMarks = false
                                    onNotesPages(book.title, BookNotesExport.notePages(book: book, entries: entries))
                                }
                            }
                        } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
    }

    private var searchSheet: some View {
        NavigationStack {
            List {
                if searchText.trimmingCharacters(in: .whitespaces).count < 2 {
                    Text("Type at least two letters. Case and accents are ignored.").foregroundStyle(.secondary)
                } else if searching && searchHits.isEmpty {
                    HStack { ProgressView(); Text("Searching…").foregroundStyle(.secondary) }
                } else if searchHits.isEmpty {
                    Text("Nothing found for “\(searchText)”.").foregroundStyle(.secondary)
                } else {
                    let groups = searchGroups
                    ForEach(groups, id: \.chapter) { group in
                        Section("\(group.title) · \(group.hits.count)") {
                            ForEach(group.hits) { hit in
                                Button { openSearchHit(hit) } label: { searchRow(hit) }.buttonStyle(.plain)
                            }
                        }
                    }
                    if searchHits.count >= BookSearch.maxHits {
                        Text("Showing the first \(BookSearch.maxHits) places. Search for more words to narrow it down.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search this book")
            .task(id: searchText) { await runSearch() }
            .navigationTitle(searchHits.isEmpty ? "Search" : "\(searchHits.count) found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showingSearch = false } }
        }
    }

    private struct SearchGroup {
        var chapter: Int
        var title: String
        var hits: [BookSearchHit]
    }

    private var searchGroups: [SearchGroup] {
        var groups: [SearchGroup] = []
        for hit in searchHits {
            if groups.last?.chapter == hit.start.chapter { groups[groups.count - 1].hits.append(hit) }
            else { groups.append(SearchGroup(chapter: hit.start.chapter, title: hit.chapterTitle, hits: [hit])) }
        }
        return groups
    }

    private func searchRow(_ hit: BookSearchHit) -> some View {
        let line = Text(hit.before) + Text(hit.match).bold().foregroundColor(ReleaseAppearance.accent) + Text(hit.after)
        return VStack(alignment: .leading, spacing: 3) {
            line.font(.callout).lineLimit(3)
            if let book, book.source == .pdf, let page = book.sourcePage(at: hit.start) {
                Text("Page \(page)").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func runSearch() async {
        let query = searchText
        guard let book, query.trimmingCharacters(in: .whitespaces).count >= 2 else { searchHits = []; searching = false; return }
        searching = true
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        let found = await Task.detached(priority: .userInitiated) { BookSearch.hits(in: book, for: query) }.value
        guard !Task.isCancelled else { return }
        searchHits = found
        searching = false
    }

    private func openSearchHit(_ hit: BookSearchHit) {
        showingSearch = false
        go(to: hit.start)
        guard !showsOriginal, let layout, let range = layout.range(from: hit.start, to: hit.end) else { return }
        target = (range.location, range.length, UUID())
    }

    // MARK: Actions

    private func load() {
        BookFonts.registerAll(fontsRoot)
        guard let loaded = library.load(bookID) else {
            message = "This book could not be opened. It may have been removed."
            return
        }
        book = loaded
        state = library.state(bookID)
        let start = state.position.flatMap { loaded.clamped($0) } ?? BookPosition(chapter: 0, block: 0, offset: 0)
        chapter = start.chapter
        if let page = loaded.sourcePage(at: start) { originalPage = page }
        rebuild()
        if let link = jump { go(to: link.start); jump = nil }
        else if let location = layout?.location(of: start) { target = (location, 0, UUID()) }
    }

    private func rebuild() {
        guard let book else { return }
        let marks = state.annotations.filter { $0.start.chapter <= chapter && $0.end.chapter >= chapter }
        let made = BookTextLayout.make(book: book, chapter: chapter, typography: typography, annotations: marks,
                                       image: { name in library.imageURL(bookID, name).flatMap { UIImage(contentsOfFile: $0.path) } },
                                       width: max(100, width - CGFloat(typography.margin) * 2 - 10))
        layout = made
        layoutKey = "\(chapter)-\(UUID().uuidString)"
    }

    private func go(to position: BookPosition) {
        guard let book, let p = book.clamped(position) else { return }
        if showsOriginal {
            if let page = book.sourcePage(at: p) { originalPage = page }
            state.position = p; persist()
            return
        }
        if p.chapter != chapter { chapter = p.chapter; rebuild() }
        if let location = layout?.location(of: p) { target = (location, 0, UUID()) }
        state.position = p
        persist()
    }

    /// Turning past the first or last page goes on to the chapter before, at its end, or the next.
    private func turnChapter(_ direction: Int) {
        guard let book else { return }
        if direction > 0 {
            guard chapter + 1 < book.chapters.count else { return }
            go(to: BookPosition(chapter: chapter + 1, block: 0, offset: 0))
        } else {
            guard chapter > 0 else { return }
            let blocks = book.chapters[chapter - 1].blocks.count
            go(to: BookPosition(chapter: chapter - 1, block: max(0, blocks - 1), offset: blocks > 0 ? Int.max / 2 : 0))
        }
    }

    private func switchLayout(_ original: Bool) {
        guard let book else { return }
        if original {
            if let page = book.sourcePage(at: state.position ?? BookPosition(chapter: chapter, block: 0, offset: 0)) { originalPage = page }
            state.showsOriginal = true
        } else {
            state.showsOriginal = nil
            if let p = book.position(forSourcePage: originalPage) {
                chapter = p.chapter; rebuild()
                if let location = layout?.location(of: p) { target = (location, 0, UUID()) }
                state.position = p
            }
        }
        persist()
    }

    private func scrolled(_ location: Int) {
        guard let layout else { return }
        state.position = layout.position(at: location)
        persist()
    }

    private func hasMark(in range: NSRange) -> Bool {
        guard let layout else { return false }
        return state.annotations.contains { mark in
            guard let r = layout.range(from: mark.start, to: mark.end) else { return false }
            return NSIntersectionRange(r, range).length > 0
        }
    }

    private func mark(_ range: NSRange, _ action: BookMarkAction) {
        guard let layout else { return }
        let start = layout.position(at: range.location)
        let end = layout.position(at: range.location + range.length)
        mark(from: start, to: end, action)
    }

    /// The bar over a selection on the Original (E10): the mark is kept in the reflowed text,
    /// so it shows in both layouts.
    private var originalMarkBar: some View {
        HStack(spacing: 4) {
            Button { markOriginal(.highlight) } label: { Label("Highlight", systemImage: "highlighter") }
            Button { markOriginal(.underline) } label: { Label("Underline", systemImage: "underline") }
            Button { markOriginal(.quote) } label: { Label("Quote", systemImage: "text.quote") }
            Button(role: .destructive) { markOriginal(.remove) } label: { Label("Remove marks", systemImage: "eraser") }
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.bordered)
        .padding(8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.14), radius: 10, y: 3)
        .padding(.bottom, 16)
    }

    private func markOriginal(_ action: BookMarkAction) {
        guard let book, let chosen = originalSelection else { return }
        guard let found = book.range(of: chosen.text, onSourcePage: chosen.page) else {
            message = "That text could not be found in the reflowed book, so it cannot be marked."
            return
        }
        mark(from: found.start, to: found.end, action)
        originalSelection = nil
        Haptics.tap()
    }

    private func mark(from start: BookPosition, to end: BookPosition, _ action: BookMarkAction) {
        guard let book, start < end else { return }
        switch action {
        case .remove:
            state.annotations.removeAll { mark in mark.start < end && start < mark.end }
        case .highlight, .underline, .quote:
            let text = book.excerpt(from: start, to: end)
            guard state.annotations.count < BookState.maxAnnotations else { message = "This book has the most marks it can hold."; return }
            let style: BookAnnotation.Style = action == .underline ? .underline : .highlight
            state.annotations.append(BookAnnotation(style: style, colorHex: action == .quote ? Self.quoteColor : markColor,
                                                    start: start, end: end, excerpt: String(text.prefix(2000)), created: Date()))
            if action == .quote {
                onQuote(BookQuote(book: book, link: BookLink(bookID: book.id, start: start, end: end), text: text,
                                  chapter: book.chapters[start.chapter].title, sourcePage: book.source == .pdf ? book.sourcePage(at: start) : nil))
            }
        }
        persist()
        rebuild()
    }

    private func persist() {
        if let book, let position = state.position {
            if progressIndex == nil { progressIndex = BookProgress(book) }
            if let fraction = progressIndex?.fraction(at: position, in: book) { state.progress = fraction }
        }
        do { try library.saveState(state, for: bookID) } catch { message = "Your place and marks could not be saved." }
    }
}

private struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) { configuration.title; configuration.icon }
    }
}

// MARK: - Typography

struct BookTypographySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var typography: BookTypography
    let fontsRoot: URL
    @Binding var markColor: String
    let colors: [String]
    let apply: (BookTypography, Bool) -> Void
    @State private var families: [String] = []
    @State private var importing = false
    @State private var message = ""

    init(typography: BookTypography, fontsRoot: URL, markColor: Binding<String>, colors: [String], apply: @escaping (BookTypography, Bool) -> Void) {
        _typography = State(initialValue: typography)
        self.fontsRoot = fontsRoot
        _markColor = markColor
        self.colors = colors
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("The old practitioners kept their books in two hands: one for what was received, one for what was tried.")
                        .font(Font(BookFonts.font(typography.family, size: CGFloat(typography.size)) as CTFont))
                        .lineSpacing(CGFloat(typography.size * (typography.lineSpacing - 1)))
                                                .foregroundStyle(Color(uiColor: BookTheme.colors(typography.theme).text))
                        .padding(.vertical, 12).padding(.horizontal, CGFloat(min(typography.margin, 40)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .listRowBackground(Color(uiColor: BookTheme.colors(typography.theme).background))
                }
                Section("Font") {
                    Picker("Family", selection: $typography.family) {
                        ForEach(families, id: \.self) { Text($0).font(Font(BookFonts.font($0, size: 17) as CTFont)).tag($0) }
                    }.pickerStyle(.navigationLink)
                    Button("Add your own font…", systemImage: "plus") { importing = true }
                    if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
                }
                Section("Text") {
                    LabeledContent("Size \(Int(typography.size))") {
                        Slider(value: $typography.size, in: 12...36, step: 1).frame(maxWidth: 260)
                    }
                    LabeledContent("Line spacing") {
                        Slider(value: $typography.lineSpacing, in: 1.0...2.2, step: 0.05).frame(maxWidth: 260)
                    }
                    LabeledContent("Margins") {
                        Slider(value: $typography.margin, in: 8...120, step: 4).frame(maxWidth: 260)
                    }
                    Toggle("Justify", isOn: $typography.justified)
                }
                Section("Page") {
                    Picker("Colour", selection: $typography.theme) {
                        Text("Paper").tag(BookTypography.Theme.paper)
                        Text("White").tag(BookTypography.Theme.white)
                        Text("Sepia").tag(BookTypography.Theme.sepia)
                        Text("Night").tag(BookTypography.Theme.night)
                    }.pickerStyle(.segmented)
                }
                Section("Highlighter") {
                    HStack(spacing: 14) {
                        ForEach(colors, id: \.self) { hex in
                            Button { markColor = hex } label: {
                                Circle().fill(Color(uiColor: BookTheme.color(hex: hex)))
                                    .frame(width: 32, height: 32)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(markColor == hex ? 0.8 : 0.15), lineWidth: markColor == hex ? 2 : 1))
                            }.buttonStyle(.plain).accessibilityLabel("Highlight colour \(hex)")
                        }
                    }
                }
                Section {
                    Button("Use for every book") { apply(typography, true); dismiss() }
                }
            }
            .navigationTitle("Text and font")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { apply(typography, false); dismiss() } }
            }
            .onAppear { BookFonts.registerAll(fontsRoot); families = BookFonts.available(fontsRoot) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.font]) { result in
                do {
                    let url = try result.get()
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let added = try BookFonts.importFont(url, root: fontsRoot)
                    families = BookFonts.available(fontsRoot)
                    if let first = added.first { typography.family = first }
                    message = "Added \(added.joined(separator: ", "))."
                } catch {
                    message = "That file is not a font Grimoire can use. Choose a .ttf or .otf file."
                }
            }
        }
    }
}
