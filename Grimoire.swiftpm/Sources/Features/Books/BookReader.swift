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

    /// Reads every line of the PDF with its font, and its pictures, then rebuilds paragraphs
    /// and headings. Symbols no font can show are drawn from the page (E16).
    static func pdf(_ data: Data, title fallback: String) throws -> (book: ReflowBook, images: [String: Data]) {
        guard data.count <= 300_000_000 else { throw Failure.tooLarge }
        guard let pdf = PDFDocument(data: data) else { throw Failure.invalid }
        guard !pdf.isLocked else { throw Failure.locked }
        guard pdf.pageCount > 0 else { throw Failure.invalid }
        guard pdf.pageCount <= 3000 else { throw Failure.tooLarge }
        var lines: [PDFTextLine] = []
        var figures: [PDFFigure] = []
        var pictures: [String: Data] = [:]
        var drawn: [Data: String] = [:]
        var bytes = 0
        let coverage = PDFPictures.Coverage()
        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index) else { continue }
            let box = page.bounds(for: .cropBox)
            var pageLines: [PDFTextLine] = []
            if let selection = page.selection(for: box) {
                let pageText = page.string as NSString?
                for line in selection.selectionsByLine() {
                    guard let raw = line.string, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                    let shown = PDFPictures.symbols(in: line, text: raw, page: page, pageText: pageText, coverage: coverage,
                                                    pictures: &pictures, drawn: &drawn, bytes: &bytes)
                    let text = shown.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { continue }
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
                    var made = PDFTextLine(text: text, size: size, bold: bold, italic: italic,
                                           x: Double(rect.minX - box.minX), y: Double(box.maxY - rect.maxY), width: Double(rect.width),
                                           page: index, pageWidth: Double(box.width), pageHeight: Double(box.height))
                    made.images = shown.images
                    pageLines.append(made)
                }
            }
            lines += pageLines
            figures += PDFPictures.figures(on: page, index: index, box: box, pictures: &pictures, bytes: &bytes) {
                PDFReflow.keptFigures($0, lines: pageLines)
            }
        }
        guard lines.reduce(0, { $0 + $1.text.count }) >= 200 else { throw Failure.noText }
        let attributes = pdf.documentAttributes ?? [:]
        let named = (attributes[PDFDocumentAttribute.titleAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (named?.isEmpty == false ? named! : fallback)
        let author = (attributes[PDFDocumentAttribute.authorAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let book = ReflowBook(title: String(title.prefix(300)), author: author?.isEmpty == false ? String(author!.prefix(200)) : nil,
                              source: .pdf, chapters: PDFReflow.chapters(from: lines, figures: figures, title: title))
        guard book.valid else { throw Failure.noText }
        // Only the pictures the book still shows: logos and page backgrounds were left out.
        var used = Set<String>()
        for chapter in book.chapters {
            for block in chapter.blocks {
                if let name = block.image { used.insert(name) }
                for run in block.runs { if let name = run.image { used.insert(name) } }
            }
        }
        return (book, pictures.filter { used.contains($0.key) })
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

    /// Small capitals for lowercase letters, where the font has them (E13).
    /// Old-style numbers, which sit among lower-case letters like an old book's (E16).
    static func oldStyle(_ font: UIFont) -> UIFont {
        // Number case type 21, lower-case numbers selector 0, from the font feature registry.
        let settings: [[UIFontDescriptor.FeatureKey: Int]] = [[.type: 21, .selector: 0]]
        var attributes = font.fontDescriptor.fontAttributes
        let existing = attributes[.featureSettings] as? [[UIFontDescriptor.FeatureKey: Int]] ?? []
        attributes[.featureSettings] = existing + settings
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: font.pointSize)
    }

    static func smallCaps(_ font: UIFont) -> UIFont {
        // Lower case type 37, small caps selector 1, from the font feature registry.
        let settings: [[UIFontDescriptor.FeatureKey: Int]] = [[.type: 37, .selector: 1]]
        let descriptor = font.fontDescriptor.addingAttributes([.featureSettings: settings])
        return UIFont(descriptor: descriptor, size: font.pointSize)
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
    /// Opens the note a quoted passage was sent to, on the notes beside the book.
    var onOpenNote: ((BookLink) -> Void)? = nil
    /// A quoted passage came into view, so the notes beside the book can turn to its note.
    var onQuoteInView: ((BookLink) -> Void)? = nil

    @AppStorage("grimoire.book.typography") private var defaultTypographyJSON = ""
    @AppStorage("grimoire.book.paged") private var paged = true
    @AppStorage("grimoire.book.turn") private var turnStyle = "slide"
    @AppStorage("grimoire.book.tapForward") private var tapForward = false
    @AppStorage("grimoire.book.autoHide") private var autoHide = true
    /// The reading speed learned across books, for a book read for the first time.
    @AppStorage("grimoire.book.pace") private var savedPace = 0.0
    @AppStorage("grimoire.book.markColor") private var markColor = "#F3E2A6"
    @State private var book: ReflowBook?
    /// The quoted passage last reported in view, so a page turn within it reports nothing.
    @State private var quoteInView: UUID?
    @State private var state = BookState()
    @State private var chapter = 0
    @State private var layout: BookTextLayout?
    @State private var layoutKey = ""
    @State private var area = CGSize(width: 600, height: 800)
    @State private var target: BookTarget?
    @State private var originalPage = 1
    @State private var originalSelection: OriginalSelection?
    @State private var showingType = false
    @State private var showingMarks = false
    @State private var showingContents = false
    @State private var pageNumber = 1
    @State private var pageCount = 1
    /// The whole book's pages at the size and type being read (E16), and the count under way.
    @State private var pageMap: BookPageMap?
    @State private var pageArea = CGSize.zero
    @State private var counting: Task<Void, Never>?
    @State private var countingKey: String?
    @State private var pageField = ""
    @FocusState private var pageFieldFocused: Bool
    @State private var showingSearch = false
    @State private var searchText = ""
    @State private var searchHits: [BookSearchHit] = []
    @State private var searching = false
    @State private var message = ""
    @State private var progressIndex: BookProgress?
    @State private var contents: [BookContentsEntry] = []
    @State private var chromeHidden = false
    @State private var trail = BookTrail()
    @State private var pace = ReadingPace()
    @State private var paceMark: PaceMark?
    @State private var scrubbing: Double?
    @State private var note: BookNotePopup?
    @State private var picture: BookPicture?
    @State private var resume: String?
    @State private var refreshing = false
    @State private var askingReread = false
    /// The paper theme, for the notes notebook beside the book (E16).
    @AppStorage("grimoire.reading.paper") private var readingPaper = ""
    @State private var working = false
    @State private var images = BookImageCache()
    /// The highlight whose note is being written.
    @State private var editingNote: BookAnnotation?
    /// An export written to a file, being shared.
    @State private var shareFile: SharedFile?
    @State private var importingMarks = false

    static let highlightColors = BookMarkColors.hexes
    static let quoteColor = BookMarkColors.quote
    /// Space kept for the header and the footer over the text, which runs under them.
    static let headerHeight: CGFloat = 52
    static let footerHeight: CGFloat = 64

    /// Where reading was, and when, to learn the reading pace.
    private struct PaceMark {
        var characters: Int
        var time: Date
    }

    private var defaultTypography: BookTypography {
        (try? JSONDecoder().decode(BookTypography.self, from: Data(defaultTypographyJSON.utf8))).flatMap { $0.valid ? $0 : nil } ?? BookTypography()
    }
    private var typography: BookTypography { state.typography ?? defaultTypography }
    private var hasOriginal: Bool { book?.source == .pdf && FileManager.default.fileExists(atPath: library.originalURL(bookID).path) }
    private var showsOriginal: Bool { hasOriginal && state.showsOriginal == true }
    private var themeColors: BookTheme.Colors { BookTheme.colors(typography.theme) }

    /// Side margins of the scrolling text, wider on a wide screen when the line length is limited.
    private var margin: CGFloat {
        CGFloat(BookTypesetting.margin(width: Double(area.width), size: typography.size, characters: typography.lineLength, margin: typography.margin))
    }

    /// The width text is set in, for pictures and table columns.
    private var textWidth: CGFloat {
        if paged {
            let automatic = area.width > area.height && area.width >= 900
            let two = typography.columns.map { $0 == 2 && area.width >= 600 } ?? automatic
            let page = two ? area.width / 2 : area.width
            let base = two ? min(typography.margin, 72) : typography.margin
            let side = BookTypesetting.margin(width: Double(page), size: typography.size, characters: typography.lineLength, margin: base)
            return max(100, page - CGFloat(side) * 2 - 10)
        }
        return max(100, area.width - margin * 2 - 10)
    }

    private var place: BookPosition { state.position ?? BookPosition(chapter: chapter, block: 0, offset: 0) }
    private var readCharacters: Int {
        guard let book, let progressIndex else { return 0 }
        return progressIndex.characters(at: place, in: book)
    }
    private var fraction: Double {
        guard let progressIndex, progressIndex.total > 0 else { return 0 }
        return min(1, Double(readCharacters) / Double(progressIndex.total))
    }
    private var leftInChapter: Int {
        guard let progressIndex, progressIndex.chapterStarts.indices.contains(place.chapter) else { return 0 }
        return max(0, progressIndex.chapterStarts[place.chapter] + progressIndex.chapterLength(place.chapter) - readCharacters)
    }
    private var leftInBook: Int { max(0, (progressIndex?.total ?? 0) - readCharacters) }
    private var bookmarked: Bool { BookBookmarks.at(place, in: state.bookmarks ?? []) != nil }
    private var percent: String { "\(Int((fraction * 100).rounded()))%" }
    private var chapterTimeLeft: String { ReadingPace.label(minutes: pace.minutes(for: leftInChapter)) }
    private var bookTimeLeft: String { ReadingPace.label(minutes: pace.minutes(for: leftInBook)) }

    var body: some View {
        page
            .sheet(isPresented: $showingType) {
                BookTypographySheet(typography: typography, fontsRoot: fontsRoot,
                                    markColor: $markColor, colors: Self.highlightColors,
                                    ownSettings: state.typography != nil) { updated, scope in
                    switch scope {
                    case .thisBook:
                        state.typography = updated
                    case .allBooks:
                        // Every book without its own settings follows these, and so does this one now.
                        if let data = try? JSONEncoder().encode(updated) { defaultTypographyJSON = String(decoding: data, as: UTF8.self) }
                        state.typography = nil
                    case .followAllBooks:
                        state.typography = nil
                    }
                    persist(); rebuild()
                }
            }
            .sheet(isPresented: $showingMarks) { marksSheet }
            .sheet(isPresented: $showingSearch) { searchSheet }
            .sheet(isPresented: $showingContents) { contentsSheet }
            .sheet(item: $note) { popup in noteSheet(popup) }
            .fullScreenCover(item: $picture) { shown in
                BookPictureViewer(image: library.imageURL(bookID, shown.name).flatMap { UIImage(contentsOfFile: $0.path) }) { picture = nil }
            }
            .fileImporter(isPresented: $refreshing, allowedContentTypes: [.epub]) { result in refresh(result) }
            .onReceive(NotificationCenter.default.publisher(for: .grimoireQuoteDropped)) { note in
                if let link = note.userInfo?["link"] as? BookLink { quoteDropped(link) }
            }
            .onChange(of: typography.theme, initial: true) { _, theme in readingPaper = theme.rawValue }
            .confirmationDialog("Read the PDF again?", isPresented: $askingReread, titleVisibility: .visible) {
                Button("Read again") { rereadPDF() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The book is made again from its PDF with the newest reader, with its pictures and symbols. Your highlights, notes, bookmarks and place are kept.")
            }
            .alert("Book", isPresented: Binding(get: { book != nil && !message.isEmpty }, set: { if !$0 { message = "" } })) {
                Button("OK") { message = "" }
            } message: { Text(message) }
            .task(id: bookID) { load() }
            .onChange(of: jump) { _, link in if let link { go(to: link.start, remember: true); jump = nil } }
            .onChange(of: showsOriginal) { _, _ in originalSelection = nil }
    }

    /// The text fills the pane; the header and footer float over it and can be hidden (E13).
    private var page: some View {
        GeometryReader { geometry in
            reading
                .onAppear { area = geometry.size; rebuild() }
                .onChange(of: geometry.size) { _, value in
                    let widthChanged = abs(value.width - area.width) > 1
                    area = value
                    if widthChanged { rebuild() }
                }
        }
        // The keyboard (Go to page, search, notes beside the book) must not shrink the book:
        // re-measuring threw away the page count and the Go to page field with it (E16).
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .padding(.top, showsOriginal || book == nil ? Self.headerHeight + 1 : 0)
        .overlay(alignment: .top) {
            VStack(spacing: 0) {
                if !chromeHidden || showsOriginal || book == nil {
                    VStack(spacing: 0) { header; hairline }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let resume, !showsOriginal { resumeBanner(resume) }
            }
        }
        .overlay(alignment: .topTrailing) {
            if chromeHidden && bookmarked && !showsOriginal { ribbon }
        }
        .overlay(alignment: .bottom) {
            if book != nil && !showsOriginal {
                if chromeHidden { quietProgress } else { footer.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
        }
        .overlay {
            if working {
                ProgressView("Refreshing the book…")
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            }
        }
        .background(Color(uiColor: themeColors.background))
        .persistentSystemOverlays(chromeHidden ? .hidden : .automatic)
        .animation(.easeInOut(duration: 0.22), value: chromeHidden)
        .animation(.easeInOut(duration: 0.22), value: resume)
    }

    @ViewBuilder private var reading: some View {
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
                          hasMark: { hasMark(in: $0) }, onMark: mark, isQuoted: { isQuoted($0) }, onScroll: scrolled,
                          onPage: { pageNumber = $0; pageCount = $1 }, onPastEnd: turnChapter,
                          turnStyle: turnStyle, tapForward: tapForward,
                          onLink: { follow($0) }, onTap: { toggleChrome() }, onReading: { readingMoved() },
                          onPageSize: { size in
                              guard size != pageArea else { return }
                              pageArea = size
                              countPages()
                          },
                          furniture: typography.oldBook == true
                              ? PagedBookView.Furniture(title: book?.title ?? "", chapter: chapterTitle(chapter),
                                                        firstPage: pageMap?.firstPage(ofChapter: chapter),
                                                        family: typography.family, color: themeColors.secondary)
                              : nil,
                          edgeProgress: typography.oldBook == true ? fraction : nil,
                          quoteForDrag: onOpenNote == nil ? nil : { dragQuote($0) },
                          onVisible: { visibleChanged($0) })
        } else if let layout {
            BookTextView(layout: layout, key: layoutKey, typography: typography, margin: margin, target: target,
                         hasMark: { hasMark(in: $0) }, onMark: mark, isQuoted: { isQuoted($0) }, onScroll: scrolled,
                         onLink: { follow($0) }, onTap: { toggleChrome() }, onReading: { readingMoved() },
                         quoteForDrag: onOpenNote == nil ? nil : { dragQuote($0) },
                         onVisible: { visibleChanged($0) })
        }
    }

    /// The header fits any width (E16): in a narrow pane the layout switch and the marks list
    /// move into More, so nothing is pushed off the edges. It sits on the book's own paper,
    /// with the way out on the left and quiet icons in the page's second colour (E17).
    private var header: some View {
        let wide = area.width >= 640
        return HStack(spacing: 2) {
            Button(action: onClose) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                .accessibilityLabel("Close book")
            VStack(alignment: .leading, spacing: 1) {
                Text(book?.title ?? "Book").font(.subheadline.weight(.semibold)).lineLimit(1)
                    .foregroundStyle(Color(uiColor: themeColors.text))
                Text(subtitle).font(.caption).foregroundStyle(Color(uiColor: themeColors.secondary)).lineLimit(1)
                    .accessibilityIdentifier("Reader chapter")
            }
            .layoutPriority(1)
            .frame(minWidth: 60, alignment: .leading)
            Spacer(minLength: 8)
            if hasOriginal && wide {
                Picker("Layout", selection: Binding(get: { showsOriginal }, set: switchLayout)) {
                    Text("Reflowed").tag(false)
                    Text("Original").tag(true)
                }.pickerStyle(.segmented).frame(width: 190)
            }
            if let book {
                Button { showingContents = true } label: { Image(systemName: "list.bullet").frame(width: 44, height: 44) }
                    .accessibilityLabel("Contents")
                Button { showingSearch = true } label: { Image(systemName: "magnifyingglass").frame(width: 44, height: 44) }
                    .accessibilityLabel("Search in book")
                    .keyboardShortcut("f", modifiers: .command)
                if wide {
                    Button { showingMarks = true } label: { Image(systemName: "highlighter").frame(width: 44, height: 44) }
                        .accessibilityLabel("Highlights and bookmarks")
                }
                if !showsOriginal {
                    Button { showingType = true } label: { Image(systemName: "textformat.size").frame(width: 44, height: 44) }
                        .accessibilityLabel("Text and font")
                    Button { toggleBookmark() } label: {
                        Image(systemName: bookmarked ? "bookmark.fill" : "bookmark").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(bookmarked ? "Remove bookmark" : "Add bookmark")
                    .keyboardShortcut("d", modifiers: .command)
                }
                if !showsOriginal || !wide {
                    Menu {
                        if hasOriginal && !wide {
                            Picker("Layout", selection: Binding(get: { showsOriginal }, set: switchLayout)) {
                                Label("Reflowed", systemImage: "text.alignleft").tag(false)
                                Label("Original", systemImage: "doc.richtext").tag(true)
                            }
                        }
                        if !wide {
                            Button { showingMarks = true } label: { Label("Highlights and bookmarks", systemImage: "highlighter") }
                        }
                        if !showsOriginal {
                            Divider()
                            Button { togglePaged() } label: {
                                Label(paged ? "Scroll the text" : "Read page by page", systemImage: paged ? "scroll" : "book.pages")
                            }
                            Button { chromeHidden = true } label: {
                                Label("Hide controls", systemImage: "arrow.up.left.and.arrow.down.right")
                            }
                            if book.source == .epub {
                                Divider()
                                Button { refreshing = true } label: {
                                    Label("Refresh from the original file…", systemImage: "arrow.triangle.2.circlepath")
                                }
                            } else if book.source == .pdf && FileManager.default.fileExists(atPath: library.originalURL(bookID).path) {
                                Divider()
                                Button { askingReread = true } label: {
                                    Label("Read the PDF again…", systemImage: "arrow.triangle.2.circlepath")
                                }
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }
                        .accessibilityLabel("More")
                }
            }
        }
        .tint(Color(uiColor: themeColors.secondary))
        .padding(.horizontal, 6)
        .frame(height: Self.headerHeight)
        .background(Color(uiColor: themeColors.background))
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
        return title.isEmpty ? "Chapter \(chapter + 1) of \(book.chapters.count)" : title
    }

    /// The page being read in the whole book, once its pages are counted.
    private var bookPage: (number: Int, count: Int)? {
        guard paged, let pageMap, let first = pageMap.firstPage(ofChapter: chapter) else { return nil }
        return (min(pageMap.count, first + pageNumber - 1), pageMap.count)
    }

    private var pageText: String {
        if let bookPage { return "page \(bookPage.number) of \(bookPage.count)" }
        return "page \(pageNumber) of \(pageCount) in chapter"
    }

    /// Where you are and how long the chapter has left; the rest is in the scrubber and
    /// VoiceOver (E17: two facts, not four).
    private var progressLine: String {
        let place = paged ? pageText : percent
        return place.prefix(1).uppercased() + place.dropFirst() + "  ·  \(chapterTimeLeft) left in chapter"
    }

    private var footer: some View {
        VStack(spacing: 6) {
            if let scrubbing { scrubPreview(scrubbing) }
            VStack(spacing: 2) {
                HStack(spacing: 8) {
                    Button { go(to: BookPosition(chapter: chapter - 1, block: 0, offset: 0), remember: true) } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 40)
                    }
                    .disabled(chapter == 0)
                    .accessibilityLabel("Previous chapter")
                    if trail.last != nil {
                        Button { goBack() } label: {
                            Label("Back", systemImage: "arrow.uturn.backward").font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .accessibilityLabel("Back to where you were")
                    }
                    Slider(value: Binding(get: { scrubbing ?? fraction }, set: { scrubbing = $0 }), in: 0...1,
                           onEditingChanged: { editing in
                               if !editing, let chosen = scrubbing { scrubbing = nil; scrub(to: chosen) }
                           })
                        .tint(Color(uiColor: themeColors.text).opacity(0.55))
                        .accessibilityLabel("Place in book")
                        .accessibilityValue("\(percent), \(bookTimeLeft) left in book")
                    Button { go(to: BookPosition(chapter: chapter + 1, block: 0, offset: 0), remember: true) } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 40)
                    }
                    .disabled(chapter + 1 >= (book?.chapters.count ?? 0))
                    .accessibilityLabel("Next chapter")
                }
                Text(progressLine)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color(uiColor: themeColors.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .tint(Color(uiColor: themeColors.secondary))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .frame(height: Self.footerHeight)
            .background(Color(uiColor: themeColors.background))
            .overlay(alignment: .top) { hairline }
        }
    }

    /// A rule in the page's own colour instead of a grey divider (E17).
    private var hairline: some View {
        Rectangle().fill(Color(uiColor: themeColors.secondary).opacity(0.2)).frame(height: 0.5)
    }

    /// While dragging the scrubber: the chapter at that place.
    private func scrubPreview(_ chosen: Double) -> some View {
        var title = ""
        var placeText = "\(Int((chosen * 100).rounded()))%"
        if let book, let progressIndex {
            let p = progressIndex.position(atFraction: chosen, in: book)
            if book.chapters.indices.contains(p.chapter) { title = book.chapters[p.chapter].title }
            if paged, let pageMap { placeText = "page \(pageMap.page(of: p)) · " + placeText }
        }
        return VStack(spacing: 2) {
            Text(title).font(.callout.weight(.semibold)).lineLimit(1)
            Text(placeText).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .padding(.horizontal, 20)
    }

    /// With the controls hidden: a thin line of progress and the time left.
    private var quietProgress: some View {
        VStack(spacing: 4) {
            Text(paged ? "\(chapterTimeLeft) left in chapter · \(pageText)" : "\(chapterTimeLeft) left in chapter · \(percent)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Color(uiColor: themeColors.secondary))
                .lineLimit(1)
            GeometryReader { bar in
                Capsule().fill(Color(uiColor: themeColors.secondary).opacity(0.22))
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color(uiColor: themeColors.secondary).opacity(0.7)).frame(width: bar.size.width * fraction)
                    }
            }
            .frame(height: 2)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) read, \(chapterTimeLeft) left in chapter")
    }

    private var ribbon: some View {
        Image(systemName: "bookmark.fill")
            .font(.title2)
            .foregroundStyle(ReleaseAppearance.accent)
            .padding(.trailing, 24)
            .offset(y: -4)
            .allowsHitTesting(false)
            .accessibilityLabel("Bookmarked")
    }

    /// "You were here": the sentence where reading stopped, when coming back to the book (E13).
    private func resumeBanner(_ sentence: String) -> some View {
        Button { resume = nil } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label("You were here", systemImage: "bookmark").font(.caption.weight(.semibold)).foregroundStyle(ReleaseAppearance.accent)
                Text(sentence).font(.callout).italic().lineLimit(3).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .transition(.move(edge: .top).combined(with: .opacity))
        .accessibilityHint("Hides this reminder")
        .task {
            try? await Task.sleep(nanoseconds: 9_000_000_000)
            guard !Task.isCancelled else { return }
            resume = nil
        }
    }

    // MARK: Sheets

    private var contentsSheet: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(contents.indices, id: \.self) { i in contentsRow(i) }
                }
                .listStyle(.plain)
                // Go to page sits above the list, in the sheet itself: an alert over the sheet
                // did not take the typed page, and in a list row the Go button took the row's taps (E16).
                .safeAreaInset(edge: .top, spacing: 0) {
                    if paged, let pageMap {
                        HStack(spacing: 10) {
                            Text("Go to page")
                                .onTapGesture { pageFieldFocused = true }
                            TextField(bookPage.map { String($0.number) } ?? "Page", text: $pageField)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.center)
                                .frame(width: 80)
                                .focused($pageFieldFocused)
                                .accessibilityLabel("Page")
                                .onSubmit(goToTypedPage)
                            Text("of \(pageMap.count)").foregroundStyle(.secondary).monospacedDigit()
                            Spacer(minLength: 8)
                            Button("Go", action: goToTypedPage)
                                .buttonStyle(.borderedProminent)
                                .disabled(typedPage == nil)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.bar)
                        .overlay(alignment: .bottom) { Divider() }
                    }
                }
                .onAppear {
                    pageField = ""
                    if let current = currentEntry { proxy.scrollTo(current, anchor: .center) }
                }
            }
            .navigationTitle("Contents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showingContents = false } }
            }
        }
    }

    /// The page typed in Contents, when the book has it.
    private var typedPage: BookPosition? {
        guard let n = Int(pageField.trimmingCharacters(in: .whitespaces)), let pageMap, (1...pageMap.count).contains(n) else { return nil }
        return pageMap.start(ofPage: n)
    }

    private func goToTypedPage() {
        guard let p = typedPage else { return }
        pageField = ""
        showingContents = false
        go(to: p, remember: true)
    }

    private var currentEntry: Int? { BookContents.current(contents, at: place) }

    private func contentsRow(_ i: Int) -> some View {
        let entry = contents[i]
        let current = i == currentEntry
        return Button {
            showingContents = false
            go(to: entry.position, remember: true)
        } label: {
            HStack(spacing: 10) {
                Text(entry.title)
                    .font(entry.level == 1 ? Font.body.weight(current ? .semibold : .regular) : Font.callout)
                    .foregroundStyle(entry.level == 1 ? Color.primary : Color.secondary)
                    .lineLimit(2)
                    .padding(.leading, CGFloat(entry.level - 1) * 18)
                Spacer(minLength: 8)
                if entry.level == 1 { chapterRead(entry.position.chapter) }
                if paged, let pageMap {
                    Text("\(pageMap.page(of: entry.position))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("page \(pageMap.page(of: entry.position))")
                }
                if current {
                    Image(systemName: "location.fill").font(.caption).foregroundStyle(ReleaseAppearance.accent)
                        .accessibilityLabel("You are here")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(i)
    }

    /// How much of a chapter has been read: a tick when finished.
    @ViewBuilder private func chapterRead(_ c: Int) -> some View {
        if let book, let progressIndex {
            let read = progressIndex.chapterRead(c, furthest: state.furthest, in: book)
            if read >= 0.98 {
                Image(systemName: "checkmark").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Read")
            } else if read >= 0.01 {
                Text("\(Int((read * 100).rounded()))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    private func noteSheet(_ popup: BookNotePopup) -> some View {
        NavigationStack {
            ScrollView {
                Text(popup.text)
                    .font(Font(BookFonts.font(typography.family, size: CGFloat(max(15, typography.size - 2))) as CTFont))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .navigationTitle("Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { note = nil } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Go to note") {
                        let p = popup.position
                        note = nil
                        go(to: p, remember: true)
                    }
                }
            }
        }
        .presentationDetents([.fraction(0.35), .large])
    }

    private func chapterTitle(_ c: Int) -> String {
        guard let book, book.chapters.indices.contains(c) else { return "" }
        return book.chapters[c].title
    }

    private var marksSheet: some View {
        NavigationStack {
            List {
                if let bookmarks = state.bookmarks, !bookmarks.isEmpty {
                    Section("Bookmarks") {
                        ForEach(bookmarks) { mark in
                            Button {
                                showingMarks = false
                                go(to: mark.position, remember: true)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Label {
                                        Text(mark.excerpt.isEmpty ? "Bookmark" : mark.excerpt).lineLimit(2)
                                    } icon: {
                                        Image(systemName: "bookmark.fill").foregroundStyle(ReleaseAppearance.accent)
                                    }
                                    Text(chapterTitle(mark.position.chapter)).font(.caption).foregroundStyle(.secondary)
                                }
                            }.buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            var kept = state.bookmarks ?? []
                            kept.remove(atOffsets: offsets)
                            state.bookmarks = kept.isEmpty ? nil : kept
                            persist()
                        }
                    }
                }
                Section {
                    if state.annotations.isEmpty && state.bookmarks?.isEmpty == false {
                        Text("Select text to highlight, underline or quote it to your notes.").foregroundStyle(.secondary)
                    }
                    ForEach(state.annotations.sorted { $0.start < $1.start }) { mark in
                        Button {
                            showingMarks = false
                            go(to: mark.start, remember: true)
                        } label: {
                            markRow(mark)
                        }.buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let sorted = state.annotations.sorted { $0.start < $1.start }
                        let ids = Set(offsets.map { sorted[$0].id })
                        state.annotations.removeAll { ids.contains($0.id) }
                        persist(); rebuild()
                    }
                } header: {
                    if state.bookmarks?.isEmpty == false { Text("Highlights") }
                }
                if let orphans = state.orphans, !orphans.isEmpty {
                    Section {
                        ForEach(orphans) { mark in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(mark.excerpt).lineLimit(4).foregroundStyle(.secondary)
                                if let text = mark.note, !text.isEmpty { Text(text).font(.callout).lineLimit(3) }
                                HStack {
                                    Button("Copy text", systemImage: "doc.on.doc") { UIPasteboard.general.string = mark.excerpt }
                                    Button("Remove", systemImage: "trash", role: .destructive) { removeOrphans([mark.id]) }
                                }
                                .font(.caption).buttonStyle(.bordered)
                            }
                            .accessibilityElement(children: .contain)
                        }
                        .onDelete { offsets in removeOrphans(Set(offsets.map { orphans[$0].id })) }
                    } header: {
                        Text("Unanchored · \(orphans.count)")
                    } footer: {
                        Text("The book's text changed and these passages could not be found in it. They are kept here rather than attached to similar words elsewhere. Copy a passage to find and mark it again, or remove it.")
                    }
                }
            }
            .overlay {
                if state.annotations.isEmpty && (state.bookmarks ?? []).isEmpty && (state.orphans ?? []).isEmpty {
                    ContentUnavailableView("No highlights yet", systemImage: "highlighter",
                                           description: Text("Select text in the book to highlight, underline or quote it to your notes. Bookmarks you add are listed here too."))
                }
            }
            .navigationTitle("Highlights and bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showingMarks = false } }
                ToolbarItem(placement: .primaryAction) {
                    if let book { exportMenu(book) }
                }
            }
            .sheet(item: $editingNote) { mark in noteEditor(mark) }
            .sheet(item: $shareFile) { file in ShareFileSheet(url: file.url).ignoresSafeArea() }
            .fileImporter(isPresented: $importingMarks, allowedContentTypes: [.json]) { result in importMarks(result) }
        }
    }

    /// A highlight in the list: its words in its colour, its note, and where it is.
    private func markRow(_ mark: BookAnnotation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(mark.excerpt)
                .underline(mark.style == .underline, color: Color(uiColor: BookTheme.color(hex: mark.colorHex)))
                .lineLimit(3)
                .padding(.horizontal, 4)
                .background(mark.style == .highlight ? Color(uiColor: BookTheme.color(hex: mark.colorHex)).opacity(0.5) : Color.clear)
            if let text = mark.note, !text.isEmpty {
                Text(text).font(.callout).lineLimit(4).padding(.leading, 4)
            }
            HStack {
                Text(chapterTitle(mark.start.chapter)).font(.caption).foregroundStyle(.secondary)
                if mark.anchor == .fuzzy {
                    Label("Text changed since marked", systemImage: "arrow.triangle.branch")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    editingNote = mark
                } label: {
                    Label(mark.note?.isEmpty == false ? "Edit note" : "Add note", systemImage: "square.and.pencil").font(.caption)
                }
                .buttonStyle(.bordered)
                if mark.colorHex == Self.quoteColor && onOpenNote != nil {
                    Button {
                        showingMarks = false
                        openNote(mark)
                    } label: {
                        Label("Open note", systemImage: "note.text").font(.caption)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func exportMenu(_ book: ReflowBook) -> some View {
        let empty = state.annotations.isEmpty && (state.orphans ?? []).isEmpty
        return Menu {
            Section("Export highlights and notes") {
                ForEach(BookHighlightsExport.Format.allCases) { format in
                    Button(format.title, systemImage: format == .json ? "curlybraces" : format == .csv ? "tablecells" : "doc.plaintext") {
                        export(format, book: book)
                    }
                    .disabled(empty)
                }
            }
            if let onNotesPages, !state.annotations.isEmpty {
                Button("Add as notes pages", systemImage: "doc.text") {
                    showingMarks = false
                    let entries = BookNotesExport.entries(book: book, annotations: state.annotations, quoteColor: Self.quoteColor)
                    onNotesPages(book.title, BookNotesExport.notePages(book: book, entries: entries))
                }
            }
            Button("Import highlights (JSON)…", systemImage: "square.and.arrow.down") { importingMarks = true }
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
    }

    private func export(_ format: BookHighlightsExport.Format, book: ReflowBook) {
        let data = BookHighlightsExport.data(format, book: book, marks: state.annotations, orphans: state.orphans ?? [])
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Highlights", isDirectory: true)
        let url = folder.appendingPathComponent(BookHighlightsExport.fileName(book, format))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            shareFile = SharedFile(url: url)
        } catch {
            message = "The highlights could not be written for sharing. \(error.localizedDescription)"
        }
    }

    /// Highlights from a JSON export, of this book or another copy of it, found in this book's text.
    private func importMarks(_ result: Result<URL, Error>) {
        guard let book, case .success(let url) = result else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        let data = try? Data(contentsOf: url)
        if accessed { url.stopAccessingSecurityScopedResource() }
        guard let data else { message = "That file could not be read."; return }
        do {
            let read = try BookHighlightsExport.read(data)
            let merged = BookHighlightsExport.merge(read.marks, into: state, book: book)
            state = merged.state
            persist(); rebuild()
            var told = "Added \(merged.added) highlight\(merged.added == 1 ? "" : "s")"
            if read.bookID != book.id && read.title != book.title { told += " from “\(read.title)”" }
            told += merged.orphaned > 0 ? ". \(merged.orphaned) could not be found in this book and are listed under Unanchored." : "."
            message = told
        } catch {
            message = error.localizedDescription
        }
    }

    private func removeOrphans(_ ids: Set<UUID>) {
        let kept = (state.orphans ?? []).filter { !ids.contains($0.id) }
        state.orphans = kept.isEmpty ? nil : kept
        persist()
    }

    private func noteEditor(_ mark: BookAnnotation) -> some View {
        BookNoteEditor(excerpt: mark.excerpt, note: mark.note ?? "") { text in
            guard let i = state.annotations.firstIndex(where: { $0.id == mark.id }) else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            state.annotations[i].note = trimmed.isEmpty ? nil : String(trimmed.prefix(BookAnnotation.maxNote))
            state.annotations[i].modified = Date()
            persist()
        }
    }

    private var searchSheet: some View {
        NavigationStack {
            List {
                if searchText.trimmingCharacters(in: .whitespaces).count < 2 || (searchHits.isEmpty && !searching) {
                    EmptyView() // The empty state over the list says why.
                } else if searching && searchHits.isEmpty {
                    HStack { ProgressView(); Text("Searching…").foregroundStyle(.secondary) }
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
            .overlay {
                if searchText.trimmingCharacters(in: .whitespaces).count < 2 {
                    ContentUnavailableView("Search this book", systemImage: "magnifyingglass",
                                           description: Text("Type at least two letters. Case and accents are ignored."))
                } else if searchHits.isEmpty && !searching {
                    ContentUnavailableView.search(text: searchText)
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
        go(to: hit.start, remember: true)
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
        // Marks made before their surroundings were kept get them now, while the text is as marked.
        state.annotations = BookAnchoring.withContext(state.annotations, in: loaded)
        progressIndex = BookProgress(loaded)
        contents = BookContents.entries(loaded)
        pace = ReadingPace(charactersPerMinute: state.pace ?? (savedPace > 0 ? savedPace : nil))
        let start = state.position.flatMap { loaded.clamped($0) } ?? BookPosition(chapter: 0, block: 0, offset: 0)
        chapter = start.chapter
        if let page = loaded.sourcePage(at: start) { originalPage = page }
        rebuild()
        if let link = jump {
            go(to: link.start, remember: true)
            jump = nil
        } else {
            if let location = layout?.location(of: start) { target = (location, 0, UUID()) }
            // Coming back after a while: show the sentence where reading stopped.
            let away = state.lastRead.map { Date().timeIntervalSince($0) > 600 } ?? true
            if away && (start.chapter > 0 || start.block > 0) && !showsOriginal { resume = loaded.sentence(at: start) }
        }
    }

    /// Lays out the chapter, with the chapters either side when scrolling, so reading runs on.
    private func rebuild() {
        guard let book, !book.chapters.isEmpty else { return }
        let center = min(max(0, chapter), book.chapters.count - 1)
        let low = paged ? center : max(0, center - 1)
        let high = paged ? center : min(book.chapters.count - 1, center + 1)
        let marks = state.annotations.filter { $0.start.chapter <= high && $0.end.chapter >= low }
        let cache = images
        let library = library, bookID = bookID
        layout = BookTextLayout.make(book: book, chapters: low...high, center: center, typography: typography, annotations: marks,
                                     image: { name in cache.image(name) { library.imageURL(bookID, name) } },
                                     width: textWidth)
        layoutKey = "\(center)-\(UUID().uuidString)"
        // Every new layout opens at the saved place itself, not at the start of the page that
        // held it before, so rotating or changing the type never walks the place back (E16).
        if let p = state.position, let location = layout?.location(of: p) { target = (location, 0, UUID()) }
        countPages()
    }

    /// Counts the whole book's pages at the size and type being read, a chapter at a time so
    /// reading stays smooth, and keeps them beside the book for next time (E16). The pages are
    /// cut exactly as the reader cuts them, so the numbers match the page shown.
    private func countPages() {
        guard paged, !showsOriginal, let book, pageArea.width > 80, pageArea.height > 80 else { return }
        let measure = PagedBookView.Measure(margin: CGFloat(typography.margin), lineLength: typography.lineLength,
                                            size: typography.size, columns: typography.columns)
        let shape = PagedBookView.geometry(bounds: pageArea, measure: measure)
        let width = textWidth
        let key = BookPageMap.key(book: book, typography: typography, textWidth: Double(width), pageWidth: Double(shape.textSize.width),
                                  pageHeight: Double(shape.textSize.height), columns: shape.columns)
        if pageMap?.key == key || countingKey == key { return }
        counting?.cancel()
        // Numbers for another size or type would be wrong here.
        pageMap = nil
        if let saved = library.pageMap(bookID), saved.key == key {
            pageMap = saved
            countingKey = nil
            return
        }
        countingKey = key
        let typography = typography, cache = images, library = library, bookID = bookID
        counting = Task { @MainActor in
            var chapters: [[BookPosition]] = []
            for c in book.chapters.indices {
                // A short pause between chapters lets the screen keep up while counting.
                try? await Task.sleep(nanoseconds: 2_000_000)
                if Task.isCancelled { return }
                let one = BookTextLayout.make(book: book, chapters: c...c, center: c, typography: typography, annotations: [],
                                              image: { name in cache.image(name) { library.imageURL(bookID, name) } }, width: width)
                chapters.append(PagedBookView.pageStarts(one.string, size: shape.textSize).map { one.position(at: $0) })
            }
            let map = BookPageMap.make(key: key, chapters: chapters)
            guard !Task.isCancelled, map.valid, countingKey == key else { return }
            pageMap = map
            countingKey = nil
            try? library.savePageMap(map, for: bookID)
        }
    }

    private func go(to position: BookPosition, remember: Bool = false) {
        guard let book, let p = book.clamped(position) else { return }
        if remember, let from = state.position { trail.leave(from, for: p) }
        // A jump is not reading, so the pace starts again from here.
        paceMark = nil
        resume = nil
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

    private func goBack() {
        if let p = trail.back() { go(to: p) }
    }

    private func scrub(to chosen: Double) {
        guard let book, let progressIndex else { return }
        go(to: progressIndex.position(atFraction: chosen, in: book), remember: true)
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

    private func togglePaged() {
        paged.toggle()
        // Open the other view where the reader is now.
        rebuild()
        if let location = layout?.location(of: place) { target = (location, 0, UUID()) }
    }

    private func toggleChrome() {
        resume = nil
        chromeHidden.toggle()
    }

    /// Scrolling or turning a page: the controls step aside when the person asked for that.
    private func readingMoved() {
        resume = nil
        if autoHide && !chromeHidden { chromeHidden = true }
    }

    private func follow(_ link: BookReaderLink) {
        switch link {
        case .go(let p): go(to: p, remember: true)
        case .note(let p): showNote(p)
        case .picture(let name): picture = BookPicture(name: name)
        }
    }

    /// A note opens over the text; its paragraph, with the next ones when it is only a number.
    private func showNote(_ p: BookPosition) {
        guard let book, let start = book.clamped(p) else { return }
        let blocks = book.chapters[start.chapter].blocks
        var parts: [String] = []
        var b = start.block
        while b < blocks.count && parts.count < 3 {
            if !parts.isEmpty && blocks[b].kind == .heading { break }
            let text = blocks[b].text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { parts.append(text) }
            if parts.joined().count >= 25 { break }
            b += 1
        }
        note = BookNotePopup(position: start, text: parts.isEmpty ? "This note is empty." : parts.joined(separator: "\n\n"))
    }

    private func toggleBookmark() {
        guard let book else { return }
        let p = place
        let marks = BookBookmarks.toggled(state.bookmarks ?? [], at: p,
                                          excerpt: book.snippet(at: BookPosition(chapter: p.chapter, block: p.block, offset: 0)))
        if marks.count == (state.bookmarks ?? []).count {
            message = "This book has the most bookmarks it can hold."
            return
        }
        state.bookmarks = marks.isEmpty ? nil : marks
        persist()
        Haptics.tap()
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
        guard let layout, let book else { return }
        let p = layout.position(at: location)
        state.position = p
        if let progressIndex {
            // Moving on through the text teaches the pace and the furthest place read.
            let now = Date()
            let at = progressIndex.characters(at: p, in: book)
            if let mark = paceMark, at > mark.characters {
                pace.record(characters: at - mark.characters, seconds: now.timeIntervalSince(mark.time))
                if at - mark.characters < 20_000, state.furthest.map({ p > $0 }) ?? true { state.furthest = p }
            }
            paceMark = PaceMark(characters: at, time: now)
            if let speed = pace.charactersPerMinute {
                state.pace = speed
                savedPace = speed
            }
        }
        persist()
        // Scrolling ran into the chapter before or after: centre the text on it again.
        if !paged && p.chapter != chapter {
            chapter = p.chapter
            rebuild()
            if let location = self.layout?.location(of: p) { target = (location, 0, UUID()) }
        }
    }

    private func hasMark(in range: NSRange) -> Bool {
        guard let layout else { return false }
        return state.annotations.contains { mark in
            guard let r = layout.range(from: mark.start, to: mark.end) else { return false }
            return NSIntersectionRange(r, range).length > 0
        }
    }

    /// A quote mark the range touches, for Open note.
    private func quoteMark(in range: NSRange) -> BookAnnotation? {
        guard let layout else { return nil }
        return state.annotations.first { mark in
            guard mark.colorHex == Self.quoteColor, let r = layout.range(from: mark.start, to: mark.end) else { return false }
            return NSIntersectionRange(r, range).length > 0 || NSLocationInRange(range.location, r)
        }
    }

    private func isQuoted(_ range: NSRange) -> Bool { onOpenNote != nil && quoteMark(in: range) != nil }

    private func mark(_ range: NSRange, _ action: BookMarkAction) {
        if action == .openNote {
            if let quoted = quoteMark(in: range) { openNote(quoted) }
            return
        }
        guard let layout else { return }
        let start = layout.position(at: range.location)
        let end = layout.position(at: range.location + range.length)
        mark(from: start, to: end, action)
    }

    private func openNote(_ quoted: BookAnnotation) {
        guard let book else { return }
        onOpenNote?(BookLink(bookID: book.id, start: quoted.start, end: quoted.end))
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
    }

    /// Selected text as a quote to drag onto the notes: the passage and where it is.
    private func dragQuote(_ range: NSRange) -> BookQuoteDrag? {
        guard let book, let layout else { return nil }
        let start = layout.position(at: range.location)
        let end = layout.position(at: range.location + range.length)
        guard start < end, book.chapters.indices.contains(start.chapter) else { return nil }
        let text = String(book.excerpt(from: start, to: end).prefix(BookQuoteDrag.maxText))
        let page: Int? = book.source == .pdf ? book.sourcePage(at: start) : nil
        let link = BookLink(bookID: book.id, start: start, end: end)
        return BookQuoteDrag(link: link, text: text, title: book.title, chapter: book.chapters[start.chapter].title, sourcePage: page)
    }

    /// A dragged passage landed in the notes: mark it as quoted, as Quote in the menu does.
    private func quoteDropped(_ link: BookLink) {
        guard let book, link.bookID == book.id else { return }
        let marked = state.annotations.contains { mark in
            mark.colorHex == Self.quoteColor && mark.start == link.start && mark.end == link.end
        }
        if !marked { mark(from: link.start, to: link.end, .quote, sendsQuote: false) }
    }

    /// The text on screen changed: report the first quoted passage in it, once.
    private func visibleChanged(_ range: NSRange) {
        guard let onQuoteInView, let book, let layout else { return }
        let shown = state.annotations.first { mark in
            guard mark.colorHex == Self.quoteColor, let r = layout.range(from: mark.start, to: mark.end) else { return false }
            return NSIntersectionRange(r, range).length > 0
        }
        guard let shown else { quoteInView = nil; return }
        guard shown.id != quoteInView else { return }
        quoteInView = shown.id
        onQuoteInView(BookLink(bookID: book.id, start: shown.start, end: shown.end))
    }

    private func mark(from start: BookPosition, to end: BookPosition, _ action: BookMarkAction, sendsQuote: Bool = true) {
        guard let book, start < end else { return }
        switch action {
        case .openNote:
            return
        case .remove:
            state.annotations.removeAll { mark in mark.start < end && start < mark.end }
        case .highlight, .underline, .quote:
            let text = book.excerpt(from: start, to: end)
            guard state.annotations.count < BookState.maxAnnotations else { message = "This book has the most marks it can hold."; return }
            let style: BookAnnotation.Style = action == .underline ? .underline : .highlight
            let context = BookAnchoring.context(start: start, end: end, in: book)
            state.annotations.append(BookAnnotation(style: style, colorHex: action == .quote ? Self.quoteColor : markColor,
                                                    start: start, end: end, excerpt: String(text.prefix(2000)), created: Date(),
                                                    prefix: context?.prefix, suffix: context?.suffix))
            Haptics.tap()
            if action == .quote && sendsQuote {
                onQuote(BookQuote(book: book, link: BookLink(bookID: book.id, start: start, end: end), text: text,
                                  chapter: book.chapters[start.chapter].title, sourcePage: book.source == .pdf ? book.sourcePage(at: start) : nil))
            }
        }
        persist()
        rebuild()
    }

    // MARK: Refreshing from the file

    /// Reads the EPUB again with the newer reader (lists, tables, links and notes), keeping the
    /// book's marks, bookmarks and place by finding their words in the new text (E13).
    private func refresh(_ result: Result<URL, Error>) {
        guard let old = book, case .success(let url) = result else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        let data = try? Data(contentsOf: url)
        if accessed { url.stopAccessingSecurityScopedResource() }
        guard let data else { message = "That file could not be read."; return }
        working = true
        let fallback = old.title
        Task {
            do {
                let made: (book: ReflowBook, images: [String: Data]) = try await Task.detached(priority: .userInitiated) {
                    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("epub")
                    try data.write(to: temporary)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    return try BookImport.epub(temporary, fallback: fallback)
                }.value
                applyRefresh(made.book, images: made.images, replacing: old)
            } catch {
                message = "That file could not be read as an EPUB book. \(error.localizedDescription)"
            }
            working = false
        }
    }

    /// Makes a PDF book again from the PDF kept with it, with the newer reader's pictures and
    /// symbols, keeping its marks and place like an EPUB refresh (E16).
    private func rereadPDF() {
        guard let old = book, old.source == .pdf else { return }
        guard let data = try? Data(contentsOf: library.originalURL(bookID)) else {
            message = "The PDF kept with this book could not be read."
            return
        }
        working = true
        let title = old.title
        Task {
            do {
                let made: (book: ReflowBook, images: [String: Data]) = try await Task.detached(priority: .userInitiated) {
                    try BookImport.pdf(data, title: title)
                }.value
                var fresh = made.book
                fresh.title = old.title
                fresh.author = old.author
                applyRefresh(fresh, images: made.images, replacing: old)
            } catch {
                message = "The PDF could not be read again, so the earlier book is kept. \(error.localizedDescription)"
            }
            working = false
        }
    }

    private func applyRefresh(_ fresh: ReflowBook, images newImages: [String: Data], replacing old: ReflowBook) {
        var updated = fresh
        updated.id = old.id
        let before = state
        // The book as it was, kept beside it like the earlier marks.
        let bookFile = library.directory(bookID).appendingPathComponent("book.json")
        let keptBook = library.directory(bookID).appendingPathComponent("book-before-refresh.json")
        try? FileManager.default.removeItem(at: keptBook)
        try? FileManager.default.copyItem(at: bookFile, to: keptBook)
        do {
            try library.save(updated, images: newImages)
        } catch {
            message = "The refreshed book could not be saved, so the earlier one is kept."
            return
        }
        // The marks as they were, kept beside the book in case any cannot be found again.
        if let data = try? JSONEncoder().encode(before) {
            try? data.write(to: library.directory(bookID).appendingPathComponent("state-before-refresh.json"), options: .atomic)
        }
        let moved = BookAnchoring.reanchor(state.annotations + (state.orphans ?? []), from: old, in: updated)
        state.annotations = Array(moved.kept.prefix(BookState.maxAnnotations))
        state.orphans = moved.orphans.isEmpty ? nil : moved.orphans
        if let marks = state.bookmarks { state.bookmarks = BookReanchor.bookmarks(marks, in: updated) }
        if let p = state.position { state.position = BookReanchor.place(p, from: old, to: updated) }
        if let p = state.furthest { state.furthest = BookReanchor.place(p, from: old, to: updated) }
        book = updated
        images = BookImageCache()
        // Page numbers counted for the earlier text would be wrong now.
        counting?.cancel()
        countingKey = nil
        pageMap = nil
        try? FileManager.default.removeItem(at: library.directory(bookID).appendingPathComponent("pages.json"))
        progressIndex = BookProgress(updated)
        contents = BookContents.entries(updated)
        trail.clear()
        paceMark = nil
        let start = state.position ?? BookPosition(chapter: 0, block: 0, offset: 0)
        chapter = start.chapter
        persist()
        rebuild()
        if let location = layout?.location(of: start) { target = (location, 0, UUID()) }
        let lost = moved.orphans.count
        var told = lost == 0
            ? "The book was read again from the file. Your marks and place were kept."
            : "The book was read again from the file. \(lost) of your marks could not be found in the new text. They are kept under Unanchored in Highlights, not attached to other words."
        if moved.fuzzy > 0 { told += " \(moved.fuzzy) were found with small changes to their words." }
        message = told
    }

    private func persist() {
        if let book, let position = state.position, let progressIndex {
            state.progress = progressIndex.fraction(at: position, in: book)
        }
        state.lastRead = Date()
        do { try library.saveState(state, for: bookID) } catch { message = "Your place and marks could not be saved." }
    }
}

// MARK: - Typography

struct BookTypographySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var typography: BookTypography
    let fontsRoot: URL
    @Binding var markColor: String
    let colors: [String]
    /// Whether this book has its own settings rather than following those for all books.
    let ownSettings: Bool
    let apply: (BookTypography, BookTypographyScope) -> Void
    @State private var scope = BookTypographyScope.thisBook
    @State private var families: [String] = []
    @State private var importing = false
    @State private var message = ""
    @AppStorage("grimoire.book.turn") private var turnStyle = "slide"
    @AppStorage("grimoire.book.tapForward") private var tapForward = false
    @AppStorage("grimoire.book.autoHide") private var autoHide = true

    init(typography: BookTypography, fontsRoot: URL, markColor: Binding<String>, colors: [String], ownSettings: Bool,
         apply: @escaping (BookTypography, BookTypographyScope) -> Void) {
        _typography = State(initialValue: typography)
        self.fontsRoot = fontsRoot
        _markColor = markColor
        self.colors = colors
        self.ownSettings = ownSettings
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Apply to", selection: $scope) {
                        Text("This book").tag(BookTypographyScope.thisBook)
                        Text("All books").tag(BookTypographyScope.allBooks)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(ownSettings ? "This book has its own settings." : "This book follows the settings for all books.")
                }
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
                Section("Paragraphs") {
                    Picker("Paragraphs", selection: Binding(get: { typography.indented == true },
                                                            set: { typography.indented = $0 ? true : nil })) {
                        Text("Space between").tag(false)
                        Text("First line indented").tag(true)
                    }
                    LabeledContent("Hyphenation") {
                        Slider(value: Binding(get: { typography.hyphenation ?? (typography.justified ? 0.85 : 0.4) },
                                              set: { typography.hyphenation = $0 }), in: 0...1).frame(maxWidth: 260)
                    }
                    Toggle("Large first letter in each chapter", isOn: Binding(get: { typography.largeInitial == true },
                                                                              set: { typography.largeInitial = $0 ? true : nil }))
                    Toggle("Curly quotes and dashes", isOn: Binding(get: { typography.curlyQuotes != false },
                                                                    set: { typography.curlyQuotes = $0 ? nil : false }))
                }
                Section {
                    Toggle("Limit line length", isOn: Binding(get: { typography.lineLength != nil },
                                                              set: { typography.lineLength = $0 ? 70 : nil }))
                    if let length = typography.lineLength {
                        LabeledContent("About \(Int(length)) letters a line") {
                            Slider(value: Binding(get: { typography.lineLength ?? 70 }, set: { typography.lineLength = $0 }),
                                   in: BookTypography.lineLengths, step: 5).frame(maxWidth: 260)
                        }
                    }
                } footer: {
                    Text("On a wide screen the margins grow so lines stay easy to follow.")
                }
                Section("Page") {
                    Picker("Colour", selection: $typography.theme) {
                        Text("Paper").tag(BookTypography.Theme.paper)
                        Text("White").tag(BookTypography.Theme.white)
                        Text("Sepia").tag(BookTypography.Theme.sepia)
                        Text("Dusk").tag(BookTypography.Theme.dusk)
                        Text("Night").tag(BookTypography.Theme.night)
                        Text("Black").tag(BookTypography.Theme.black)
                        Text("System").tag(BookTypography.Theme.system)
                        Text("Old paper").tag(BookTypography.Theme.vellum)
                    }.pickerStyle(.segmented)
                    Toggle("Old book details", isOn: Binding(get: { typography.oldBook == true },
                                                             set: { typography.oldBook = $0 ? true : nil }))
                    Button("Set like an old book", systemImage: "book.closed") { typography = typography.asOldBook() }
                    Picker("Pages side by side", selection: Binding(get: { typography.columns ?? 0 },
                                                                    set: { typography.columns = $0 == 0 ? nil : $0 })) {
                        Text("Automatic").tag(0)
                        Text("One page").tag(1)
                        Text("Two pages").tag(2)
                    }
                }
                Section {
                    Picker("Page turn", selection: $turnStyle) {
                        Text("Slide").tag("slide")
                        Text("Curl").tag("curl")
                        Text("Instant").tag("none")
                    }
                    Toggle("Tap anywhere to go forward", isOn: $tapForward)
                    Toggle("Hide controls while reading", isOn: $autoHide)
                } header: {
                    Text("Turning pages")
                } footer: {
                    Text("Tap the middle of the page to show or hide the controls. When taps go forward, tap the left edge to go back and the top of the page for the controls. Arrow keys, the space bar and Page Up and Down turn pages with a keyboard. The volume buttons cannot turn pages: iPadOS keeps them for the volume.")
                }
                Section("Highlighter") {
                    HStack(spacing: 14) {
                        ForEach(colors, id: \.self) { hex in
                            Button { markColor = hex } label: {
                                Circle().fill(Color(uiColor: BookTheme.color(hex: hex)))
                                    .frame(width: 32, height: 32)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(markColor == hex ? 0.8 : 0.15), lineWidth: markColor == hex ? 2 : 1))
                            }.buttonStyle(.plain).accessibilityLabel("Highlight colour \(BookMarkColors.name(hex))")
                            .accessibilityAddTraits(markColor == hex ? .isSelected : [])
                        }
                    }
                }
                Section {
                    if ownSettings {
                        Button("Use the settings for all books") { apply(typography, .followAllBooks); dismiss() }
                    }
                } footer: {
                    Text(scope == .thisBook
                         ? "Done keeps these settings for this book only. Other books are unchanged."
                         : "Done uses these settings for every book that has no settings of its own, this one included.")
                }
            }
            .navigationTitle("Text and font")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { apply(typography, scope); dismiss() } }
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

/// Whom typography settings are for: this book alone, every book without its own, or this
/// book going back to the settings for all books.
enum BookTypographyScope: Hashable { case thisBook, allBooks, followAllBooks }
