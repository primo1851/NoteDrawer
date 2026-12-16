import SwiftUI

// The book first (E16): while a book is open it fills the page area, and a notebook slides in
// from the right when wanted, at a width the reader drags. The book is set again in the space
// left, anchored to its place, so it is never hidden under the notes and never loses it.
// Split from DomainWorkspace+Layout.swift.
extension DomainWorkspace {
    static let notesWidths: ClosedRange<Double> = 0.25...0.8

    static let notesHeights: ClosedRange<Double> = 0.3...0.75

    func readingArea(_ bookID: UUID, in size: CGSize) -> some View {
        let below = notesBelow && size.height > size.width && size.height > 600
        return Group {
            if below {
                readingStacked(bookID, in: size)
            } else {
                readingSideBySide(bookID, in: size)
            }
        }
        .animation(.snappy(duration: 0.28), value: notesOpen)
        .confirmationDialog("Open notes", isPresented: $choosingNotes, titleVisibility: .visible) {
            notesChoices(bookID)
        } message: {
            Text(below ? "Choose the notebook to slide in below the book." : "Choose the notebook to slide in beside the book.")
        }
    }

    /// In portrait, when chosen in the notes' Aa panel: the book on top, the notes below it,
    /// both at full width. The book is set again in the height left once the edge is dropped.
    func readingStacked(_ bookID: UUID, in size: CGSize) -> some View {
        let height = notesPanelHeight(in: size.height)
        let bookHeight = notesOpen ? max(240, size.height - height) : size.height
        return ZStack(alignment: .bottom) {
            AnyView(bookPane(bookID))
                .frame(height: bookHeight)
                .frame(maxHeight: .infinity, alignment: .top)
            if notesOpen {
                AnyView(notesPanelBelow(height: height, total: size.height))
                    .transition(.move(edge: .bottom))
            } else {
                notesTab
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            }
        }
    }

    func notesPanelHeight(in total: CGFloat) -> CGFloat {
        let fraction = min(Self.notesHeights.upperBound, max(Self.notesHeights.lowerBound, notesHeightFraction))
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
                .gesture(DragGesture(minimumDistance: 2)
                    .onChanged { value in notesDrag = min(total - 240, max(260, height - value.translation.height)) }
                    .onEnded { value in
                        let chosen = min(total - 240, max(260, height - value.translation.height))
                        let fraction = Double(chosen / max(1, total))
                        notesHeightFraction = min(Self.notesHeights.upperBound, max(Self.notesHeights.lowerBound, fraction))
                        notesDrag = nil
                    })
                .accessibilityLabel("Notes height")
                .accessibilityAdjustableAction { direction in
                    let step = direction == .increment ? 0.05 : -0.05
                    notesHeightFraction = min(Self.notesHeights.upperBound, max(Self.notesHeights.lowerBound, notesHeightFraction + step))
                }
            notesBar
            Divider()
            AnyView(workspaceCanvas)
                .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        }
        .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        .frame(height: notesDrag ?? height)
        .shadow(color: .black.opacity(0.2), radius: 16, y: -4)
    }

    func readingSideBySide(_ bookID: UUID, in size: CGSize) -> some View {
        let width = notesPanelWidth(in: size.width)
        // The book makes room for the notes rather than sitting under them: it is set again in
        // the space left, at the same place, as turning the iPad does. While the edge is dragged
        // the book waits for the drop, so it is not set again on every frame.
        let bookWidth = notesOpen && width < size.width ? max(320, size.width - width) : size.width
        return ZStack(alignment: .trailing) {
            AnyView(bookPane(bookID))
                .frame(width: bookWidth)
                .frame(maxWidth: .infinity, alignment: .leading)
            if notesOpen {
                AnyView(notesPanel(width: width, total: size.width))
                    .transition(.move(edge: .trailing))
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
        guard total > 480 else { return total }
        let fraction = min(Self.notesWidths.upperBound, max(Self.notesWidths.lowerBound, notesFraction))
        return min(total - 120, max(320, total * CGFloat(fraction)))
    }

    /// A tab at the right edge: tap it or pull it left for notes.
    var notesTab: some View {
        Button { choosingNotes = true } label: {
            VStack(spacing: 8) {
                Image(systemName: "chevron.compact.left")
                Image(systemName: "note.text")
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.vertical, 16)
            .padding(.horizontal, 7)
            .background(.regularMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12))
            .shadow(color: .black.opacity(0.12), radius: 6, x: -1)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
            if value.translation.width < -30 { choosingNotes = true }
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
            // Drag the edge to choose how much of the book the notes cover.
            Capsule()
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 5, height: 48)
                .frame(width: 20)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 2)
                    .onChanged { value in notesDrag = min(total - 120, max(280, width - value.translation.width)) }
                    .onEnded { value in
                        let chosen = min(total - 120, max(280, width - value.translation.width))
                        notesFraction = min(Self.notesWidths.upperBound, max(Self.notesWidths.lowerBound, Double(chosen / max(1, total))))
                        notesDrag = nil
                    })
                .accessibilityLabel("Notes width")
                .accessibilityAdjustableAction { direction in
                    let step = direction == .increment ? 0.05 : -0.05
                    notesFraction = min(Self.notesWidths.upperBound, max(Self.notesWidths.lowerBound, notesFraction + step))
                }
            VStack(spacing: 0) {
                notesBar
                Divider()
                AnyView(workspaceCanvas)
            }
            .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        }
        .background(Color(uiColor: readingDesk ?? ReleaseAppearance.desk))
        .frame(width: notesDrag ?? width)
        .shadow(color: .black.opacity(0.2), radius: 16, x: -4)
    }

    /// The notebook's few controls while it sits beside a book, built from the same parts as
    /// the main toolbar: 44-point tools, the Pages pill, Add page and Hide notes.
    var notesBar: some View {
        // A narrow panel drops Redo before it squeezes the notebook's title away.
        ViewThatFits(in: .horizontal) {
            notesBarRow(full: true)
            notesBarRow(full: false)
        }
        .padding(.horizontal, 6)
        .frame(height: 52)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(ReleaseAppearance.chrome)
    }

    func notesBarRow(full: Bool) -> some View {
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
            if full { notesQuotesMenu }
            notesPageButton
            notesAddPageMenu
            tool("sidebar.trailing", "Hide notes") { notesOpen = false }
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
