import Combine
import SwiftUI

extension DomainWorkspace {
    func saveDeskSession() {
        guard let deskID, let address = deskAddress, !library,
              address.notebookID == model.document.id, address.pageID == page.id else { return }
        let book = notesOpen ? readingBookID : nil
        var session = PersonalDesk.Session(layer: active, mode: toolMode.rawValue,
            tool: ToolResume.tool(eraser: eraseInk, smudge: smudgeInk).rawValue, ink: resumeInk, book: book)
        session.reference = deskReference
        if let book { session.passage = BookLibrary(notebooks: model.root).state(book).position }
        if let position = readingPosition.pending ?? readingPosition.surface?.captureReadingPosition(for: page.id),
           position.pageID == page.id {
            session.viewport = StoredPassage(pageID: page.id, x: Double(position.center.x),
                y: Double(position.center.y), scale: Double(position.scale), angle: Double(position.angle), updated: Date())
        }
        DeskStore.shared.remember(session, for: address, on: deskID)
    }

    func openDeskPage(_ address: PageAddress, book: UUID? = nil) {
        let state = DeskStore.shared.state
        let desk = state.desks.first { $0.id == deskID } ?? state.current
        guard let item = desk.items.first(where: { $0.id == address }),
              model.books.contains(address.notebookID) || address.notebookID == model.document.id,
              model.snapshot(address.notebookID)?.pages.contains(where: { $0.id == address.pageID }) == true else {
            model.status = "This page is unavailable. Its desk reference is still saved."
            statusAlert = true
            return
        }
        if model.document.id == address.notebookID { saveDeskSession() }
        openNotebookFromGallery(address.notebookID)
        guard !library, model.document.id == address.notebookID else { return }
        returnPlace = .desks
        if page.id != address.pageID {
            readingPosition.pending = nil
            selectPage(address.pageID)
            if continuous { scrollPage = address.pageID }
        }
        guard page.id == address.pageID else { return }
        deskID = desk.id
        deskAddress = address
        let other = desk.items.first { $0.id != address && $0.id == item.session?.reference }
        deskReference = desk.sideBySide ? (other ?? desk.items.first { $0.id != address })?.id : nil
        DeskStore.shared.update(layout: false) {
            if $0.current.id == desk.id { $0.current.focused = address }
        }
        // Notebook and page change handlers reset selection before the desk restores it.
        DispatchQueue.main.async {
            guard deskAddress == address, page.id == address.pageID, model.document.id == address.notebookID,
                  deskID == desk.id, !library else { return }
            if let session = item.session { restoreDeskTools(session) }
            if let book = book ?? item.session?.book {
                let passage = item.session?.book == book ? item.session?.passage : nil
                openDeskBook(book, beside: address, passage: passage)
            }
        }
    }

    private func restoreDeskTools(_ session: PersonalDesk.Session) {
        let mode = WorkspaceToolMode.restored(session.mode, writingZoom: writingMode)
        setToolMode(mode)
        if let id = session.layer, let layer = LayerTree.find(page.layers, id),
           LayerTree.isVisible(page.layers, id), mode == .draw || WorkspaceToolMode.acceptsWriting(layer) {
            selected = id
            syncToolControls()
        }
        let tool = ToolResume.decodeTool(session.tool)
        eraseInk = tool == .eraser
        smudgeInk = tool == .smudge && currentLayer?.kind == .raster && currentLayer?.brushDefinition != nil
        if let ink = ToolResume.decodeInk(session.ink) {
            inkColor = Color(red: ink.red, green: ink.green, blue: ink.blue)
        }
        if let view = session.viewport, view.isValid, view.pageID == page.id, !writingMode, !continuous, !spreadMode {
            readingPosition.pending = ReadingPosition(pageID: page.id, center: CGPoint(x: view.x, y: view.y),
                                                       scale: CGFloat(view.scale), angle: CGFloat(view.angle))
            readingPosition.surface?.restoreReadingPosition()
        }
    }

    private func openDeskBook(_ book: UUID, beside address: PageAddress, passage: BookPosition?) {
        let books = BookLibrary(notebooks: model.root)
        let packages = model.books.map { model.package($0) }
        let request = UUID()
        studyResumeRequest = request
        Task {
            let (available, original) = await Task.detached(priority: .userInitiated) {
                let source = packages.lazy.compactMap { try? $0.summary() }.first { $0.bookID == book }
                return (books.load(book) != nil, source?.id)
            }.value
            guard studyResumeRequest == request else { return }
            studyResumeRequest = nil
            guard !library, deskAddress == address, model.document.id == address.notebookID,
                  page.id == address.pageID, readingBookID == nil else { return }
            guard available else {
                showToast("The book is unavailable. Your page is still here.", symbol: "book.closed")
                return
            }
            bookJump = passage.map { BookLink(bookID: book, start: $0, end: $0) }
            readingNotesID = original
            readingBookID = book
            notesOpen = true
        }
    }

    /// Keep a single editing surface and its normal undo history. Tapping the reference
    /// swaps the active notebook through the same save-and-open path as the Library.
    func deskEditor(_ reference: PageAddress, area: CGSize, keyboard: CGRect) -> some View {
        ReferencePair(area: area, keyboard: keyboard, editing: deskAddress, contact: toolContact) {
            AnyView(deskReferencePane(reference))
        } editor: {
            GeometryReader { proxy in AnyView(notebookPageArea(in: proxy)) }
        }
    }

    private func deskReferencePane(_ reference: PageAddress) -> some View {
        let items = DeskStore.shared.state.desks.first { $0.id == deskID }?.items ?? []
        let references = items.map(\.id).filter { $0 != deskAddress }
        return VStack(spacing: 0) {
            HStack {
                Button("Edit this page") {
                    let previous = deskAddress
                    openDeskPage(reference)
                    if deskAddress == reference { deskReference = previous }
                }.frame(minHeight: 44)
                Spacer()
                if references.count > 1, let index = references.firstIndex(of: reference) {
                    Button {
                        deskReference = references[(index + 1) % references.count]
                    } label: {
                        Image(systemName: "rectangle.stack").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Next reference")
                    .accessibilityValue("\(index + 1) of \(references.count)")
                }
                Button { deskReference = nil } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("Close reference")
            }.padding(.leading, 12)
            DeskPage(model: model, address: reference)
                .id(reference)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(ReleaseAppearance.shelf)
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
    }
}

/// A reference and the page being edited. The page keeps its canvas through every arrangement,
/// with its tool, its place and the ink on it.
private struct ReferencePair<Reference: View, Editor: View>: View {
    let area: CGSize
    let keyboard: CGRect
    /// The page in the editor. Choosing another one brings the editor back into view.
    let editing: PageAddress?
    let contact: PassthroughSubject<Bool, Never>
    @ViewBuilder let reference: () -> Reference
    @ViewBuilder let editor: () -> Editor
    @State private var fitter = WorkspaceFitter()
    @State private var showsReference = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Room: Equatable {
        let area: CGSize
        let keyboard: CGRect
        let largeText: Bool
    }

    var body: some View {
        let room = Room(area: area, keyboard: keyboard, largeText: typeSize.isAccessibilitySize)
        let fit = WorkspaceFit(area: area, keyboard: keyboard, largeText: room.largeText, holding: fitter.arrangement)
        let single = fit.arrangement == .single
        let covered = single && showsReference
        ReferencePairLayout(fit: fit) {
            editor()
                .allowsHitTesting(!covered)
                .accessibilityHidden(covered)
                .layoutValue(key: ReferencePairLayout.Place.self, value: .editor)
            if !single || showsReference {
                reference()
                    .layoutValue(key: ReferencePairLayout.Place.self, value: .reference)
            }
            if single {
                strip(large: room.largeText)
                    .layoutValue(key: ReferencePairLayout.Place.self, value: .strip)
            }
        }
        .onChange(of: room, initial: true) { _, room in
            fitter.offer(room.area, keyboard: room.keyboard, largeText: room.largeText)
        }
        .onReceive(contact) { fitter.contact($0) }
        // The next time there is room for one only, it is the page.
        .onChange(of: single) { _, single in if !single { showsReference = false } }
        .onChange(of: editing) { _, _ in showsReference = false }
    }

    private func strip(large: Bool) -> some View {
        Button { showsReference.toggle() } label: {
            Label(showsReference ? "Return to page" : "Return to reference",
                  systemImage: showsReference ? "pencil.line" : "doc.on.doc")
                .manuscriptText(.callout)
                .lineLimit(large ? 2 : 1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(ReleaseAppearance.ink)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReleaseAppearance.chrome)
        .overlay(alignment: .bottom) { Divider() }
    }
}

/// Puts each pane where `WorkspaceFit` has it.
private struct ReferencePairLayout: Layout {
    enum Pane { case editor, reference, strip }
    struct Place: LayoutValueKey {
        static let defaultValue = Pane.editor
    }

    let fit: WorkspaceFit

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let place: CGRect
            switch subview[Place.self] {
            case .editor: place = fit.editor
            case .reference: place = fit.reference
            case .strip: place = fit.strip
            }
            subview.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY),
                          proposal: ProposedViewSize(place.size))
        }
    }
}
