import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import PencilKit
import UniformTypeIdentifiers
import PDFKit

// Index pages, books, template updates and new pages, split from DomainWorkspace.swift.
extension DomainWorkspace {
    func saveIndex(_ query: PageIndexQuery, pageID: UUID?) {
        if let pageID, var updated = model.document.pages.first(where: { $0.id == pageID }) {
            updated.indexQuery = query
            model.execute([.replacePage(PageIndex.refreshed(updated, in: model.document))])
        } else {
            var made = PageIndex.page(query, in: model.document)
            made.sectionID = page.sectionID
            model.execute([.insertPage(made, after: page.id), .selectPage(made.id)])
        }
        Haptics.tap()
    }

    /// An index page rewrites its list when it is opened, if the pages it lists have changed.
    func refreshIndexPage() {
        guard page.indexQuery != nil else { return }
        let refreshed = PageIndex.refreshed(page, in: model.document)
        if refreshed != page { model.execute([.replacePage(refreshed)]) }
    }

    // MARK: Books

    func bookPane(_ id: UUID) -> some View {
        BookReaderView(library: BookLibrary(notebooks: model.root), fontsRoot: model.root, bookID: id, jump: $bookJump,
                       onQuote: { addQuote($0) }, onClose: { readingBookID = nil },
                       onReference: { passage, action in
                           guard readingBookID == passage.link.bookID else { return }
                           pinnedPassage = passage
                           passageFolded = false
                           notesOpen = true
                           notesExpanded = true
                           if action == .annotate { placeQuote(passage, at: nil) }
                           if action == .linkNote {
                               if linkTargets(for: passage).isEmpty {
                                   showToast("Open a page with a text note, then use Quote actions to link it.", symbol: "link")
                               } else {
                                   choosingLink = true
                               }
                           }
                       },
                       onNotesPages: { title, texts in
                           addNotesPages(texts, name: "Highlights · " + title, properties: ["Book": String(title.prefix(PageProperties.maxValueLength))])
                       },
                       onOpenNote: { openQuotedNote($0) },
                       onQuoteInView: { followQuote($0) })
            .id(id)
    }

    func toggleBook() {
        readingBookID = readingBookID == nil ? model.document.bookID : nil
    }

    /// Converts an EPUB or PDF to a reflowable book away from the main thread, then opens a notes notebook beside it.
    /// The same file imported again opens the book already in the Library; a book with nearly
    /// the same title and author asks first.
    func importBook(_ data: Data, name: String, isPDF: Bool, skipUnreadable: Bool = false) {
        let books = BookLibrary(notebooks: model.root)
        Task {
            let found: (hash: String, existing: UUID?) = await Task.detached(priority: .userInitiated) {
                let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                let existing = books.book(withHash: hash)
                if let existing, books.original(existing) == nil {
                    // EPUB books added before 1.1 were kept without their file (KAN-59).
                    try? data.write(to: books.originalURL(existing, isPDF ? .pdf : .epub), options: .atomic)
                }
                return (hash, existing)
            }.value
            let hash = found.hash
            if let existing = found.existing, let book = books.load(existing) {
                showToast("“\(book.title)” is already in your Library", symbol: "books.vertical")
                let start = books.state(existing).position ?? BookPosition(chapter: 0, block: 0, offset: 0)
                openBookHit(readingNotebook(for: existing), BookLink(bookID: existing, start: start, end: start))
                return
            }
            let space = model.availableCapacity, operation = StorageGuard.Operation.importing(bytes: Int64(data.count))
            if let warning = StorageGuard.warning(available: space, for: operation) {
                // Too little room stops the import before anything is written (KAN-26).
                showToast(warning, symbol: "externaldrive.badge.exclamationmark")
                if StorageGuard.blocks(available: space, for: operation) { return }
            }
            showToast("Converting “\(name)”…", symbol: "book")
            do {
                let converted: (book: ReflowBook, images: [String: Data], skipped: [Int]) = try await Task.detached(priority: .userInitiated) {
                    if isPDF { return try BookImport.pdf(data, title: name, skipUnreadable: skipUnreadable) }
                    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("epub")
                    try data.write(to: temporary)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    let book = try BookImport.epub(temporary, fallback: name)
                    return (book.book, book.images, [])
                }.value
                if let note = UnreadablePages.note(converted.skipped) { showToast(note, symbol: "exclamationmark.triangle") }
                let pending = PendingBookImport(book: converted.book, images: converted.images, original: data, sha256: hash)
                if let similar = books.similarBook(title: converted.book.title, author: converted.book.author) {
                    pending.similar = similar
                    pendingBookImport = pending
                } else {
                    finishBookImport(pending)
                }
            } catch BookImport.Failure.invalidPage(let page) where isPDF && !skipUnreadable {
                unreadablePDF = UnreadablePDFImport(data: data, name: name, asBook: true, page: page)
            } catch {
                model.status = StorageGuard.isOutOfSpace(error) ? StorageGuard.failed("Book import", error)
                    : "The book could not be imported. \(error.localizedDescription)"
                statusAlert = true
            }
        }
    }

    /// Imports the PDF again, leaving out the pages that cannot be read.
    func importSkippingUnreadable(_ failed: UnreadablePDFImport) {
        if failed.asBook {
            importBook(failed.data, name: failed.name, isPDF: true, skipUnreadable: true)
        } else {
            model.importPDF(failed.data, title: failed.name, skipUnreadable: true)
            statusAlert = true
        }
    }

    /// Saves a converted book with what identifies its file, and opens notes beside it.
    func finishBookImport(_ pending: PendingBookImport) {
        let books = BookLibrary(notebooks: model.root)
        do {
            try books.save(pending.book, images: pending.images, original: pending.original)
            try? books.saveIdentity(BookIdentity(sha256: pending.sha256, title: pending.book.title, author: pending.book.author), for: pending.book.id)
            openReadingNotebook(for: pending.book)
        } catch {
            model.status = "The book could not be imported. \(error.localizedDescription)"
            statusAlert = true
        }
    }

    /// Opens the book already in the Library instead of importing a near copy.
    func openSimilarBook(_ pending: PendingBookImport) {
        guard let id = pending.similar else { return }
        let start = BookLibrary(notebooks: model.root).state(id).position ?? BookPosition(chapter: 0, block: 0, offset: 0)
        openBookHit(readingNotebook(for: id), BookLink(bookID: id, start: start, end: start))
    }

    /// Whether this notebook holds PDF pages that could be read as a reflowed book.
    var canReflowNotebook: Bool {
        model.document.bookID == nil && !NotebookBook.pdfPages(model.document).isEmpty
    }

    /// Turns this PDF notebook's pages into a reflowed book read beside it (E8). The notebook
    /// keeps its pages and writing; the book is linked to it like any imported book.
    func reflowNotebook() {
        let printed = Set(NotebookBook.pdfPages(model.document))
        let sources = model.document.pages.filter { printed.contains($0.id) }.compactMap(\.pdfBackground)
        guard !sources.isEmpty, model.document.bookID == nil else { return }
        let title = model.document.title
        showToast("Converting “\(title)”…", symbol: "book")
        let books = BookLibrary(notebooks: model.root)
        let notebookID = model.document.id
        Task {
            do {
                let made: (book: ReflowBook, images: [String: Data], original: Data) = try await Task.detached(priority: .userInitiated) {
                    let merged = PDFDocument()
                    for data in sources {
                        guard let one = PDFDocument(data: data), one.pageCount > 0 else { throw BookImport.Failure.invalid }
                        for index in 0..<one.pageCount {
                            guard let page = one.page(at: index), PDFGeometry.usable(page.bounds(for: .cropBox)) else {
                                throw BookImport.Failure.invalidPage(merged.pageCount + 1)
                            }
                            merged.insert(page, at: merged.pageCount)
                        }
                    }
                    guard merged.pageCount > 0, let bytes = merged.dataRepresentation() else { throw BookImport.Failure.invalid }
                    let converted = try BookImport.pdf(bytes, title: title)
                    return (converted.book, converted.images, bytes)
                }.value
                try books.save(made.book, images: made.images, original: made.original)
                guard model.document.id == notebookID else { return }
                model.execute([.setBook(made.book.id)])
                readingBookID = made.book.id
                if let p = NotebookBook.sourcePage(of: page.id, in: model.document),
                   let position = made.book.position(forSourcePage: p) {
                    bookJump = BookLink(bookID: made.book.id, start: position, end: position)
                }
                showToast("“\(title)” can now be read reflowed", symbol: "book")
            } catch {
                model.status = "This notebook could not be turned into a book. Scanned pages without text cannot be reflowed yet. \(error.localizedDescription)"
                statusAlert = true
            }
        }
    }

    /// The notebook kept beside a book: the open one first, then from the notebooks' summaries.
    func readingNotebook(for bookID: UUID) -> UUID? {
        if model.document.bookID == bookID { return model.document.id }
        for id in model.books {
            if let open = model.openDocument(id) {
                if open.bookID == bookID { return id }
            } else if (try? model.package(id).summary())?.bookID == bookID {
                return id
            }
        }
        return nil
    }

    /// Opens a passage found by searching the Library (E10): beside its reading notebook, or in
    /// a new one when the book has none.
    func openBookHit(_ notebook: UUID?, _ link: BookLink) {
        if let notebook, model.books.contains(notebook) {
            if notebook != model.document.id {
                openFromLibrary(notebook)
                guard model.document.id == notebook else { return }
            }
            library = false
        } else if model.document.bookID != link.bookID {
            guard let book = BookLibrary(notebooks: model.root).load(link.bookID) else {
                model.status = "This book could not be opened. It may have been removed."
                statusAlert = true
                return
            }
            openReadingNotebook(for: book)
        }
        library = false
        guard model.document.bookID == link.bookID else { return }
        readingBookID = link.bookID
        notesExpanded = false
        bookJump = link
    }

    /// Opens the book at the page of the PDF shown in the notebook.
    func openPageInBook() {
        guard let bookID = model.document.bookID, let number = NotebookBook.sourcePage(of: page.id, in: model.document),
              let book = BookLibrary(notebooks: model.root).load(bookID), let position = book.position(forSourcePage: number) else { return }
        bookJump = BookLink(bookID: bookID, start: position, end: position)
        readingBookID = bookID
    }

    /// `openBook` false (simulator tests only) makes the notebook without opening the book, so
    /// nothing has to close it again afterwards and race a first tap on Read.
    func openReadingNotebook(for book: ReflowBook, openBook: Bool = true) {
        let cardID = StarterTemplates.all.first { $0.name == "Book card" }?.id
        let card = templateLibrary.load().first { $0.id == cardID } ?? StarterTemplates.all.first { $0.id == cardID }
        var first = card?.instantiate(context: TemplateClock.context(pageNumber: 1, notebook: book.title),
                                      values: ["Book": book.title, "Author": book.author ?? ""]) ?? DomainPage()
        if card == nil { first.properties = ["Book": String(book.title.prefix(PageProperties.maxValueLength))] }
        guard model.newReadingNotebook(title: book.title, bookID: book.id, firstPage: Self.writable(first)) else {
            statusAlert = true
            return
        }
        model.synchronizeAssets()
        model.assignSpace(model.document.id, to: .reading)
        library = false
        if openBook { readingBookID = book.id }
        showToast("“\(book.title)” is ready", symbol: "book")
    }

    /// Puts a quoted passage on the current page below what is already written, linked to its place in the book.
    /// Pages of generated notes after the current page (E12), such as a book's highlights or a
    /// weekly review, in one undo step. Each holds one text box; the first is opened.
    func addNotesPages(_ texts: [String], name: String, properties: [String: String]?) {
        var commands: [DomainCommand] = []
        var after = page.id
        var first: UUID?
        let paper = model.document.paperSource(for: page) ?? DomainPage()
        for (i, text) in texts.prefix(60).enumerated() {
            var made = DomainPage().inheritPaper(from: paper)
            made.name = String((i == 0 ? name : name + " (\(i + 1))").prefix(120))
            made.width = page.width
            made.height = page.height
            made.printDPI = page.printDPI
            var layer = DomainLayer(name: "Notes", kind: .text, payload: Data(text.utf8))
            layer.textBox = TextBoxStyle.standard(on: made)
            made.layers = [layer]
            if let properties, PageProperties.valid(properties) { made.properties = properties }
            commands.append(.insertPage(made, after: after))
            after = made.id
            if first == nil { first = made.id }
        }
        guard let first else { return }
        model.execute(commands)
        selectPage(first)
        Haptics.tap()
        showToast(commands.count == 1 ? "Page added" : "\(commands.count) pages added", symbol: "doc.text", undo: { model.undo() })
    }

    func addQuote(_ quote: BookQuote) {
        placeQuote(BookQuoteDrag(link: quote.link, text: quote.text, title: quote.book.title,
                                 chapter: quote.chapter, sourcePage: quote.sourcePage), at: nil)
    }

    func linkTargets(for passage: BookQuoteDrag) -> [DomainLayer] {
        page.linkableNotes(for: passage.link)
    }

    func relinkQuote(_ id: UUID, to passage: BookQuoteDrag) {
        guard passage.link.bookID == readingBookID,
              linkTargets(for: passage).contains(where: { $0.id == id }) else {
            showToast("That note is no longer available on this page.", symbol: "link")
            return
        }
        var updated = page
        guard LayerTree.edit(&updated.layers, id, { $0.bookLink = passage.link }) else { return }
        model.execute([.replacePage(updated)])
        guard LayerTree.find(page.layers, id)?.bookLink == passage.link else {
            statusAlert = true
            return
        }
        NotificationCenter.default.post(name: .grimoireQuoteDropped, object: nil, userInfo: ["link": passage.link])
        showToast("Note linked to this passage", symbol: "link", undo: { model.undo() })
    }

    /// A quote on the current page. Without `point` it goes below what is already written;
    /// dragged from the book it lands where it was dropped, `point` being on the page.
    func placeQuote(_ quote: BookQuoteDrag, at point: CGPoint?) {
        guard var updated = model.document.pages.first(where: { $0.id == page.id }) else { return }
        let chapter: String? = quote.chapter == quote.title ? nil : quote.chapter
        let place = [quote.title, chapter, quote.sourcePage.map { "p. \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")
        let passage = quote.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let text = "“\(passage)”\n*— \(place)*"
        var box = TextBoxStyle.standard(on: updated)
        box.size = 15
        box.face = .serif
        // Below everything already on the page, handwriting included; on a new page after
        // this one when it would not fit, so a quote never lands on top of notes.
        let lowest = Self.lowestContent(on: updated)
        let needed = Self.textHeight(text, box: box)
        var onNewPage = false
        var newNib: UUID?
        let sourceID = updated.id
        if let point {
            // Where it was dropped, kept on the page; an endless page grows rather than clip it.
            let top = max(box.x * 0.5, Double(point.y) - 12)
            if top + needed > updated.height - box.x, updated.kind == .infinite,
               let grown = Self.grown(updated, by: top + needed + box.x - updated.height) {
                updated = grown
            }
            box.y = min(top, max(box.x * 0.5, updated.height - box.x - needed))
        } else if lowest > 0 {
            let top = lowest + 24
            if top + needed <= updated.height - box.x {
                box.y = top
            } else if updated.kind == .infinite, let grown = Self.grown(updated, by: top + needed + box.x - updated.height) {
                // An endless page grows to hold the quote rather than starting another.
                updated = grown
                box.y = top
            } else {
                let created = model.document.newPage(following: updated, layers: writingLayersForNewPage())
                newNib = created.setupNib
                updated = created.page
                box = TextBoxStyle.standard(on: updated)
                box.size = 15
                box.face = .serif
                onNewPage = true
            }
        }
        var layer = DomainLayer(name: "Quote", kind: .text, payload: Data(text.utf8))
        layer.textBox = box
        layer.bookLink = quote.link
        updated.layers.append(layer)
        if updated.properties?["Book"] == nil {
            var properties = updated.properties ?? [:]
            properties["Book"] = String(quote.title.prefix(PageProperties.maxValueLength))
            if properties.count <= PageProperties.maxCount { updated.properties = properties }
        }
        if onNewPage {
            model.execute([.insertPage(updated, after: sourceID), .selectPage(updated.id)])
        } else {
            model.execute([.replacePage(updated)])
        }
        guard let accepted = model.document.pages.first(where: { $0.id == updated.id }),
              LayerTree.find(accepted.layers, layer.id)?.bookLink == quote.link else {
            statusAlert = true
            return
        }
        if let newNib { writingLayers[accepted.id] = newNib }
        let notice = onNewPage ? "Quote added on a new page" : (point == nil ? "Quote added to the page" : "Quote placed")
        showToast(notice, symbol: "text.quote", undo: { model.undo() })
        Haptics.tap()
        if quoteGuideStep == 0 && pinnedPassage?.link == quote.link { quoteGuideStep = 1 }
        // The book marks the passage as quoted (a dragged one is not marked yet), so it leads back here.
        NotificationCenter.default.post(name: .grimoireQuoteDropped, object: nil, userInfo: ["link": quote.link])
    }

    /// The book came to a passage quoted in these notes: turn the notes to its page, unless
    /// the notes were written in during the last half minute or following is turned off.
    func followQuote(_ link: BookLink) {
        guard notesFollowBook, notesOpen, !notesExpanded, Date().timeIntervalSince(model.lastEdit) > 30 else { return }
        let matches = FrameMonitor.shared.measureLookup {
            link.notePageIDs(in: model.document.pages, limit: 2)
        }
        guard matches.count == 1, let found = matches.first, found != page.id else { return }
        let back = page.id
        model.execute([.selectPage(found)])
        showToast("Notes turned to this passage's quote", symbol: "text.quote", undo: { selectPage(back) })
    }

    /// An endless page made longer by at least `extra` points, nothing on it moving; nil when
    /// it cannot grow.
    static func grown(_ page: DomainPage, by extra: Double) -> DomainPage? {
        var sizes: [UUID: (width: Double, height: Double)] = [:]
        for row in LayerTree.rows(page.layers) where row.layer.kind == .image {
            if let data = row.layer.payload, let image = UIImage(data: data) {
                sizes[row.layer.id] = (Double(image.size.width * image.scale), Double(image.size.height * image.scale))
            }
        }
        return try? page.extended(by: max(EndlessPage.step(for: page), extra.rounded(.up)), imageSizes: sizes)
    }

    /// The quotes on a page that point back into a book, in page order, top to bottom.
    static func quotes(on page: DomainPage) -> [(id: UUID, text: String, link: BookLink)] {
        LayerTree.rows(page.layers).compactMap { row -> (id: UUID, text: String, link: BookLink, y: Double)? in
            guard row.layer.kind == .text, let link = row.layer.bookLink else { return nil }
            let text = row.layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let y: Double = row.layer.textBox?.y ?? 0
            return (id: row.layer.id, text: text, link: link, y: y)
        }
        .sorted { $0.y < $1.y }
        .map { (id: $0.id, text: $0.text, link: $0.link) }
    }

    /// From a quoted passage in the book to its note: the page holding the quote, beside the book.
    func openQuotedNote(_ link: BookLink) {
        let matches = FrameMonitor.shared.measureLookup {
            link.notePageIDs(in: model.document.pages)
        }
        guard let found = matches.first else {
            showToast("This passage's note is not in \(model.document.title)", symbol: "note.text")
            return
        }
        if quoteGuideStep == 1 { quoteGuideStep = 2 }
        if matches.count > 1 {
            linkedNotePages = matches
            return
        }
        showLinkedNote(found)
    }

    func showLinkedNote(_ id: UUID) {
        openingLinkedNote = !notesOpen
        selectPage(id)
        notesOpen = true
        Haptics.tap()
    }

    /// How far down the page its text and handwriting reach, in page points; 0 when empty.
    static func lowestContent(on page: DomainPage) -> Double {
        var bottom = 0.0
        for row in LayerTree.rows(page.layers) where row.layer.visible {
            let layer = row.layer
            switch layer.kind {
            case .text:
                guard let box = layer.textBox else { continue }
                let text = layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                bottom = max(bottom, box.y + textHeight(text, box: box))
            case .vectorInk:
                guard let artwork = try? VectorInkArtwork.decode(layer.payload) else { continue }
                for stroke in artwork.strokes {
                    for sample in stroke.samples { bottom = max(bottom, sample.y + sample.radius) }
                }
            case .ink:
                guard let data = layer.payload, let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty else { continue }
                bottom = max(bottom, Double(drawing.bounds.maxY))
            default:
                continue
            }
        }
        return bottom
    }

    /// A text box's height, roughly: its lines at about half its size per character.
    static func textHeight(_ text: String, box: TextBoxStyle) -> Double {
        let perLine = max(1, box.width / (box.size * 0.5))
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .reduce(0.0) { $0 + max(1, (Double($1.count) / perLine).rounded(.up)) }
        return lines * box.size * 1.45
    }

    func pagesMade(from template: PageTemplate) -> Int {
        model.document.pages.filter { $0.templateID == template.id }.count
    }

    /// Brings every page of this notebook made from the template up to date with it, in one undo step.
    func updatePages(from template: PageTemplate) {
        var commands: [DomainCommand] = []
        for (index, page) in model.document.pages.enumerated() where page.templateID == template.id {
            let context = TemplateClock.context(pageNumber: index + 1, notebook: model.document.title)
            let updated = template.updating(page, context: context)
            if updated != page { commands.append(.replacePage(updated)) }
        }
        guard !commands.isEmpty else { return }
        model.execute(commands)
        model.synchronizeAssets()
        Haptics.tap()
    }

    /// Brings pages made from the template up to date in every notebook (E8).
    func updatePagesEverywhere(from template: PageTemplate) {
        guard templateUpdateTotal == nil else { return }
        templateUpdateDone = 0
        templateUpdateTotal = 0
        Task {
            let result = await model.updateEverywhere(template) { done, total in
                templateUpdateDone = done
                templateUpdateTotal = total
            }
            templateUpdateTotal = nil
            model.synchronizeAssets()
            let undo: (() -> Void)? = result.pages == 0 ? nil : {
                if result.openChanged { model.undo() }
                if let copies = result.copies { _ = model.restoreSafetyCopies(copies) }
                showToast("Pages put back as they were", symbol: "arrow.uturn.backward")
            }
            if result.failed > 0 {
                model.status = "Updated \(result.pages) page\(result.pages == 1 ? "" : "s"); \(result.failed) notebook\(result.failed == 1 ? "" : "s") could not be updated."
                statusAlert = true
            } else if result.pages == 0 {
                showToast("No pages needed updating", symbol: "checkmark")
            } else {
                showToast("Updated \(result.pages) page\(result.pages == 1 ? "" : "s") in \(result.notebooks) notebook\(result.notebooks == 1 ? "" : "s")",
                          symbol: "arrow.triangle.2.circlepath", undo: undo)
            }
            Haptics.tap()
        }
    }

    /// Shown while pages are updated across the Library; it keeps notebooks from being opened meanwhile.
    var templateUpdateOverlay: some View {
        ZStack {
            ReleaseAppearance.ink.opacity(0.18).ignoresSafeArea()
            VStack(spacing: 10) {
                Text("Updating pages in every notebook").manuscriptText(.headline)
                if let total = templateUpdateTotal, total > 0 {
                    ProgressView(value: Double(templateUpdateDone), total: Double(total))
                    Text("\(templateUpdateDone) of \(total) notebooks checked").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted).monospacedDigit()
                } else {
                    ProgressView()
                }
                Text("Each changed notebook is copied first, so Undo can put it back.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .padding(ReleaseAppearance.Spacing.inset)
            .frame(maxWidth: 360)
            .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card, style: .continuous))
        }
        .accessibilityElement(children: .combine)
    }

    /// Layers for the active tool on a new page.
    func writingLayersForNewPage() -> [DomainLayer] {
        var next = DomainPage()
        if toolMode == .write {
            if let layer = currentLayer, activeWritingLayer != nil, layer.isWritingBrushLayer,
               let definition = layer.brushDefinition {
                next.layers = []
                _ = next.applyWritingBrush(definition, size: sizeDraft, color: layer.inkRGBA, preferred: nil)
            } else {
                var pen = DomainLayer.vectorInk()
                if let source = currentLayer, source.kind == .vectorInk {
                    pen.brushSize = source.brushSize
                    pen.vectorBrushProfile = source.vectorBrushProfile
                    pen.inkRGBA = source.inkRGBA
                }
                next.layers = [pen]
            }
        } else if let brush = activeBrush, let definition = try? JSONEncoder().encode(brush) {
            next.layers[0].brushDefinition = definition
            next.layers[0].brushSize = sizeDraft
            next.layers[0].name = "Drawing"
        } else {
            next.layers = [.vectorInk()]
            next.layers[0].vectorBrushProfile = currentLayer?.vectorBrushProfile
            next.layers[0].brushSize = currentLayer?.kind == .vectorInk ? sizeDraft : 3
        }
        return next.layers
    }

    func appendPage(template: PaperPreset? = nil, image: Data? = nil) {
        // Layers for the active tool; paper, section and setup come from DomainDocument.newPage.
        let layers = writingLayersForNewPage()
        let created = model.document.newPage(following: page, layers: layers, template: template, image: image)
        if let nib = created.setupNib { writingLayers[created.page.id] = nib }
        model.execute([.addPage(created.page), .selectPage(created.page.id)])
        closePanels()
        Haptics.tap()
    }

    /// A first page with somewhere to write: templates made only of text boxes get an ink layer.
    static func writable(_ page: DomainPage) -> DomainPage {
        var page = page
        let drawable = LayerTree.rows(page.layers).contains { row in
            [.ink, .vectorInk, .raster].contains(row.layer.kind) && row.layer.assetID == nil
        }
        if !drawable { page.layers.append(.vectorInk()) }
        return page
    }

    /// The Library's quick starts: a labelled notebook opened on a starter page, or a book to read.
    func quickStart(_ space: LibrarySpace) {
        if space == .reading { openFileImport(.book); return }
        let name = space == .work ? "Daily log" : "Moon journal"
        let title = space == .work ? "Work notes" : "Grimoire"
        let template = templateLibrary.load().first { $0.name == name && $0.collection == space.templateCollection }
            ?? StarterTemplates.all.first { $0.name == name }
        let first = template?.instantiate(context: TemplateClock.context(pageNumber: 1, notebook: title), values: [:]) ?? DomainPage()
        guard model.newNotebook(title: title, firstPage: Self.writable(first)) else { statusAlert = true; return }
        model.synchronizeAssets()
        model.assignSpace(model.document.id, to: space)
        rememberToolMode(.write)
        library = false
    }
}

/// A converted book not yet saved, and the similar book already in the Library.
/// A PDF whose import stopped at a page that cannot be read safely, kept so it can be imported without that page.
struct UnreadablePDFImport: Identifiable {
    let id = UUID()
    let data: Data
    let name: String
    let asBook: Bool
    let page: Int
}

final class PendingBookImport: Identifiable {
    let id = UUID()
    let book: ReflowBook
    let images: [String: Data]
    let original: Data?
    let sha256: String
    var similar: UUID?
    init(book: ReflowBook, images: [String: Data], original: Data?, sha256: String) {
        self.book = book
        self.images = images
        self.original = original
        self.sha256 = sha256
    }
}
