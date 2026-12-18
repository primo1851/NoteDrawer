import SwiftUI

// The book first (E16): while a book is open it fills the page area, and a notebook slides in
// from the right when wanted, at a width the reader drags. The book is set again in the space
// left, anchored to its place, so it is never hidden under the notes and never loses it.
// Split from DomainWorkspace+Layout.swift.
extension DomainWorkspace {
    /// Keep the old app-wide preferences as defaults for a new pair.
    var readingSplit: ReadingSplit {
        get {
            if let snapshot = splitSnapshot, snapshot.split.book == readingBookID,
               snapshot.split.notebook == model.document.id, snapshot.data == readingSplits {
                return snapshot.split
            }
            return ReadingSplit(book: readingBookID ?? model.document.id, notebook: model.document.id,
                         width: notesFraction, height: notesHeightFraction, below: notesBelow)
                .restored(from: readingSplits)
        }
        nonmutating set {
            guard newValue.book == readingBookID, newValue.notebook == model.document.id else { return }
            readingSplits = newValue.saving(to: readingSplits)
        }
    }

    private func restoreNotesViewport() {
        guard !writingMode, !continuous, !spreadMode, pinnedPassage == nil, bookJump == nil else { return }
        let pair = readingSplit
        guard let saved = pair.viewport else {
            if let fitted = pair.fittedPage { selectPage(fitted) }
            return
        }
        guard saved.isValid, model.document.pages.contains(where: { $0.id == saved.pageID }) else { return }
        selectPage(saved.pageID)
        guard page.id == saved.pageID else { return }
        readingPosition.pending = ReadingPosition(pageID: page.id, center: CGPoint(x: saved.x, y: saved.y),
                                                   scale: CGFloat(saved.scale), angle: CGFloat(saved.angle))
        readingPosition.surface?.restoreReadingPosition()
    }

    func readingArea(_ bookID: UUID, in size: CGSize) -> some View {
        let below = readingSplit.below && size.height > size.width && size.height > 600
        return Group {
            if below {
                readingStacked(bookID, in: size)
            } else {
                readingSideBySide(bookID, in: size)
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: notesOpen)
        .onChange(of: bookJump, initial: true) { _, destination in
            // In narrow windows the notebook covers the entire reader.
            if destination != nil && !below && size.width < 640 { notesOpen = false }
        }
        .onChange(of: notesExpanded) { _, expanded in
            if !expanded { pinnedPassage = nil; showPinnedOverview = false }
        }
        .confirmationDialog("Link a text note on this page", isPresented: $choosingLink, titleVisibility: .visible) {
            if let passage = pinnedPassage {
                ForEach(linkTargets(for: passage)) { layer in
                    let text = layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? layer.name
                    let prefix = layer.bookLink == nil ? "Link" : "Replace link"
                    Button(prefix + " · " + Self.quoteTitle(text)) { relinkQuote(layer.id, to: passage) }
                }
            }
        }
        .confirmationDialog("Notes for this passage", isPresented: Binding(
            get: { !linkedNotePages.isEmpty }, set: { if !$0 { linkedNotePages = [] } }
        ), titleVisibility: .visible) {
            ForEach(linkedNotePages, id: \.self) { id in
                if let index = model.document.pages.firstIndex(where: { $0.id == id }) {
                    Button("Page \(index + 1) · \(model.document.pages[index].name)") {
                        showLinkedNote(id)
                    }
                }
            }
        }
        // Decode once when the pair or local settings change, outside the drag loop.
        .onChange(of: notesOpen, initial: true) { _, open in
            if open {
                if !openingLinkedNote { restoreNotesViewport() }
                openingLinkedNote = false
            } else {
                notesExpanded = false
                pinnedPassage = nil
            }
        }
        .onChange(of: readingSplits, initial: true) { _, data in splitSnapshot = (data, readingSplit) }
        .onChange(of: bookID) { _, _ in
            splitSnapshot = (readingSplits, readingSplit)
            if notesOpen { restoreNotesViewport() }
        }
        .onChange(of: model.document.id) { _, _ in
            linkedNotePages = []
            pinnedPassage = nil
            splitSnapshot = (readingSplits, readingSplit)
            if notesOpen { restoreNotesViewport() }
        }
        .confirmationDialog("Open notes", isPresented: $choosingNotes, titleVisibility: .visible) {
            notesChoices(bookID)
        } message: {
            Text(below ? "Choose the notebook to slide in below the book." : "Choose the notebook to slide in beside the book.")
        }
    }

    /// In portrait, when chosen in Page settings: the book on top, the notes below it,
    /// both at full width. The book is set again in the height left once the edge is dropped.
    func readingStacked(_ bookID: UUID, in size: CGSize) -> some View {
        let height = notesPanelHeight(in: size.height)
        let bookHeight = notesOpen ? max(240, size.height - height) : size.height
        return ZStack(alignment: .bottom) {
            AnyView(bookPane(bookID))
                .frame(height: bookHeight)
                .accessibilityHidden(notesOpen && notesExpanded)
                .allowsHitTesting(!notesExpanded)
                .frame(maxHeight: .infinity, alignment: .top)
            if notesOpen {
                AnyView(notesPanelBelow(height: height, total: size.height))
                    .transition(.move(edge: .bottom))
            } else {
                notesTab
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: notesLeading ? .leading : .trailing)
            }
        }
    }

    func notesPanelHeight(in total: CGFloat) -> CGFloat {
        let fraction = min(ReadingSplit.heights.upperBound, max(ReadingSplit.heights.lowerBound, readingSplit.height))
        return min(total - 240, max(260, total * CGFloat(fraction)))
    }

    func notesPanelBelow(height: CGFloat, total: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Drag the top edge to choose how much of the screen the notes take.
            Capsule()
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 48, height: 5)
                .frame(height: 20)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating($notesDrag) { value, state, _ in
                        state = min(total - 240, max(260, height - value.translation.height))
                    }
                    .onEnded { value in
                        let chosen = min(total - 240, max(260, height - value.translation.height))
                        let fraction = Double(chosen / max(1, total))
                        readingSplit.height = min(ReadingSplit.heights.upperBound, max(ReadingSplit.heights.lowerBound, fraction))
                    })
                .frame(height: notesExpanded ? 0 : 20)
                .clipped()
                .allowsHitTesting(!notesExpanded)
                .accessibilityHidden(notesExpanded)
                .accessibilityLabel("Notes height")
                .accessibilityAdjustableAction { direction in
                    let step = direction == .increment ? 0.05 : -0.05
                    readingSplit.height = min(ReadingSplit.heights.upperBound, max(ReadingSplit.heights.lowerBound, Double(height / total) + step))
                }
            notesBar(canExpand: true)
            Divider()
            AnyView(workspaceCanvas)
                .overlay { floatingPassage(canExpand: true) }
                .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        }
        .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        .frame(height: notesExpanded ? total : (notesDrag ?? height))
        .shadow(color: .black.opacity(0.2), radius: 16, y: -4)
    }

    func readingSideBySide(_ bookID: UUID, in size: CGSize) -> some View {
        let width = notesPanelWidth(in: size.width)
        // The book makes room for the notes rather than sitting under them: it is set again in
        // the space left, at the same place, as turning the iPad does. While the edge is dragged
        // the book waits for the drop, so it is not set again on every frame.
        let bookWidth = notesOpen && width < size.width ? max(320, size.width - width) : size.width
        return ZStack(alignment: notesLeading ? .leading : .trailing) {
            AnyView(bookPane(bookID))
                .frame(width: bookWidth)
                .accessibilityHidden(notesOpen && (notesExpanded || size.width < 640))
                .allowsHitTesting(!notesOpen || (!notesExpanded && size.width >= 640))
                .frame(maxWidth: .infinity, alignment: notesLeading ? .trailing : .leading)
            if notesOpen {
                AnyView(notesPanel(width: width, total: size.width))
                    .transition(.move(edge: notesLeading ? .leading : .trailing))
            } else {
                notesTab
            }
        }
    }

    /// Beside a book, the notes sit on the book's paper rather than the grey desk (E16).
    var readingDesk: UIColor? {
        guard readingBookID != nil, notesOpen, let theme = BookTypography.Theme(rawValue: readingPaper) else { return nil }
        return BookTheme.colors(theme).background
    }

    func notesPanelWidth(in total: CGFloat) -> CGFloat {
        guard total >= 640 else { return total }
        let fraction = min(ReadingSplit.widths.upperBound, max(ReadingSplit.widths.lowerBound, readingSplit.width))
        return min(total - 320, max(320, total * CGFloat(fraction)))
    }

    private var notesOnLeft: Bool { notesLeading == (workspaceDirection == .leftToRight) }

    /// The handle opens inward from the chosen edge. Ignore vertical reading gestures.
    var notesTab: some View {
        Button { choosingNotes = true } label: {
            VStack(spacing: 8) {
                Image(systemName: notesOnLeft ? "chevron.compact.right" : "chevron.compact.left")
                Image(systemName: "note.text")
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.vertical, 16)
            .frame(minWidth: 44)
            .background(.regularMaterial, in: UnevenRoundedRectangle(
                topLeadingRadius: notesLeading ? 0 : 12, bottomLeadingRadius: notesLeading ? 0 : 12,
                bottomTrailingRadius: notesLeading ? 12 : 0, topTrailingRadius: notesLeading ? 12 : 0))
            .shadow(color: .black.opacity(0.12), radius: 6, x: notesOnLeft ? 1 : -1)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
            let inward = notesOnLeft ? value.translation.width : -value.translation.width
            if inward > 30 && inward > abs(value.translation.height) { choosingNotes = true }
        })
        .accessibilityLabel("Open notes")
        .accessibilityHint("Slides a notebook in beside the book")
    }

    @ViewBuilder func notesChoices(_ bookID: UUID) -> some View {
        let own = readingNotesID
        if let own {
            Button(own == model.document.id ? "\(model.document.title) · this book's notes" : "\(notebookTitle(own)) · this book's notes") {
                showNotes(own)
            }
        }
        if own != model.document.id {
            Button("\(model.document.title) · open now") { showNotes(model.document.id) }
        }
        ForEach(recentNotebooks(excluding: [own, model.document.id].compactMap { $0 }), id: \.self) { id in
            Button(notebookTitle(id)) { showNotes(id) }
        }
        Button("Another notebook…") {
            keepBookOnSwitch = true
            notesAfterSwitch = true
            library = true
        }
        Button("Cancel", role: .cancel) {}
    }

    func showNotes(_ id: UUID) {
        if id != model.document.id {
            keepBookOnSwitch = true
            openFromLibrary(id)
            guard model.document.id == id else {
                keepBookOnSwitch = false
                return
            }
        }
        notesOpen = true
    }

    func recentNotebooks(excluding: [UUID]) -> [UUID] {
        Array((UserDefaults.standard.stringArray(forKey: "grimoire.gallery.recentIDs") ?? [])
            .compactMap(UUID.init(uuidString:))
            .filter { model.books.contains($0) && !excluding.contains($0) }
            .prefix(4))
    }

    func notebookTitle(_ id: UUID) -> String {
        let title = (try? DomainPackage(root: model.root.appendingPathComponent("\(id.uuidString).grimoire")).summary().title) ?? ""
        return title.isEmpty ? "Notebook" : title
    }

    func notesPanel(width: CGFloat, total: CGFloat) -> some View {
        HStack(spacing: 0) {
            // Keep at least 320 points for each pane. Smaller windows use an overlay.
            if total >= 640 {
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 5, height: 48)
                    .frame(width: 20)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                        .updating($notesDrag) { value, state, _ in
                            let delta = notesOnLeft ? value.translation.width : -value.translation.width
                            state = min(total - 320, max(320, width + delta))
                        }
                        .onEnded { value in
                            let delta = notesOnLeft ? value.translation.width : -value.translation.width
                            let chosen = min(total - 320, max(320, width + delta))
                            readingSplit.width = min(ReadingSplit.widths.upperBound, max(ReadingSplit.widths.lowerBound, Double(chosen / max(1, total))))
                        })
                    .frame(width: notesExpanded ? 0 : 20)
                    .clipped()
                    .allowsHitTesting(!notesExpanded)
                    .accessibilityHidden(notesExpanded)
                    .accessibilityLabel("Notes width")
                    .accessibilityAdjustableAction { direction in
                        let step = direction == .increment ? 0.05 : -0.05
                        readingSplit.width = min(ReadingSplit.widths.upperBound, max(ReadingSplit.widths.lowerBound, Double(width / total) + step))
                    }
            }
            VStack(spacing: 0) {
                notesBar(canExpand: total >= 640)
                Divider()
                AnyView(workspaceCanvas)
                    .overlay { floatingPassage(canExpand: total >= 640) }
            }
            .environment(\.layoutDirection, workspaceDirection)
            .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        }
        .environment(\.layoutDirection, notesLeading ? (workspaceDirection == .leftToRight ? .rightToLeft : .leftToRight) : workspaceDirection)
        .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        .frame(width: notesExpanded ? total : (notesDrag ?? width))
        .shadow(color: .black.opacity(0.2), radius: 16, x: notesOnLeft ? 4 : -4)
    }

    private func returnToBook(_ passage: BookQuoteDrag, canExpand: Bool) {
        notesExpanded = false
        bookJump = passage.link
        if !canExpand { notesOpen = false }
    }

    @ViewBuilder private func passageActions(_ passage: BookQuoteDrag, canExpand: Bool) -> some View {
        Button("Quote to notes", systemImage: "text.quote") { placeQuote(passage, at: nil) }
        if !linkTargets(for: passage).isEmpty {
            Button("Link to note", systemImage: "link") { choosingLink = true }
        }
        Button(writingMode ? "Exit writing zoom" : "Writing zoom",
               systemImage: "magnifyingglass", action: toggleWritingZoom)
        if passageFloats {
            Button("Return to passage", systemImage: "book") { returnToBook(passage, canExpand: canExpand) }
        }
        Button("Restart tips", systemImage: "questionmark.circle") {
            passageFloats = false
            quoteGuideStep = 0
        }
    }

    @ViewBuilder private func floatingPassage(canExpand: Bool) -> some View {
        if notesExpanded, passageFloats, let passage = pinnedPassage {
            FloatingPassage(passage: passage, layout: $passageLayout, folded: $passageFolded,
                            dock: { passageFloats = false }) {
                passageActions(passage, canExpand: canExpand)
            }
        }
    }

    @ViewBuilder private func passageStrip(canExpand: Bool) -> some View {
        if notesExpanded, !passageFloats, let passage = pinnedPassage {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(passage.chapter.isEmpty ? passage.title : passage.chapter).font(.caption.weight(.semibold)).lineLimit(1)
                    ScrollView {
                        Text(passage.text).font(.system(.body, design: .serif))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .id(passage.text)
                }
                Menu {
                    passageActions(passage, canExpand: canExpand)
                    Button("Float passage", systemImage: "rectangle.on.rectangle") {
                        passageFolded = false
                        passageFloats = true
                    }
                } label: {
                    Image(systemName: "text.quote").frame(width: 44, height: 44)
                }.accessibilityLabel("Quote actions")
                tool("arrow.up.and.down", "Resize reference") { tallReference.toggle() }
                tool("book", "Return to passage") {
                    returnToBook(passage, canExpand: canExpand)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(height: tallReference ? 148 : 86)
            .background(ReleaseAppearance.panel)
            if quoteGuideStep < 2 {
                HStack {
                    Text(quoteGuideStep == 0
                         ? "Tap the quotation marks to add this passage to your notes."
                         : "Tap the book to return. Select the quoted passage and choose Open note.")
                        .font(.caption)
                    Spacer()
                    tool("xmark", "Dismiss tips") { quoteGuideStep = 2 }
                }
                .padding(.leading, 10)
                .background(ReleaseAppearance.panel)
            }
            Divider()
        }
    }

    @ViewBuilder func notesBar(canExpand: Bool) -> some View {
        passageStrip(canExpand: canExpand)
        // A narrow panel drops Redo before it squeezes the notebook's title away.
        ViewThatFits(in: .horizontal) {
            notesBarRow(full: true, canExpand: canExpand)
            notesBarRow(full: false, canExpand: canExpand)
            compactNotesBar(canExpand: canExpand)
        }
        .padding(.horizontal, 6)
        .frame(height: 52)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(ReleaseAppearance.chrome)
    }

    // Leave the reader mounted at its split dimensions to retain the passage and pagination.
    var expandNotesButton: some View {
        tool(notesExpanded ? "rectangle.split.2x1" : "arrow.up.left.and.arrow.down.right",
             notesExpanded ? "Restore split" : "Expand notes") {
            notesExpanded.toggle()
        }
    }

    func compactNotesBar(canExpand: Bool) -> some View {
        HStack(spacing: 0) {
            Menu {
                Button("Switch notebook", systemImage: "book.closed") { choosingNotes = true }
                Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }.disabled(!model.history.canUndo)
                Button("Redo", systemImage: "arrow.uturn.forward") { model.redo() }.disabled(!model.history.canRedo)
                Button("Add page", systemImage: "plus", action: newPage)
                Button("Endless page", systemImage: "arrow.down.doc", action: newEndlessPage)
                notesQuotesMenu
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
            }.accessibilityLabel("Notes actions")
            Spacer(minLength: 0)
            workspacePagesMenu
            notesPageButton
            if canExpand { expandNotesButton }
            tool(notesLeading ? "sidebar.leading" : "sidebar.trailing", "Hide notes") { notesOpen = false }
        }
    }

    func notesBarRow(full: Bool, canExpand: Bool) -> some View {
        HStack(spacing: 0) {
            Button { choosingNotes = true } label: {
                HStack(spacing: 4) {
                    Text(model.document.title.isEmpty ? "Notes" : model.document.title)
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                        .frame(minWidth: full ? 80 : 40, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Choose another notebook")
            .layoutPriority(1)
            Spacer(minLength: 6)
            workspaceUndoTool
            if full { workspaceRedoTool }
            workspacePagesMenu
            if full {
                notesQuotesMenu
                if !notesExpanded {
                    tool("link", "Follow book", active: notesFollowBook) {
                        notesFollowBook.toggle()
                    }
                    .accessibilityValue(notesFollowBook ? "On" : "Off")
                    .accessibilityHint("Turns to the page containing a quoted passage when you reach it in the book.")
                }
            }
            notesPageButton
            notesAddPageMenu
            if canExpand { expandNotesButton }
            tool(notesLeading ? "sidebar.leading" : "sidebar.trailing", "Hide notes") { notesOpen = false }
        }
    }

    /// Simulator tests only: "-grimoire.uitest.book YES" puts a small test book and its notes
    /// notebook in the Library and shows that notebook, with the book closed.
    func seedTestBookIfAsked() {
        #if targetEnvironment(simulator)
        let defaults = UserDefaults.standard
        let notebookKey = "grimoire.uitest.bookNotebook"
        let previousKey = "grimoire.uitest.previousNotebook"
        guard defaults.bool(forKey: "grimoire.uitest.book") else {
            // Later tests without the book go back to the notebook that was open before it.
            if let book = defaults.string(forKey: notebookKey).flatMap(UUID.init(uuidString:)),
               model.document.id == book,
               let previous = defaults.string(forKey: previousKey).flatMap(UUID.init(uuidString:)),
               model.books.contains(previous) {
                readingBookID = nil
                openFromLibrary(previous)
            }
            return
        }
        guard let id = UUID(uuidString: "16160000-0000-4000-8000-000000001601") else { return }
        let books = BookLibrary(notebooks: model.root)
        if model.document.bookID != id {
            defaults.set(model.document.id.uuidString, forKey: previousKey)
        }
        if books.load(id) == nil {
            var book = BookBenchmarkFixture.book(seed: 1601, chapters: 4, blocks: 60)
            book.id = id
            book.title = "Test Book"
            guard (try? books.save(book, images: [:])) != nil else { return }
            openReadingNotebook(for: book, openBook: false)
            defaults.set(model.document.id.uuidString, forKey: notebookKey)
            return
        }
        if model.document.bookID != id,
           let notebook = defaults.string(forKey: notebookKey).flatMap(UUID.init(uuidString:)),
           model.books.contains(notebook) {
            openFromLibrary(notebook)
        }
        readingBookID = nil
        #endif
    }
}
