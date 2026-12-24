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
        case invalid, locked, tooLarge, noText, invalidPage(Int)
        var errorDescription: String? {
            switch self {
            case .invalidPage(let number): return "Cannot read page \(number). Re-export the PDF or remove this page and try again."
            case .invalid: return "The file is not a readable PDF."
            case .locked: return "Unlock the PDF before importing it."
            case .tooLarge: return "Books can have up to 3,000 pages and 300 MB."
            case .noText: return "This PDF has no text to reflow, which usually means it is a scan. Text recognition for scans comes later; import it as a PDF to annotate its pages."
            }
        }
    }

    static func epub(_ url: URL, fallback: String) throws -> (book: ReflowBook, images: [String: Data]) {
        let zip = try ZipReader(url)
        return try EPUBImport.book(title: fallback, names: zip.names) { path in try zip.read(path) }
    }

    /// Reads every line of the PDF with its font, and its pictures, then rebuilds paragraphs
    /// and headings. Symbols no font can show are drawn from the page (E16).
    static func pdf(_ data: Data, title fallback: String) throws -> (book: ReflowBook, images: [String: Data]) {
        let made = try pdf(data, title: fallback, skipUnreadable: false)
        return (made.book, made.images)
    }

    /// With `skipUnreadable`, pages that cannot be read safely are left out and listed in `skipped` (numbered from 1).
    static func pdf(_ data: Data, title fallback: String, skipUnreadable: Bool) throws -> (book: ReflowBook, images: [String: Data], skipped: [Int]) {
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
        var skipped: [Int] = []
        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index), PDFGeometry.usable(page.bounds(for: .cropBox)) else {
                if skipUnreadable { skipped.append(index + 1); continue }
                throw Failure.invalidPage(index + 1)
            }
            let box = page.bounds(for: .cropBox)
            var pageLines: [PDFTextLine] = []
            if let selection = page.selection(for: box) {
                let pageText = page.string as NSString?
                for line in selection.selectionsByLine() {
                    guard let raw = line.string, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                    guard PDFGeometry.usable(line.bounds(for: page)) else { continue }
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
                    guard size.isFinite, size > 0, size <= 100_000 else { continue }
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
        guard UnreadablePages.canSkip(skipped: skipped, total: pdf.pageCount) else { throw Failure.invalidPage(skipped.first ?? 1) }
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
        return (book, pictures.filter { used.contains($0.key) }, skipped)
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

/// What the workspace's menus ask of the book while it shows (KAN-171).
enum BookKeyCommand { case search, bookmark }

struct BookReaderView: View {
    let library: BookLibrary
    let fontsRoot: URL
    let bookID: UUID
    @Binding var jump: BookLink?
    /// ⌘F or ⌘D, from the workspace's menus; cleared once taken.
    @Binding var command: BookKeyCommand?
    let onQuote: (BookQuote) -> Void
    let onClose: () -> Void
    let onReference: (BookQuoteDrag, BookMarkAction) -> Void
    /// Adds the highlights as notes pages (E12): the book's title and each page's text.
    var onNotesPages: ((String, [String]) -> Void)? = nil
    /// Opens the note a quoted passage was sent to, on the notes beside the book.
    var onOpenNote: ((BookLink) -> Void)? = nil
    /// A quoted passage came into view, so the notes beside the book can turn to its note.
    var onQuoteInView: ((BookLink) -> Void)? = nil
    /// False while the Library or the notes cover the book, so its reading is not counted.
    var onScreen = true

    @AppStorage("grimoire.book.typography") private var defaultTypographyJSON = ""
    @AppStorage("grimoire.book.paged") private var paged = true
    @AppStorage("grimoire.book.turn") private var turnStyle = "slide"
    @AppStorage("grimoire.book.tapForward") private var tapForward = false
    @AppStorage("grimoire.book.autoHide") private var autoHide = true
    @AppStorage("grimoire.book.cleanPage") private var cleanPage = false
    /// The reading speed learned across books, for a book read for the first time.
    @AppStorage("grimoire.book.pace") private var savedPace = 0.0
    @AppStorage("grimoire.book.markColor") private var markColor = "#F3E2A6"
    @State var book: ReflowBook?
    /// The quoted passage last reported in view, so a page turn within it reports nothing.
    @State private var quoteInView: UUID?
    @State var state = BookState()
    @State var chapter = 0
    @State var layout: BookTextLayout?
    @State private var layoutKey = ""
    @State private var area = CGSize(width: 600, height: 800)
    @State var target: BookTarget?
    @State private var originalPage = 1
    @State private var originalSelection: OriginalSelection?
    @State private var showingType = false
    @State var showingMarks = false
    /// Themes given to the whole book (KAN-114), edited as comma-separated names.
    @State var editingBookThemes = false
    @State var bookThemesDraft = ""
    /// An unanchored highlight waiting for the reader to select its passage (KAN-81).
    @State var reattaching: BookAnnotation?
    @State private var showingContents = false
    @State private var pageNumber = 1
    @State private var pageCount = 1
    /// The whole book's pages at the size and type being read (E16), and the count under way.
    @State var pageMap: BookPageMap?
    @State var counting: Task<Void, Never>?
    @State var countingKey: String?
    @State private var pageField = ""
    /// Which page number Go to page last asked for: see PageNumbering.
    @AppStorage("grimoire.book.pageNumbering") private var storedNumbering = ""
    @FocusState private var pageFieldFocused: Bool
    @State var showingSearch = false
    @State var searchText = ""
    @State var searchHits: [BookSearchHit] = []
    @State var searching = false
    @State var message = ""
    @State var progressIndex: BookProgress?
    @State var contents: [BookContentsEntry] = []
    @Environment(\.accessibilityReduceMotion) private var reduceReaderMotion
    @State private var chromeHidden = false
    @State var trail = BookTrail()
    @State private var pace = ReadingPace()
    @State var paceMark: PaceMark?
    /// This sitting's reading, for Reading stats (KAN-55).
    @State var recorder: ReadingRecorder?
    @Environment(\.scenePhase) var scenePhase
    @State private var scrubbing: Double?
    @State private var note: BookNotePopup?
    @State private var picture: BookPicture?
    @State private var resume: String?
    /// The highlight a link just named, shown strongly for a moment (KAN-82).
    @State private var flash: UUID?
    static let flashColor = "#F5B83D"
    @State private var refreshing = false
    @State private var askingReread = false
    /// The paper theme, for the notes notebook beside the book (E16).
    @AppStorage("grimoire.reading.paper") private var readingPaper = ""
    @State var working = false
    @State var images = BookImageCache()
    /// The highlight whose note is being written.
    @State var editingNote: BookAnnotation?
    /// An export written to a file, being shared.
    @State var shareFile: SharedFile?
    @State var importingMarks = false

    static let highlightColors = BookMarkColors.hexes
    static let quoteColor = BookMarkColors.quote
    /// Space kept for the header and the footer over the text, which runs under them.
    static let headerHeight: CGFloat = 52
    static let footerHeight: CGFloat = 64

    /// Where reading was, and when, to learn the reading pace.
    struct PaceMark {
        var characters: Int
        var time: Date
    }

    private var defaultTypography: BookTypography {
        (try? JSONDecoder().decode(BookTypography.self, from: Data(defaultTypographyJSON.utf8))).flatMap { $0.valid ? $0 : nil } ?? BookTypography()
    }
    private var typography: BookTypography { state.typography ?? defaultTypography }
    private var hasOriginal: Bool { book?.source == .pdf && FileManager.default.fileExists(atPath: library.originalURL(bookID).path) }
    var showsOriginal: Bool { hasOriginal && state.showsOriginal == true }
    var chrome: ReaderChrome { ReaderChrome(typography.theme) }
    private var themeColors: BookTheme.Colors { BookTheme.colors(typography.theme) }

    /// Side margins of the scrolling text, wider on a wide screen when the line length is limited.
    private var margin: CGFloat {
        CGFloat(ReaderSpread.singleMargin(width: Double(area.width), typography: typography))
    }

    private var pageGeometry: PagedBookView.Geometry {
        PagedBookView.geometry(bounds: area, measure: typography)
    }

    /// TextKit pads both ends of each line by five points.
    private var textWidth: CGFloat {
        let width = paged ? pageGeometry.textSize.width : area.width - margin * 2
        return max(40, width - 10)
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
        countingReading(page)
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
                BookPictureViewer(chrome: chrome, image: library.imageURL(bookID, shown.name).flatMap { UIImage(contentsOfFile: $0.path) }) { picture = nil }
            }
            .fileImporter(isPresented: $refreshing, allowedContentTypes: [.epub]) { result in refresh(result) }
            .onReceive(NotificationCenter.default.publisher(for: .grimoireQuoteDropped)) { note in
                if let link = note.userInfo?["link"] as? BookLink { quoteDropped(link) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .grimoireBookThemesChanged)) { note in
                // Before the book has loaded there is nothing to keep: loading reads the file.
                guard book != nil, note.userInfo?["book"] as? UUID == bookID else { return }
                state = state.adoptingThemes(from: library.state(bookID))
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
            .onChange(of: jump) { _, link in if let link { follow(link); jump = nil } }
            .onChange(of: command) { _, asked in if let asked { command = nil; run(asked) } }
            .onChange(of: originalPage) { _, page in
                guard showsOriginal, let book,
                      let p = book.readingPosition(onPDFPage: page, keeping: state.position),
                      p != state.position else { return }
                state.position = p
                followReading(to: p, turned: true)
                persist()
            }
            .onChange(of: showsOriginal) { _, _ in originalSelection = nil }
    }

    /// The text fills the pane; the header and footer float over it and can be hidden (E13).
    private var page: some View {
        GeometryReader { geometry in
            reading
                .onAppear { area = geometry.size; rebuild() }
                .onChange(of: geometry.size) { _, value in
                    let shouldRebuild = paged || value.width != area.width
                    area = value
                    if shouldRebuild { rebuild() }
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
            if chromeHidden && !cleanPage && bookmarked && !showsOriginal { ribbon }
        }
        .overlay(alignment: .top) {
            if let orphan = reattaching { reattachBanner(orphan) }
        }
        .onDisappear { BookMarkMenu.reattaching = false }
        .overlay(alignment: .bottom) {
            if book != nil && !showsOriginal {
                if chromeHidden {
                    if !cleanPage { quietProgress }
                } else {
                    footer.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .overlay {
            if working {
                ProgressView("Refreshing the book…")
                    .padding(ReleaseAppearance.Spacing.inset)
                    .foregroundStyle(chrome.text)
                    .background(chrome.background, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            }
        }
        .background(chrome.background)
        .persistentSystemOverlays(chromeHidden ? .hidden : .automatic)
        .animation(Animation.calm(ReleaseAppearance.Motion.standard, reduceMotion: reduceReaderMotion), value: chromeHidden)
        .animation(Animation.calm(ReleaseAppearance.Motion.standard, reduceMotion: reduceReaderMotion), value: resume)
    }

    @ViewBuilder private var reading: some View {
        if book == nil {
            VStack(spacing: 12) {
                ProgressView()
                if !message.isEmpty { Text(message).manuscriptText(.callout).foregroundStyle(chrome.secondary).multilineTextAlignment(.center) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if showsOriginal {
            BookOriginalView(url: library.originalURL(bookID), page: originalPage, marks: originalMarks,
                             selection: originalSelection, onSelect: { originalSelection = $0 }) { originalPage = $0 }
                .overlay(alignment: .bottom) { if originalSelection != nil { originalMarkBar } }
        } else if let layout, paged {
            BookPagedView(layout: layout, key: layoutKey, typography: typography, target: target,
                          hasMark: { hasMark(in: $0) }, onMark: mark, isQuoted: { isQuoted($0) }, onScroll: scrolled,
                          onPage: { pageNumber = $0; pageCount = $1 }, onPastEnd: turnChapter,
                          turnStyle: reduceReaderMotion ? "none" : turnStyle, tapForward: tapForward,
                          onLink: { follow($0) }, onTap: { toggleChrome() }, onReading: { readingMoved() },
                          furniture: typography.oldBook == true
                              ? PagedBookView.Furniture(title: book?.title ?? "", chapter: chapterTitle(chapter),
                                                        firstPage: pageMap?.firstPage(ofChapter: chapter),
                                                        family: typography.family, color: themeColors.secondary)
                              : nil,
                          edgeProgress: typography.oldBook == true && !(chromeHidden && cleanPage) ? fraction : nil,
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
    @ViewBuilder private var chapterShortcuts: some View {
        if let book, !showsOriginal {
            ForEach([chapter - 1, chapter + 1].filter { book.chapters.indices.contains($0) }, id: \.self) { index in
                Button {
                    go(to: BookPosition(chapter: index, block: 0, offset: 0), remember: true)
                } label: {
                    Label(chapterTitle(index), systemImage: index < chapter ? "chevron.left" : "chevron.right")
                }
            }
            if onOpenNote != nil, let layout {
                let quotes = layout.quotedRanges.lazy.filter { $0.mark.start.chapter == chapter }.prefix(6).map { $0.mark }
                if !quotes.isEmpty {
                    Section("Linked notes in this chapter") {
                        ForEach(Array(quotes)) { mark in
                            Button {
                                go(to: mark.start, remember: true)
                                openNote(mark)
                            } label: {
                                Label(String(mark.excerpt.prefix(72)), systemImage: "note.text")
                            }
                        }
                    }
                }
            }
        }
        Button("Contents", systemImage: "list.bullet") { showingContents = true }
        Button("Highlights and bookmarks", systemImage: "highlighter") { showingMarks = true }
        Button("Book themes…", systemImage: "number") {
            bookThemesDraft = (state.themes ?? []).joined(separator: ", ")
            editingBookThemes = true
        }
    }

    private var header: some View {
        let wide = area.width >= 640
        return HStack(spacing: 2) {
            Button(action: onClose) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                .accessibilityLabel("Close book")
                .alert("Book themes", isPresented: $editingBookThemes) {
                    TextField("Moon, herbalism", text: $bookThemesDraft)
                    Button("Cancel", role: .cancel) {}
                    Button("Save") {
                        let themes = Themes.unique(KnowledgeGraph.tags(bookThemesDraft))
                        state.themes = themes.isEmpty ? nil : themes
                        persist()
                    }
                } message: {
                    Text("Separate themes with commas. Search and the Library's theme graph use them.")
                }
            Menu {
                chapterShortcuts
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(book?.title ?? "Book").manuscriptText(.subheadline).fontWeight(.semibold).lineLimit(1)
                        Image(systemName: "chevron.down").manuscriptText(.caption)
                    }.foregroundStyle(chrome.text)
                    Text(subtitle).manuscriptText(.caption).foregroundStyle(chrome.secondary).lineLimit(1)
                        .accessibilityIdentifier("Reader chapter")
                }.frame(minHeight: 44)
            }
            .accessibilityHint("Chapter shortcuts and linked notes")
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
                if wide {
                    Button { showingMarks = true } label: { Image(systemName: "highlighter").frame(width: 44, height: 44) }
                        .accessibilityLabel("Highlights and bookmarks")
                }
                if !showsOriginal {
                    Button { showingType = true } label: { Image(systemName: "textformat.size").frame(width: 44, height: 44) }
                        .accessibilityLabel("Text and font")
                    Button { toggleBookmark() } label: {
                        Image(systemName: bookmarked ? "bookmark.fill" : "bookmark").frame(width: 44, height: 44)
                            .foregroundStyle(bookmarked ? chrome.text : chrome.secondary)
                            .fontWeight(bookmarked ? .semibold : .regular)
                    }
                    .accessibilityLabel(bookmarked ? "Remove bookmark" : "Add bookmark")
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
        .tint(chrome.secondary)
        .padding(.horizontal, ReleaseAppearance.Spacing.small)
        .frame(height: Self.headerHeight)
        .background(chrome.background)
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
        let screen: String
        if let bookPage { screen = "page \(bookPage.number) of \(bookPage.count)" }
        else { screen = "page \(pageNumber) of \(pageCount) in chapter" }
        return [screen, stablePlace].compactMap { $0 }.joined(separator: " · ")
    }

    /// A number that stays put when the type or page size changes (KAN-72): the printed
    /// book's page where the EPUB lists them, else a location every 1,500 characters.
    private var stablePlace: String? {
        guard let book, let progressIndex, !showsOriginal else { return nil }
        if let printed = book.printedPage(at: place) { return "printed page \(printed)" }
        return "location \(progressIndex.location(at: place, in: book))"
    }

    private var percentText: String { [percent, stablePlace].compactMap { $0 }.joined(separator: " · ") }

    /// Where you are and how long the chapter has left; the rest is in the scrubber and
    /// VoiceOver (E17: two facts, not four).
    private var progressLine: String {
        let place = paged ? pageText : percentText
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
                            Label("Back", systemImage: "arrow.uturn.backward").manuscriptText(.caption).fontWeight(.semibold)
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
                        .tint(chrome.text.opacity(0.55))
                        .accessibilityLabel("Place in book")
                        .accessibilityValue("\(percent), \(bookTimeLeft) left in book")
                    Button { go(to: BookPosition(chapter: chapter + 1, block: 0, offset: 0), remember: true) } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 40)
                    }
                    .disabled(chapter + 1 >= (book?.chapters.count ?? 0))
                    .accessibilityLabel("Next chapter")
                }
                Text(progressLine)
                    .manuscriptText(.caption).monospacedDigit()
                    .foregroundStyle(chrome.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .tint(chrome.secondary)
            .padding(.horizontal, ReleaseAppearance.Spacing.panel)
            .padding(.vertical, ReleaseAppearance.Spacing.small)
            .frame(maxWidth: .infinity)
            .frame(height: Self.footerHeight)
            .background(chrome.background)
            .overlay(alignment: .top) { hairline }
        }
    }

    /// A rule in the page's own colour instead of a grey divider (E17).
    private var hairline: some View {
        Rectangle().fill(chrome.secondary.opacity(0.2)).frame(height: 0.5)
    }

    /// While dragging the scrubber: the chapter at that place.
    private func scrubPreview(_ chosen: Double) -> some View {
        var title = ""
        var placeText = "\(Int((chosen * 100).rounded()))%"
        if let book, let progressIndex {
            let p = progressIndex.position(atFraction: chosen, in: book)
            if book.chapters.indices.contains(p.chapter) { title = book.chapters[p.chapter].title }
            if paged, let pageMap { placeText = "page \(pageMap.page(of: p)) · " + placeText }
            if let printed = book.printedPage(at: p) { placeText += " · printed page \(printed)" }
            else { placeText += " · location \(progressIndex.location(at: p, in: book))" }
        }
        return VStack(spacing: 2) {
            Text(title).manuscriptText(.callout).fontWeight(.semibold).lineLimit(1)
            Text(placeText).manuscriptText(.caption).monospacedDigit().foregroundStyle(chrome.secondary)
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.vertical, ReleaseAppearance.Spacing.control)
        .foregroundStyle(chrome.text)
        .background(chrome.background, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .shadow(color: chrome.text.opacity(0.12), radius: 8, y: 2)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
    }

    /// With the controls hidden: a thin line of progress and the time left.
    private var quietProgress: some View {
        VStack(spacing: 4) {
            Text(paged ? "\(chapterTimeLeft) left in chapter · \(pageText)" : "\(chapterTimeLeft) left in chapter · \(percentText)")
                .manuscriptText(.caption).monospacedDigit()
                .foregroundStyle(chrome.secondary)
                .lineLimit(1)
            GeometryReader { bar in
                Capsule().fill(chrome.secondary.opacity(0.22))
                    .overlay(alignment: .leading) {
                        Capsule().fill(chrome.secondary.opacity(0.7)).frame(width: bar.size.width * fraction)
                    }
            }
            .frame(height: 2)
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.section)
        .padding(.bottom, ReleaseAppearance.Spacing.panel)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) read, \(chapterTimeLeft) left in chapter")
    }

    private var ribbon: some View {
        Image(systemName: "bookmark.fill")
            .manuscriptText(.title2)
            .foregroundStyle(chrome.text)
            .padding(.trailing, ReleaseAppearance.Spacing.section)
            .offset(y: -4)
            .allowsHitTesting(false)
            .accessibilityLabel("Bookmarked")
    }

    /// "You were here": the sentence where reading stopped, when coming back to the book (E13).
    private func resumeBanner(_ sentence: String) -> some View {
        Button { resume = nil } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label("You were here", systemImage: "bookmark").manuscriptText(.caption).fontWeight(.semibold).foregroundStyle(chrome.text)
                Text(sentence).manuscriptText(.callout).italic().lineLimit(3).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(ReleaseAppearance.Spacing.panel)
            .foregroundStyle(chrome.text)
            .background(chrome.background, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .shadow(color: chrome.text.opacity(0.12), radius: 10, y: 3)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .padding(.top, ReleaseAppearance.Spacing.control)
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
                        .listRowBackground(chrome.background)
                }
                .scrollContentBackground(.hidden)
                .listStyle(.plain)
                // Go to page sits above the list, in the sheet itself: an alert over the sheet
                // did not take the typed page, and in a list row the Go button took the row's taps (E16).
                .safeAreaInset(edge: .top, spacing: 0) {
                    if let asked = numbering { goToPageBar(asked) }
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
        .readerSheet(chrome)
    }

    /// The page numbers this book has now, and the one Go to page asks for (KAN-170).
    private var numberings: [PageNumbering] {
        book.map { PageNumbering.offered(by: $0, screenPages: paged && pageMap != nil) } ?? []
    }
    private var numbering: PageNumbering? { PageNumbering.choice(storedNumbering, from: numberings) }

    /// A book with printed pages asks for either number, and says which one.
    private func goToPageBar(_ asked: PageNumbering) -> some View {
        let printed = asked == .printed
        return VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
            if numberings.count > 1 {
                Picker("Page numbers", selection: Binding(get: { asked }, set: { storedNumbering = $0.rawValue; pageField = "" })) {
                    Text("Screen pages").tag(PageNumbering.screen)
                    Text("Printed pages").tag(PageNumbering.printed)
                }
                .pickerStyle(.segmented)
                .frame(minHeight: ReleaseAppearance.touchTarget)
            }
            HStack(spacing: 10) {
                Text(printed ? "Go to printed page" : "Go to page")
                    .onTapGesture { pageFieldFocused = true }
                TextField(currentNumber(asked) ?? "Page", text: $pageField)
                    // Printed pages may be Roman numerals, so their keyboard has letters too.
                    .keyboardType(printed ? .numbersAndPunctuation : .numberPad)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.center)
                    .frame(width: 80)
                    .focused($pageFieldFocused)
                    .accessibilityLabel(printed ? "Printed page" : "Page")
                    .onSubmit(goToTypedPage)
                    .id(asked)
                Text(pageSpan(asked)).foregroundStyle(chrome.secondary).monospacedDigit().lineLimit(1)
                Spacer(minLength: 8)
                Button("Go", action: goToTypedPage)
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(chrome.background)
                    .disabled(typedPage == nil)
            }
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(chrome.background)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// The page being read, in the numbers asked for.
    private func currentNumber(_ asked: PageNumbering) -> String? {
        switch asked {
        case .screen: return bookPage.map { String($0.number) }
        case .printed: return book?.printedPage(at: place)
        }
    }

    private func pageSpan(_ asked: PageNumbering) -> String {
        switch asked {
        case .screen: return "of \(pageMap?.count ?? 1)"
        case .printed: return book?.printedPageSpan ?? ""
        }
    }

    /// Where a chapter or section starts, in the numbers Go to page asks for.
    private func pageLabel(at p: BookPosition) -> String? {
        switch numbering {
        case .screen: return pageMap.map { String($0.page(of: p)) }
        case .printed: return book?.printedPage(at: p)
        case nil: return nil
        }
    }

    /// The page typed in Contents, when the book has it.
    private var typedPage: BookPosition? {
        switch numbering {
        case .screen:
            guard let n = Int(pageField.trimmingCharacters(in: .whitespaces)), let pageMap, (1...pageMap.count).contains(n) else { return nil }
            return pageMap.start(ofPage: n)
        case .printed:
            return book?.printedPageStart(pageField)
        case nil:
            return nil
        }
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
                    .manuscriptText(entry.level == 1 ? .body : .callout)
                    .fontWeight(current ? .semibold : .regular)
                    .underline(current)
                    .foregroundStyle(current ? chrome.text : chrome.secondary)
                    .lineLimit(2)
                    .padding(.leading, CGFloat(entry.level - 1) * 18)
                Spacer(minLength: 8)
                if entry.level == 1 { chapterRead(entry.position.chapter) }
                if let label = pageLabel(at: entry.position) {
                    Text(label)
                        .manuscriptText(.caption).monospacedDigit()
                        .foregroundStyle(chrome.secondary)
                        .accessibilityLabel((numbering == .printed ? "printed page " : "page ") + label)
                }
                if current {
                    Image(systemName: "location.fill").manuscriptText(.caption).foregroundStyle(chrome.text)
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
                Image(systemName: "checkmark").manuscriptText(.caption).foregroundStyle(chrome.secondary).accessibilityLabel("Read")
            } else if read >= 0.01 {
                Text("\(Int((read * 100).rounded()))%").manuscriptText(.caption).monospacedDigit().foregroundStyle(chrome.secondary)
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
                    .padding(ReleaseAppearance.Spacing.inset)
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
        .readerSheet(chrome)
        .presentationDetents([.fraction(0.35), .large])
    }

    func chapterTitle(_ c: Int) -> String {
        guard let book, book.chapters.indices.contains(c) else { return "" }
        return book.chapters[c].title
    }

    // MARK: Actions

    private func load() {
        endReading()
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
        startReading(at: start)
        rebuild()
        if let link = jump {
            follow(link)
            jump = nil
        } else {
            if let location = layout?.location(of: start) { target = (location, 0, UUID()) }
            // Coming back after a while: show the sentence where reading stopped.
            let away = state.lastRead.map { Date().timeIntervalSince($0) > 600 } ?? true
            if away && (start.chapter > 0 || start.block > 0) && !showsOriginal { resume = loaded.sentence(at: start) }
        }
    }

    /// Lays out the chapter, with the chapters either side when scrolling, so reading runs on.
    func rebuild() {
        guard let book, !book.chapters.isEmpty else { return }
        let center = min(max(0, chapter), book.chapters.count - 1)
        let low = paged ? center : max(0, center - 1)
        let high = paged ? center : min(book.chapters.count - 1, center + 1)
        var marks = state.annotations.filter { $0.start.chapter <= high && $0.end.chapter >= low }
        // A highlight a link named shows strongly for a moment.
        if let flash, let index = marks.firstIndex(where: { $0.id == flash }) {
            marks[index].colorHex = Self.flashColor
            marks[index].style = .highlight
        }
        let cache = images
        let library = library, bookID = bookID
        layout = BookTextLayout.make(book: book, chapters: low...high, center: center, typography: typography, annotations: marks,
                                     image: { name in cache.image(name) { library.imageURL(bookID, name) } },
                                     width: textWidth, pageHeight: paged ? pageGeometry.textSize.height : nil)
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
        guard paged, !showsOriginal, let book, area.width > 80, area.height > 80 else { return }
        let shape = pageGeometry
        let width = textWidth
        let key = BookPageMap.key(book: book, typography: typography, textWidth: Double(width), pageWidth: Double(shape.textSize.width),
                                  pageHeight: Double(shape.textSize.height), columns: shape.columns, layoutVersion: 2)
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
                                              image: { name in cache.image(name) { library.imageURL(bookID, name) } },
                                              width: width, pageHeight: shape.textSize.height)
                chapters.append(PagedBookView.pageStarts(one.string, size: shape.textSize).map { one.position(at: $0) })
            }
            let map = BookPageMap.make(key: key, chapters: chapters)
            guard !Task.isCancelled, map.valid, countingKey == key else { return }
            pageMap = map
            countingKey = nil
            try? library.savePageMap(map, for: bookID)
        }
    }

    /// A link from outside: to the highlight it names, where it is now, flashed so it is seen (KAN-82).
    func follow(_ link: BookLink) {
        let place = BookLocator.target(link, in: state.annotations)
        go(to: place.start, remember: true)
        guard let mark = place.mark else { return }
        flash = mark.id
        rebuild()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            guard flash == mark.id else { return }
            flash = nil
            rebuild()
        }
    }

    func go(to position: BookPosition, remember: Bool = false) {
        guard let book, let p = book.clamped(position) else { return }
        if remember, let from = state.position { trail.leave(from, for: p) }
        // A jump is not reading, so the pace starts again from here.
        paceMark = nil
        followReading(to: p, turned: false)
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
            let next = BookPosition(chapter: chapter + 1, block: 0, offset: 0)
            followReading(to: next, turned: true)
            go(to: next)
        } else {
            guard chapter > 0 else { return }
            let blocks = book.chapters[chapter - 1].blocks.count
            let end = BookPosition(chapter: chapter - 1, block: max(0, blocks - 1), offset: blocks > 0 ? Int.max / 2 : 0)
            followReading(to: end, turned: true)
            go(to: end)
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

    /// ⌘F and ⌘D have one owner, the workspace's menus, which send them here while the book
    /// shows (KAN-171). They wait while something covers the page.
    private func run(_ command: BookKeyCommand) {
        guard book != nil, !(showingSearch || showingContents || showingMarks || showingType || refreshing || askingReread || editingBookThemes),
              note == nil, picture == nil else { return }
        switch command {
        case .search: showingSearch = true
        // The original pages have no bookmarks, as their bar has no bookmark button.
        case .bookmark: if !showsOriginal { toggleBookmark() }
        }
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
            let p = book.readingPosition(onPDFPage: originalPage, keeping: state.position) ?? place
            chapter = p.chapter
            state.position = p
            rebuild()
        }
        persist()
    }

    private func scrolled(_ location: Int) {
        guard let layout, let book else { return }
        let p = layout.position(at: location)
        state.position = p
        followReading(to: p, turned: true)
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
        return layout.markedRanges.contains { NSIntersectionRange($0, range).length > 0 }
    }

    /// A quote mark the range touches, for Open note.
    private func quoteMark(in range: NSRange) -> BookAnnotation? {
        guard let layout else { return nil }
        return layout.quotedRanges.first {
            NSIntersectionRange($0.range, range).length > 0 || NSLocationInRange(range.location, $0.range)
        }?.mark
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

    func openNote(_ quoted: BookAnnotation) {
        guard let book else { return }
        onOpenNote?(BookLink(bookID: book.id, start: quoted.start, end: quoted.end))
    }

    /// The bar over a selection on the Original (E10): the mark is kept in the reflowed text,
    /// so it shows in both layouts.
    private var originalMarkBar: some View {
        HStack(spacing: 4) {
            Button { markOriginal(.highlight) } label: { Label("Highlight", systemImage: "highlighter") }
            Button { markOriginal(.underline) } label: { Label("Underline", systemImage: "underline") }
            Menu {
                if onOpenNote != nil {
                    Button("Open note", systemImage: "note.text") { markOriginal(.openNote) }
                }
                Button("Pin passage", systemImage: "pin") { markOriginal(.reference) }
                Button("Annotate", systemImage: "pencil") { markOriginal(.annotate) }
                Button("Link to note", systemImage: "link") { markOriginal(.linkNote) }
            } label: { Label("Passage actions", systemImage: "pin").labelStyle(.iconOnly) }
            Button { markOriginal(.quote) } label: { Label("Quote", systemImage: "text.quote") }
            Button(role: .destructive) { markOriginal(.remove) } label: { Label("Remove marks", systemImage: "eraser") }
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.bordered)
        .padding(ReleaseAppearance.Spacing.control)
        .foregroundStyle(chrome.text)
        .background(chrome.background, in: Capsule())
        .shadow(color: chrome.text.opacity(0.14), radius: 10, y: 3)
        .padding(.bottom, ReleaseAppearance.Spacing.inset)
    }

    private func markOriginal(_ action: BookMarkAction) {
        guard let book, let chosen = originalSelection else { return }
        guard let found = book.range(of: chosen.text, onSourcePage: chosen.page) else {
            message = "That text could not be found in the reflowed book, so it cannot be marked."
            return
        }
        if action == .openNote {
            guard let quote = state.annotations.first(where: {
                $0.colorHex == Self.quoteColor && $0.start < found.end && found.start < $0.end
            }) else {
                message = "Select a passage you’ve quoted to your notes."
                return
            }
            openNote(quote)
        } else {
            mark(from: found.start, to: found.end, action)
        }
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
        mark(from: link.start, to: link.end, .quote, sendsQuote: false)
    }

    /// The text on screen changed: report the first quoted passage in it, once.
    private func visibleChanged(_ range: NSRange) {
        guard let onQuoteInView, let book, let layout else { return }
        let shown = ReaderSpread.visibleQuote(in: range, at: place, quotes: layout.quotedRanges)
        guard let shown else { quoteInView = nil; return }
        guard shown.id != quoteInView else { return }
        quoteInView = shown.id
        onQuoteInView(BookLink(bookID: book.id, start: shown.start, end: shown.end))
    }

    private func mark(from start: BookPosition, to end: BookPosition, _ action: BookMarkAction, sendsQuote: Bool = true) {
        guard let book, start < end else { return }
        switch action {
        case .reference, .annotate, .linkNote:
            guard book.chapters.indices.contains(start.chapter) else { return }
            let text = book.excerpt(from: start, to: end)
            guard !text.isEmpty else { return }
            onReference(BookQuoteDrag(link: BookLink(bookID: book.id, start: start, end: end),
                                      text: String(text.prefix(BookQuoteDrag.maxText)), title: book.title,
                                      chapter: book.chapters[start.chapter].title,
                                      sourcePage: book.source == .pdf ? book.sourcePage(at: start) : nil), action)
            return
        case .openNote:
            return
        case .attach:
            guard let orphan = reattaching else { return }
            attach(orphan, start: start, end: end)
            return
        case .remove:
            state.annotations.removeAll { mark in mark.start < end && start < mark.end }
        case .highlight, .underline, .quote:
            if action == .quote {
                let link = BookLink(bookID: book.id, start: start, end: end)
                switch state.quoteStatus(link, in: book) {
                case .invalid:
                    message = "The passage is no longer available. Select it again in the book."
                    return
                case .full:
                    message = sendsQuote ? "Remove a mark before quoting another passage."
                        : "The note was saved, but the book has reached its limit for marks."
                    return
                case .existing:
                    if !sendsQuote { return }
                case .available:
                    break
                }
                // Only the notebook's success notification may create the reader mark.
                if sendsQuote {
                    let text = book.excerpt(from: start, to: end)
                    guard !text.isEmpty else { return }
                    onQuote(BookQuote(book: book, link: link, text: text, chapter: book.chapters[start.chapter].title,
                                      sourcePage: book.source == .pdf ? book.sourcePage(at: start) : nil))
                    return
                }
            }
            let text = book.excerpt(from: start, to: end)
            guard state.annotations.count < BookState.maxAnnotations else { message = "This book has the most marks it can hold."; return }
            let style: BookAnnotation.Style = action == .underline ? .underline : .highlight
            let context = BookAnchoring.context(start: start, end: end, in: book)
            state.annotations.append(BookAnnotation(style: style, colorHex: action == .quote ? Self.quoteColor : markColor,
                                                    start: start, end: end, excerpt: String(text.prefix(2000)), created: Date(),
                                                    prefix: context?.prefix, suffix: context?.suffix))
            if action != .quote { Haptics.tap() }
        }
        persist()
        rebuild()
    }

    // MARK: Refreshing from the file

    func persist() {
        if let book, let position = state.position, let progressIndex {
            state.progress = progressIndex.fraction(at: position, in: book)
        }
        state.lastRead = Date()
        do { try library.saveState(state, for: bookID) } catch { message = "Your place and marks could not be saved." }
    }
}
