import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

// Colours, palettes, daily note and command palette, split from DomainWorkspace.swift.
extension DomainWorkspace {
    var palettes:[NotebookPalette]{(try? JSONDecoder().decode([NotebookPalette].self,from:Data(paletteJSON.utf8))) ?? []}
    func savePalettes(_ values:[NotebookPalette]){if let bytes=try? JSONEncoder().encode(values){paletteJSON=String(decoding:bytes,as:UTF8.self)}}
    func currentHex()->String?{var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0;guard UIColor(inkColor).getRed(&r,green:&g,blue:&b,alpha:&a) else{return nil};return ColorHex.string(red:Double(r),green:Double(g),blue:Double(b))}
    // MARK: Daily note

    /// Opens today's page in the journal notebook, creating the notebook or the page when missing.
    func openTodayPage() {
        closePanels()
        let today = DailyNote.title(for: Date())
        let remembered = UUID(uuidString: dailyNotebookID)
        guard let journal = DailyNote.notebook(ids: model.books, remembered: remembered, title: { model.title($0) }) else {
            guard model.newBook(title: DailyNote.notebookTitle, paper: "Ruled") else { return }
            rememberToolMode(.write)
            dailyNotebookID = model.document.id.uuidString
            var first = model.document.pages[0]
            first.name = today
            model.execute([.replacePage(first)])
            Haptics.tap()
            showToast("New Journal · " + today, symbol: "calendar.badge.plus")
            return
        }
        guard model.open(journal) else { return }
        dailyNotebookID = journal.uuidString
        if let existing = DailyNote.page(in: model.document, titled: today) {
            if existing != page.id { model.execute([.selectPage(existing)]) }
            showToast(today, symbol: "calendar")
            return
        }
        guard let last = model.document.pages.last else { return }
        var created = model.document.newPage(following: last, layers: [.vectorInk()]).page
        created.name = today
        model.execute([.addPage(created), .selectPage(created.id)])
        Haptics.tap()
        showToast("Today's page added", symbol: "calendar.badge.plus")
    }

    // MARK: Command palette

    func setPaper(_ style: NotebookPaperStyle) {
        edit { $0.paperStyle = style.rawValue }
    }

    var paletteCommands: [PaletteCommand] {
        var list: [PaletteCommand] = []
        // Page
        list.append(PaletteCommand("page.add", "Add page", section: "Page", symbol: "plus", shortcut: "⇧⌘N", keywords: ["new page"]) { newPage() })
        list.append(PaletteCommand("page.template", "Add page from template", section: "Page", symbol: "doc.richtext", keywords: ["template", "new page", "fields"]) { choosingPageTemplate = true })
        list.append(PaletteCommand("page.paper", "Add page with paper", section: "Page", symbol: "doc.on.doc", keywords: ["paper", "new page"]) { refreshPaperPresets(); choosingPaper = true })
        list.append(PaletteCommand("page.save-template", "Save page as template", section: "Page", symbol: "doc.badge.plus", keywords: ["template", "component"]) { savingTemplatePage = page })
        if model.document.bookID != nil {
            list.append(PaletteCommand("book.read", readingBookID == nil ? "Read the book" : "Close the book", section: "Book", symbol: "book", keywords: ["read", "epub", "pdf", "reader"]) { toggleBook() })
        }
        if canReflowNotebook {
            list.append(PaletteCommand("book.reflow", "Read this PDF reflowed", section: "Book", symbol: "text.book.closed", keywords: ["reflow", "pdf", "book", "font", "reader"]) { reflowNotebook() })
        }
        if model.document.bookID != nil, NotebookBook.sourcePage(of: page.id, in: model.document) != nil {
            list.append(PaletteCommand("book.this-page", "Open this page in the book", section: "Book", symbol: "book.pages", keywords: ["reflow", "page", "reader"]) { openPageInBook() })
        }
        if let link = currentLayer?.bookLink {
            list.append(PaletteCommand("book.open-quote", "Open quote in the book", section: "Book", symbol: "text.quote", keywords: ["quote", "source", "passage"]) {
                bookJump = link
                readingBookID = link.bookID
                notesOpen = true
            })
        }
        list.append(PaletteCommand("pencil.command", "Draw a command", section: "Pencil", symbol: "scribble.variable", keywords: ["sigil", "gesture", "symbol", "stroke", "shortcut"]) { drawingCommand = true })
        list.append(PaletteCommand("pencil.sigils", "Sigils and shortcut strokes", section: "Pencil", symbol: "sparkle", keywords: ["sigil", "gesture", "symbol", "record"]) { editingSigils = true })
        list.append(PaletteCommand("view.page-card", pageCardOpen ? "Hide the page card" : "Show the page card", section: "View", symbol: "sidebar.right", keywords: ["page", "card", "fields", "properties", "tags", "backlinks", "template", "inspector"]) { pageCardOpen.toggle() })
        list.append(PaletteCommand("view.floating-tools", floatingTools ? "Put tools in the top bar" : "Float the tools over the page", section: "View", symbol: "rectangle.on.rectangle", keywords: ["toolbar", "island", "tools", "floating"]) { floatingTools.toggle() })
        list.append(PaletteCommand("page.index", "New index page", section: "Page", symbol: "list.bullet.rectangle", keywords: ["index", "table", "list", "properties", "query"]) { editingIndex = IndexEdit(pageID: nil) })
        list.append(PaletteCommand("page.swatches", "Swatch book", section: "Page", symbol: "swatchpalette", keywords: ["ink", "pen", "color", "sample", "nib"]) { openSwatchBook() })
        if page.indexQuery != nil {
            list.append(PaletteCommand("page.index-edit", "Edit this index", section: "Page", symbol: "slider.horizontal.3", keywords: ["index", "query"]) { editingIndex = IndexEdit(pageID: page.id) })
        }
        list.append(PaletteCommand("page.properties", "Page properties", section: "Page", symbol: "list.bullet.rectangle", keywords: ["fields", "book", "tags"]) { editingProperties = page })
        let ribbonPage = model.document.ribbonPageID.flatMap { id in model.document.pages.contains { $0.id == id } ? id : nil }
        list.append(PaletteCommand("ribbon.go", "Go to the ribbon", section: "Page", symbol: "bookmark",
                                   keywords: ["bookmark", "marker", "ribbon"], enabled: ribbonPage != nil && ribbonPage != page.id) {
            if let ribbonPage { selectPage(ribbonPage) }
        })
        list.append(PaletteCommand("ribbon.place", "Mark this page with the ribbon", section: "Page", symbol: "bookmark.fill",
                                   keywords: ["bookmark", "marker", "ribbon"], enabled: ribbonPage != page.id) {
            handleRibbon(.placeHere, on: page.id)
        })
        list.append(PaletteCommand("edit.paste", "Paste", section: "Page", symbol: "doc.on.clipboard", shortcut: "⌘V",
                                   keywords: ["clipboard", "image", "text"]) { pasteClip() })
        list.append(PaletteCommand("edit.copy-layer", "Copy current layer", section: "Page", symbol: "doc.on.doc", shortcut: "⌘C",
                                   keywords: ["clipboard", "copy"], enabled: currentLayer != nil) { copySelection() })
        list.append(PaletteCommand("notebook.calendar", "Moon calendar", section: "Notebook", symbol: "moon.stars",
                                   keywords: ["moon", "sabbat", "calendar", "phase", "wheel of the year", "day"]) { showingCalendar = true })
        list.append(PaletteCommand("page.figures", "Sacred geometry figure", section: "Page", symbol: "seal",
                                   keywords: ["polygon", "star", "pentagram", "vesica", "seed of life", "flower of life",
                                              "magic square", "kamea", "sigil", "letter wheel", "geometry"]) { showingFigures = true })
        list.append(PaletteCommand("notebook.actions", "Actions", section: "Notebook", symbol: "checklist",
                                   keywords: ["todo", "to do", "tasks", "checkbox", "meeting", "action items"]) { showingActions = true })
        list.append(PaletteCommand("notebook.review", "Weekly review", section: "Notebook", symbol: "calendar.badge.checkmark",
                                   keywords: ["week", "review", "summary", "planning"]) { showingReview = true })
        list.append(PaletteCommand("notebook.correspondences", "Correspondence tables", section: "Notebook", symbol: "tablecells",
                                   keywords: ["herbs", "crystals", "planets", "colours", "colors", "table", "csv"]) { showingCorrespondences = true })
        list.append(PaletteCommand("page.contents", "Contents", section: "Page", symbol: "list.bullet.indent",
                                   keywords: ["table of contents", "chapters", "index", "outline"]) { showingContents = true })
        list.append(PaletteCommand("page.chapter", page.headingLevel == 1 ? "Remove page from contents" : "Mark page as a chapter",
                                   section: "Page", symbol: "bookmark.square", keywords: ["heading", "contents", "chapter"]) {
            edit { $0.heading = $0.headingLevel == 1 ? nil : 1 }
        })
        list.append(PaletteCommand("page.space", "Add space below", section: "Page", symbol: "arrow.down.to.line",
                                   keywords: ["extend", "longer", "endless", "infinite", "room"], enabled: page.pdfBackground == nil) { extendPage(page.id) })
        list.append(PaletteCommand("page.endless", page.kind == .infinite ? "Make page fixed length" : "Make page endless", section: "Page",
                                   symbol: "arrow.down.doc", keywords: ["infinite", "scroll", "grow"], enabled: page.pdfBackground == nil) {
            edit { $0.kind = $0.kind == .infinite ? .fixed : .infinite }
        })
        list.append(PaletteCommand("text.add", "Add text box", section: "Page", symbol: "textformat",
                                   keywords: ["type", "write", "heading", "list"]) { add(.text) })
        list.append(PaletteCommand("note.add", "Add sticky note", section: "Page", symbol: "note.text.badge.plus",
                                   keywords: ["post-it", "memo", "sticky"]) { addStickyNote() })
        list.append(PaletteCommand("page.today", "Today's page", section: "Page", symbol: "calendar", keywords: ["daily note", "journal", "diary", "today"]) { openTodayPage() })
        list.append(PaletteCommand("page.previous", "Previous page", section: "Page", symbol: "chevron.left", shortcut: "⌘[", enabled: pageIndex > 0) { navigate(-1) })
        list.append(PaletteCommand("page.next", "Next page", section: "Page", symbol: "chevron.right", shortcut: "⌘]", enabled: pageIndex + 1 < model.document.pages.count) { navigate(1) })
        list.append(PaletteCommand("page.settings", "Page settings", section: "Page", symbol: "doc.badge.gearshape", keywords: ["size", "resolution", "dpi", "setup", "paper", "templates", "defaults", "nib", "manuscript"]) { editingPageSettings = true })
        list.append(PaletteCommand("page.guides", "Edit calligraphy guides", section: "Page", symbol: "ruler", keywords: ["ruling", "x-height", "lines"]) { editingRuling = true })
        list.append(PaletteCommand("page.only", focus ? "Show toolbar" : "Page only", section: "Page", symbol: "viewfinder", shortcut: "⌃⌘F", keywords: ["focus", "full screen"]) { focus.toggle() })
        list.append(PaletteCommand("page.reference", floatingReference ? "Close reference window" : "Reference window", section: "Page", symbol: "photo.on.rectangle", keywords: ["reference", "image", "photo"]) {
            if page.referenceImage != nil { floatingReference.toggle() } else { choosingReferencePhoto = true }
        })
        list.append(PaletteCommand("page.clip", "Clip a photo", section: "Page", symbol: "paperclip", keywords: ["image", "picture", "attach"]) { choosingClipPhoto = true })
        list.append(PaletteCommand("page.scan", "Scan paper pages", section: "Page", symbol: "doc.viewfinder", keywords: ["scan", "camera", "digitize", "photo", "picture", "pdf", "paper", "import"]) { openScans() })
        list.append(PaletteCommand("page.zoom", "Writing zoom", section: "Page", symbol: "text.magnifyingglass", keywords: ["magnify"]) { openWritingZoom() })
        // Paper
        for style in NotebookPaperStyle.allCases {
            list.append(PaletteCommand("paper." + style.rawValue.lowercased(), style.rawValue + " paper", section: "Paper",
                                       symbol: "doc", keywords: ["paper", style.detail]) { setPaper(style) })
        }
        // Tools
        list.append(PaletteCommand("tool.pen", "Pen", section: "Tools", symbol: "pencil.line", keywords: ["write", "ink"]) { endHighlighter(); resumeInking() })
        list.append(PaletteCommand("tool.highlighter", highlighting ? "Stop highlighting" : "Highlighter", section: "Tools", symbol: "highlighter", keywords: ["marker"]) { if highlighting { endHighlighter() } else { startHighlighter() } })
        list.append(PaletteCommand("tool.eraser", "Eraser", section: "Tools", symbol: "eraser") { useEraser() })
        if currentLayer?.kind == .vectorInk {
            list.append(PaletteCommand("tool.knife", "Scribe's knife", section: "Tools", symbol: "eraser.line.dashed", keywords: ["scrape", "eraser", "trace", "palimpsest"]) { useKnife() })
        }
        list.append(PaletteCommand("tool.sample", "Sample a color from the page", section: "Tools", symbol: "eyedropper", keywords: ["eyedropper", "pick color"], enabled: !precisionMode) { pickingColor = true })
        list.append(PaletteCommand("tool.colors", "Colors", section: "Tools", symbol: "paintpalette", keywords: ["palette", "ink color"]) { colorSection = .wheel; colors = true })
        list.append(PaletteCommand("tool.brushes", "Brush Library", section: "Tools", symbol: "paintbrush.pointed", keywords: ["brushes", "procreate", "krita"]) { studio = true })
        list.append(PaletteCommand("tool.controls", "Tool controls", section: "Tools", symbol: "slider.horizontal.3", keywords: ["size", "opacity"]) { showingToolControls = true })
        list.append(PaletteCommand("tool.lasso", "Lasso", section: "Tools", symbol: "lasso", keywords: ["select"]) { toggleSelection(lasso: true) })
        list.append(PaletteCommand("tool.transform", "Transform", section: "Tools", symbol: "arrow.up.left.and.arrow.down.right", keywords: ["move", "scale"]) { toggleSelection(lasso: false) })
        list.append(PaletteCommand("tool.smudge", "Smudge", section: "Tools", symbol: "hand.draw", keywords: ["blend"]) { openSmudge() })
        if toolMode == .write, activeWritingLayer != nil, currentLayer?.isWritingBrushLayer == true {
            list.append(PaletteCommand("tool.writing-brush", "Writing brush settings", section: "Tools", symbol: "paintbrush.pointed", keywords: ["brush", "pen"]) {
                eraseInk = false
                smudgeInk = false
                showWritingBrushSettings = true
            })
        }
        if eraseInk && activeEraserBrush != nil {
            list.append(PaletteCommand("tool.round-eraser", "Use round eraser", section: "Tools", symbol: "circle", keywords: ["eraser"]) {
                if toolMode == .write {
                    writingEraserBrush = nil
                    writingEraserKey = nil
                } else {
                    eraserBrush = nil
                    eraserBrushKey = nil
                }
            })
        }
        list.append(PaletteCommand("edit.undo", "Undo", section: "Edit", symbol: "arrow.uturn.backward", shortcut: "⌘Z", enabled: model.history.canUndo) { model.undo() })
        list.append(PaletteCommand("edit.redo", "Redo", section: "Edit", symbol: "arrow.uturn.forward", shortcut: "⇧⌘Z", enabled: model.history.canRedo) { model.redo() })
        // Panels
        list.append(PaletteCommand("panel.layers", "Layers", section: "Panels", symbol: "square.on.square") { toggleLayers() })
        list.append(PaletteCommand("panel.pages", "Page thumbnails", section: "Panels", symbol: "square.grid.2x2", keywords: ["pages", "overview"]) { panelPlacement = .toolbarLeft; pages = true })
        list.append(PaletteCommand("panel.outline", "Notebook outline", section: "Panels", symbol: "list.bullet.indent", keywords: ["contents", "headings"]) { showingOutline = true })
        list.append(PaletteCommand("panel.links", "Links and backlinks", section: "Panels", symbol: "link", keywords: ["connections", "references"]) { connectionsCategory = "Links"; connected = true })
        list.append(PaletteCommand("panel.notebook-actions", "Notebook panel", section: "Panels", symbol: WorkspaceActionsSection.notebook.symbol) { openActions(.notebook) })
        list.append(PaletteCommand("panel.view", "View panel", section: "Panels", symbol: WorkspaceActionsSection.view.symbol) { openActions(.view) })
        list.append(PaletteCommand("panel.knowledge", "Knowledge panel", section: "Panels", symbol: WorkspaceActionsSection.knowledge.symbol) { openActions(.knowledge) })
        list.append(PaletteCommand("view.companion-pad", padShown ? "Hide companion pad" : "Companion pad", section: "View", symbol: "circle.grid.2x2", keywords: ["pad", "buttons"]) { padShown.toggle() })
        // Work (the sidebar's Work space)
        list.append(PaletteCommand("work.now", "Now", section: "Work", symbol: "checklist.checked", keywords: ["today", "focus"]) { showingNow = true })
        list.append(PaletteCommand("work.capture", "Capture", section: "Work", symbol: "square.and.pencil", keywords: ["inbox", "quick note"]) { startCapture() })
        list.append(PaletteCommand("work.focus-timer", "Focus timer", section: "Work", symbol: "timer", keywords: ["pomodoro", "timer"]) { organiser.timerShown = true })
        // Shell
        list.append(PaletteCommand("shell.desks", "Desks", section: "Go", symbol: "rectangle.on.rectangle", keywords: ["desk", "pin", "reference"]) { openShell(.desks) })
        list.append(PaletteCommand("shell.lightbox", "Lightbox", section: "Go", symbol: "pencil.and.outline", keywords: ["calligraphy", "trace", "tracing", "paper", "blackletter", "gothic", "textura", "guide lines", "parallel"]) { openShell(.lightbox) })
        list.append(PaletteCommand("shell.home", "Home", section: "Go", symbol: "house", keywords: ["start", "recent"]) { openShell(.home) })
        list.append(PaletteCommand("shell.next-space", "Next space", section: "Go", symbol: "square.stack", shortcut: "⇧⌘S", keywords: ["space", "collection", "switch"]) { switchToNextSpace() })
        list.append(PaletteCommand("shell.spaces", "Edit spaces", section: "Go", symbol: "square.stack", keywords: ["space", "collection", "rename", "new space"]) { editingSpaces = true })
        list.append(PaletteCommand("shell.notebook", "Return to notebook", section: "Go", symbol: "book", keywords: ["back", "close library"]) { closeShell() })
        // Notebook
        if supportsMultipleWindows {
            list.append(PaletteCommand("notebook.new-window", "Open in new window", section: "Notebook", symbol: "rectangle.split.2x1", keywords: ["window", "split"]) { openNotebookWindow(model.document.id) })
        }
        if !returnTrail.isEmpty {
            list.append(PaletteCommand("page.back-passage", "Back to previous passage", section: "Page", symbol: "arrow.uturn.left", keywords: ["return", "back"]) { returnToPassage() })
        }
        list.append(PaletteCommand("library.import", "Import", section: "Notebook", symbol: "square.and.arrow.down", keywords: ["pdf", "epub", "files"]) { openImportChooser() })
        list.append(PaletteCommand("notebook.goto", "Go to notebook or page", section: "Notebook", symbol: "arrow.right.circle", shortcut: "⌘O", keywords: ["open", "switch"]) { switching = true })
        list.append(PaletteCommand("notebook.search", "Search notebooks", section: "Notebook", symbol: "magnifyingglass", shortcut: "⌘F", keywords: ["find"]) { searchSeed = ""; searching = true })
        list.append(PaletteCommand("notebook.export", "Export notebook", section: "Notebook", symbol: "square.and.arrow.up", shortcut: "⌘E", keywords: ["share", "pdf", "png", "save"]) { choosingExport = true })
        list.append(PaletteCommand("page.age", "Age the page", section: "Page", symbol: "hourglass", keywords: ["years", "old", "ink", "paper", "manuscript", "yellow", "brown"]) { agingPage = true })
        list.append(PaletteCommand("page.shade-ink", "Shade older ink", section: "Page", symbol: "drop", keywords: ["ink", "light", "dark", "shading", "living ink"]) { shadeOlderInk() })
        list.append(PaletteCommand("notebook.replay", "Replay page", section: "Notebook", symbol: "play.circle", keywords: ["time-lapse", "video", "playback", "strokes"]) { replayingPage = true })
        list.append(PaletteCommand("notebook.recognize", "Recognize handwriting", section: "Notebook", symbol: "text.viewfinder", keywords: ["ocr", "text"]) { recognizing = true })
        list.append(PaletteCommand("notebook.library", "Library", section: "Notebook", symbol: "books.vertical", shortcut: "⇧⌘L", keywords: ["notebooks", "home"]) { openLibrary() })
        list.append(PaletteCommand("notebook.new", "New notebook", section: "Notebook", symbol: "book.closed", keywords: ["create"]) { openNotebookSetup() })
        list.append(PaletteCommand("library.themes", "Themes", section: "Notebook", symbol: "number", keywords: ["tags", "topics", "suggested themes", "graph"]) { themesFocus = nil; showingThemes = true })
        list.append(PaletteCommand("library.backup", "Back up all notebooks", section: "Notebook", symbol: "externaldrive.badge.plus", keywords: ["backup", "save copy", "files"]) { makeBackup() })
        list.append(PaletteCommand("library.autobackup", "Automatic backups", section: "Notebook", symbol: "externaldrive", keywords: ["backup", "schedule", "daily", "weekly", "icloud", "folder"]) {
            settingsCategory = .storage
            settingsOpen = true
        })
        list.append(PaletteCommand("library.archive", "Export everything", section: "Notebook", symbol: "archivebox", keywords: ["archive", "zip", "library", "pdf", "highlights", "all notebooks"]) {
            settingsCategory = .storage
            settingsOpen = true
        })
        list.append(PaletteCommand("app.settings", "Settings", section: "App", symbol: "gearshape", shortcut: "⌘,", keywords: ["preferences"]) { settingsOpen = true })
        list.append(PaletteCommand("app.help", "Help", section: "App", symbol: "questionmark.circle", keywords: ["guide", "where", "how"]) {
            settingsCategory = .help
            settingsOpen = true
        })
        list.append(PaletteCommand("help.tour", "Take the tour", section: "Help", symbol: "signpost.right", keywords: ["walkthrough", "guide", "tutorial"]) { showingTour = true })
        return list
    }

    /// Runs a palette command by id, as the sidebar and the notebook's menus do (KAN-129).
    func runPaletteCommand(_ id: String) {
        guard let command = paletteCommands.first(where: { $0.id == id }), command.enabled else { return }
        // Toggles keep their panel state, as their More items did; everything else starts clean.
        let toggles: Set<String> = ["panel.layers", "tool.transform", "tool.smudge", "view.page-card",
                                    "view.companion-pad", "tool.round-eraser"]
        if !toggles.contains(id) { closePanels() }
        if shellPlace != nil && NavigationMap.closesShell(id) { closeShell() }
        command.run()
    }

    func swatchColor(hex: String) -> Color {
        let n = UInt32(hex, radix: 16) ?? 0
        return Color(red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, // content color
                     blue: Double(n & 255) / 255)
    }

    /// White on a dark swatch, near-black on a light one.
    func swatchMark(hex: String) -> Color {
        let n = UInt32(hex, radix: 16) ?? 0
        let red = Double((n >> 16) & 255) / 255
        let green = Double((n >> 8) & 255) / 255
        let blue = Double(n & 255) / 255
        let light = 0.299 * red + 0.587 * green + 0.114 * blue
        return light > 0.6 ? Color.black.opacity(0.7) : Color.white.opacity(0.9) // content color
    }

    /// Previous colour on the left (tap to go back to it) and the current colour on the right.
    /// The left half carries a back-arrow, so it needs no caption to explain it.
    var colorComparison: some View {
        let previous = colorAtOpen ?? currentHex() ?? "000000"
        let current = currentHex() ?? previous
        return HStack(spacing: 10) {
            HStack(spacing: 0) {
                Button { inkColor = swatchColor(hex: previous) } label: {
                    // The back-arrow marks the previous colour's half as a button.
                    Rectangle().fill(swatchColor(hex: previous))
                        .overlay {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.grimoireSymbol(size: 11, weight: .bold))
                                .foregroundStyle(swatchMark(hex: previous))
                        }
                }
                .buttonStyle(.plain)
                .grimoireTip("Previous color", detail: "Go back to #" + previous)
                Rectangle().fill(inkColor).accessibilityHidden(true)
            }
            .frame(width: 96, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border, lineWidth: 1))
            Text("#" + current).manuscriptText(.subheadline).monospaced().fontWeight(.medium)
                .accessibilityLabel("Current color")
                .accessibilityValue("#" + current)
            Spacer(minLength: 0)
        }
    }

    var recentColorStrip: some View {
        let recent = colorHistory.split(separator: ",").map(String.init)
        let current = currentHex()
        return VStack(alignment: .leading, spacing: 4) {
            Text("Recent").manuscriptText(.caption).fontWeight(.semibold).foregroundStyle(ReleaseAppearance.inkMuted)
                .accessibilityAddTraits(.isHeader)
            if recent.isEmpty {
                Text("Colors you use appear here.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    .frame(minHeight: 34)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recent, id: \.self) { hex in
                            swatch(hex, selected: hex == current).frame(width: 34)
                        }
                    }.padding(.vertical, ReleaseAppearance.Spacing.small)
                }
            }
        }
    }

    var colorPanel: some View {
        VStack(spacing: 8) {
            HStack {
                ReleasePanelTitle(title: "Color", symbol: "paintpalette")
                Spacer()
                Button {
                    closePanels()
                    pickingColor = true
                } label: {
                    ReleaseToolLabel(symbol: "eyedropper", title: "Sample")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sample page color")
                .disabled(precisionMode)
                tool("xmark", "Close colors") { closePanels() }
            }
            colorComparison
            Picker("Color controls", selection: $colorSection) {
                ForEach(ColorSection.allCases) { section in Text(section.rawValue).tag(section) }
            }.pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch colorSection {
                    case .wheel: colorWheelControls
                    case .values: colorValueControls
                    case .palettes: savedPaletteControls
                    }
                }.padding(.vertical, ReleaseAppearance.Spacing.small)
            }
            Divider()
            recentColorStrip
        }.padding(ReleaseAppearance.Spacing.panel)
            .tint(ReleaseAppearance.accent)
            .onAppear {
                colorAtOpen = currentHex()
                rememberColor()
            }
    }

    var colorWheelControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HueWheel(color: $inkColor)
            Text("Starter palette").manuscriptText(.subheadline).fontWeight(.semibold).padding(.top, ReleaseAppearance.Spacing.small)
            colorSwatches(["000000", "FFFFFF", "777777", "B93D42", "DB8545", "E4C451",
                           "588B55", "378D91", "4277B8", "7353A6", "B46C99", "73513D"])
            Text("Manuscript inks").manuscriptText(.subheadline).fontWeight(.semibold).padding(.top, ReleaseAppearance.Spacing.small)
            manuscriptInks
        }
    }

    /// Black and brown inks for text, red for rubrics, blue, green and gold for capitals.
    var manuscriptInks: some View {
        let current = currentHex()
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 6) {
            ForEach(ManuscriptInk.allCases) { ink in
                swatch(ink.hex, selected: ink.hex == current)
                    .accessibilityLabel(ink.rawValue)
                    .help(ink.rawValue)
            }
        }
    }

    var parsedHexDraft: UInt32? {
        let text = hexDraft.trimmingCharacters(in: CharacterSet(charactersIn: "#").union(.whitespacesAndNewlines))
        return text.count == 6 ? UInt32(text, radix: 16) : nil
    }

    var colorValueControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            ColorPicker("Precise color", selection: $inkColor, supportsOpacity: false)
            HStack {
                TextField("sRGB hex", text: $hexDraft)
                    .textFieldStyle(.roundedBorder).monospacedDigit()
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .onSubmit(applyHexColor)
                Button("Apply", action: applyHexColor).disabled(parsedHexDraft == nil)
            }
            .onAppear { hexDraft = currentHex().map { "#" + $0 } ?? "" }
            .onChange(of: inkColor) { _, _ in hexDraft = currentHex().map { "#" + $0 } ?? "" }
        if wideGamut { Text("Display P3 colors").manuscriptText(.caption); HStack { ForEach(0..<3,id:\.self){i in let c=Color(.displayP3,red:i==0 ? 1:0,green:i==1 ? 1:0,blue:i==2 ? 1:0); Button{inkColor=c}label:{Circle().fill(c).frame(width:30,height:30)}.buttonStyle(.plain) } }; Text("Choose Display P3 output for wide-gamut PNG export.").manuscriptText(.caption) } // content color
        }
    }

    func applyHexColor() {
        guard let value = parsedHexDraft else { return }
        inkColor = Color(red: Double((value >> 16) & 255) / 255, // content color
                         green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    func colorSwatches(_ values: [String]) -> some View {
        let current = currentHex()
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 6) {
            ForEach(values, id: \.self) { swatch($0, selected: $0 == current) }
        }
    }

    var trimmedPaletteName: String {
        paletteName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func createPalette() {
        let name = trimmedPaletteName
        guard !name.isEmpty else { return }
        let palette = NotebookPalette(name: name)
        savePalettes(palettes + [palette])
        paletteID = palette.id.uuidString
        paletteName = ""
    }

    func addCurrentColor(to palette: NotebookPalette) {
        guard let hex = currentHex() else { return }
        var all = palettes
        if let index = all.firstIndex(where: { $0.id == palette.id }) {
            all[index].add(hex)
            savePalettes(all)
        }
    }

    func removeColor(_ hex: String, from palette: NotebookPalette) {
        var all = palettes
        if let index = all.firstIndex(where: { $0.id == palette.id }) {
            all[index].colors.removeAll { $0 == hex }
            savePalettes(all)
        }
    }

    func renamePalette(_ palette: NotebookPalette) {
        let name = trimmedPaletteName
        guard !name.isEmpty else { return }
        var all = palettes
        if let index = all.firstIndex(where: { $0.id == palette.id }) {
            all[index].name = name
            savePalettes(all)
            paletteName = ""
        }
    }

    func addSwatchTile(_ palette: NotebookPalette) -> some View {
        Button { addCurrentColor(to: palette) } label: {
            Circle()
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .foregroundStyle(ReleaseAppearance.inkMuted)
                .overlay(Image(systemName: "plus").font(.grimoireSymbol(.caption, weight: .semibold)).foregroundStyle(ReleaseAppearance.inkMuted))
                .frame(height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .grimoireTip("Add current color", detail: "Save the current color in " + palette.name + ".")
    }

    func paletteCard(_ palette: NotebookPalette) -> some View {
        let current = currentHex()
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(palette.name).manuscriptText(.subheadline).fontWeight(.semibold).lineLimit(1)
                Text("\(palette.colors.count)").manuscriptText(.caption).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted)
                Spacer(minLength: 4)
                Menu {
                    Button("Rename to entered name", systemImage: "pencil") { renamePalette(palette) }
                        .disabled(trimmedPaletteName.isEmpty)
                    Divider()
                    Button("Delete palette", systemImage: "trash", role: .destructive) {
                        savePalettes(palettes.filter { $0.id != palette.id })
                        paletteID = ""
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .grimoireTip("Palette actions", detail: palette.name)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 6) {
                ForEach(palette.colors, id: \.self) { hex in
                    swatch(hex, selected: hex == current).contextMenu {
                        Button("Remove color", systemImage: "trash", role: .destructive) {
                            removeColor(hex, from: palette)
                        }
                    }
                }
                addSwatchTile(palette)
            }
            Text("Touch and hold a swatch to remove it.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
        }
        .padding(ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
    }

    func saveCurrentColor() {
        guard let hex = currentHex() else { return }
        var list = recentColors.split(separator: ",").map(String.init)
        list.removeAll { $0 == hex }
        list.insert(hex, at: 0)
        recentColors = list.prefix(18).joined(separator: ",")
    }

    var savedPaletteControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("New palette name", text: $paletteName).textFieldStyle(.roundedBorder)
                    .onSubmit(createPalette)
                Button(action: createPalette) {
                    Image(systemName: "plus.circle.fill").font(.grimoireSymbol(.title3)).frame(width: 44, height: 44)
                }
                .grimoireTip("Create palette")
                .disabled(trimmedPaletteName.isEmpty)
            }
            if palettes.isEmpty {
                Text("Name a palette to start collecting colors for this project.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            } else {
                Picker("Palette", selection: $paletteID) {
                    Text("Choose palette").tag("")
                    ForEach(palettes) { p in Text(p.name).tag(p.id.uuidString) }
                }
                if let p = palettes.first(where: { $0.id.uuidString == paletteID }) {
                    paletteCard(p)
                }
            }
            HStack {
                Text("Saved colors").manuscriptText(.subheadline).fontWeight(.semibold)
                Spacer()
                Button("Save current", systemImage: "plus", action: saveCurrentColor).manuscriptText(.subheadline)
            }
            let saved = recentColors.split(separator: ",").map(String.init)
            if saved.isEmpty {
                Text("Save a color to keep it here across notebooks.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            } else {
                colorSwatches(saved)
            }
            Button("Import Procreate palette…", systemImage: "square.and.arrow.down") { importingSwatches = true }
                .manuscriptText(.subheadline)
            Text("Palettes store sRGB colors.").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
        }
        .fileImporter(isPresented: $importingSwatches,
                      allowedContentTypes: [UTType(filenameExtension: "swatches") ?? .data, .json, .data]) { result in
            guard case .success(let url) = result else { return }
            importSwatches(url)
        }
    }

    func importSwatches(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let name = url.deletingPathExtension().lastPathComponent
        do {
            let json: Data
            if url.pathExtension.lowercased() == "json" {
                json = try Data(contentsOf: url)
            } else {
                guard let inner = try ZipReader(url).read("Swatches.json") else { throw ProcreateSwatches.Unreadable() }
                json = inner
            }
            let palette = try ProcreateSwatches.palette(from: json, fallbackName: name)
            savePalettes(palettes + [palette])
            paletteID = palette.id.uuidString
            Haptics.success()
            showToast("Added \(palette.name) with \(palette.colors.count) colors", symbol: "swatchpalette")
        } catch {
            model.status = "Could not import \(url.lastPathComponent). \(error.localizedDescription)"
            statusAlert = true
        }
    }
    func swatch(_ hex: String, selected: Bool = false) -> some View {
        let c = swatchColor(hex: hex)
        return Button { inkColor = c } label: {
            Circle().fill(c)
                .overlay(Circle().strokeBorder(ReleaseAppearance.border, lineWidth: 1))
                .padding(selected ? 4 : 0)
                .overlay {
                    if selected {
                        Circle().strokeBorder(ReleaseAppearance.accent, lineWidth: 2.5)
                    }
                }
                .frame(height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .grimoireTip("#" + hex, detail: "Select this color swatch.")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
