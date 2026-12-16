import SwiftUI

// The book first (E16): while a book is open it fills the page area, and a notebook slides in
// over it from the right when wanted, at a width the reader drags. The book's pages never
// reflow underneath, so its place cannot move. Split from DomainWorkspace+Layout.swift.
extension DomainWorkspace {
    static let notesWidths: ClosedRange<Double> = 0.25...0.8

    func readingArea(_ bookID: UUID, in size: CGSize) -> some View {
        let width = notesPanelWidth(in: size.width)
        return ZStack(alignment: .trailing) {
            AnyView(bookPane(bookID))
            if notesOpen {
                AnyView(notesPanel(width: width, total: size.width))
                    .transition(.move(edge: .trailing))
            } else {
                notesTab
            }
        }
        .animation(.snappy(duration: 0.28), value: notesOpen)
        .confirmationDialog("Open notes", isPresented: $choosingNotes, titleVisibility: .visible) {
            notesChoices(bookID)
        } message: {
            Text("Choose the notebook to slide in beside the book.")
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

    /// The notebook's few controls while it sits beside a book.
    var notesBar: some View {
        HStack(spacing: 2) {
            Button { choosingNotes = true } label: {
                HStack(spacing: 4) {
                    Text(model.document.title.isEmpty ? "Notes" : model.document.title).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
                .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Choose another notebook")
            .layoutPriority(1)
            Spacer(minLength: 6)
            Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward").frame(width: 36, height: 36) }
                .disabled(!model.history.canUndo).accessibilityLabel("Undo")
            Button { model.redo() } label: { Image(systemName: "arrow.uturn.forward").frame(width: 36, height: 36) }
                .disabled(!model.history.canRedo).accessibilityLabel("Redo")
            Button { navigate(-1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 36) }
                .disabled(pageIndex == 0).accessibilityLabel("Previous page")
            Text("\(pageIndex + 1)/\(model.document.pages.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Button { navigate(1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 36) }
                .disabled(pageIndex + 1 >= model.document.pages.count).accessibilityLabel("Next page")
            Button { newPage() } label: { Image(systemName: "plus").frame(width: 36, height: 36) }
                .accessibilityLabel("Add page")
            Button { notesOpen = false } label: { Image(systemName: "sidebar.trailing").frame(width: 36, height: 36) }
                .accessibilityLabel("Hide notes")
        }
        .padding(.horizontal, 10)
        .frame(height: 48)
        .background(ReleaseAppearance.chrome)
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
            openReadingNotebook(for: book)
            defaults.set(model.document.id.uuidString, forKey: notebookKey)
            readingBookID = nil
            // After the notebook change has been handled, so the book is closed for the test to open.
            DispatchQueue.main.async { readingBookID = nil }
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
