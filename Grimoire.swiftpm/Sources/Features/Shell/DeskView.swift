import Combine
import SwiftUI

/// Shared between windows. Save small references only, never an extra copy of the ink.
@MainActor final class DeskStore: ObservableObject {
    static let shared = DeskStore()
    private let key = PersonalDesks.storageKey
    @Published private(set) var state = PersonalDesks()
    @Published private(set) var damaged = false
    private var previous: PersonalDesks?
    var canUndo: Bool { previous != nil }

    private init() { reload() }

    func reload() {
        guard let data = UserDefaults.standard.data(forKey: key) else { return }
        do {
            let restored = try PersonalDesks.read(data)
            if state != restored {
                previous = nil
                state = restored
            }
            damaged = false
        }
        catch { damaged = true }
    }

    func update(layout: Bool = true, _ change: (inout PersonalDesks) -> Void) {
        guard !damaged else { return }
        var next = state
        change(&next)
        guard next != state else { return }
        do {
            let data = try JSONEncoder().encode(next)
            _ = try PersonalDesks.read(data)
            UserDefaults.standard.set(data, forKey: key)
            if layout { previous = state }
            state = next
        } catch {
            // The change could not be saved. The stored layout is still good, so keep it.
        }
    }

    func remember(_ session: PersonalDesk.Session, for address: PageAddress, on desk: UUID) {
        update(layout: false) { $0.remember(session, for: address, on: desk) }
        previous?.remember(session, for: address, on: desk)
    }

    /// Starts again with an empty desk. The unreadable layout is kept to one side.
    func reset() {
        guard damaged else { return }
        PersonalDesks.setAside(in: .standard)
        state = PersonalDesks()
        previous = nil
        damaged = false
    }

    /// Follows a page that moved to another notebook. Undoing the layout before it would bring
    /// back a reference to the old place, so that step is dropped.
    func relocate(_ old: PageAddress, to new: PageAddress) {
        update { $0.relocate(old, to: new) }
        previous = nil
    }

    func undo() {
        guard let previous else { return }
        update { $0 = previous }
        self.previous = nil
    }
}

@MainActor struct DeskView: View {
    @ObservedObject var model: WorkspaceModel
    @ObservedObject var ink: DeskInk
    let writing: DeskWriting
    let open: (PageAddress) -> Void
    let study: (PageAddress, UUID) -> Void
    let library: () -> Void
    @ObservedObject private var store = DeskStore.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editingName = false
    @State private var creating = false
    @State private var draft = ""
    @State private var confirmRemoval = false
    @State private var bookSources: [NotebookSummary] = []
    @State private var surfaceSize: CGSize = .zero
    @State private var listing = false
    @State private var problem: SheetProblem?
    @State private var moving: PageAddress?
    /// The notebook chosen in the picker; the move starts once the picker has closed.
    @State private var target: UUID?
    @State private var movingSheet: PageAddress?
    @State private var busy = false
    @State private var toast: GrimoireToast?
    /// How far two fingers have moved and zoomed the desk, until they lift.
    @State private var travel = DeskTravel()
    /// The sheet a finger is carrying: from its page, or by its header.
    @State private var carried: DeskCarry?
    @GestureState private var lifted: DeskCarry? = nil
    @State private var sheets: [PageAddress: DeskSheetInfo] = [:]
    #if DEBUG
    @AppStorage(DeskContactView.showsContactsKey) private var showsContacts = false
    #endif
    private var desk: PersonalDesk { store.state.current }
    /// Whether sheets lie freely, where they can be written on.
    private func liesFreely(in size: CGSize) -> Bool {
        !desk.items.isEmpty && !desk.sideBySide && !lists(in: size)
    }
    private func lists(in size: CGSize) -> Bool {
        listing || typeSize.isAccessibilitySize || size.height < 280
    }
    /// The sheet being written on is on show, or there is none.
    private var liveIsShown: Bool {
        guard let live = writing.live else { return true }
        return liesFreely(in: surfaceSize) && desk.items.contains { $0.id == live }
    }

    private func edit(_ action: (inout PersonalDesk) -> Void) {
        store.update { action(&$0.current) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.damaged {
                ManuscriptEmptyState("Desk layout unavailable", symbol: "exclamationmark.triangle",
                                     note: "Your notebooks are still available in the Library. Reset desks to start with an empty desk. A copy of the old layout is kept.") {
                    Button("Reset desks") { store.reset() }.grimoirePrimaryButton()
                }
            } else {
                toolbar
                Divider().overlay(ReleaseAppearance.border)
                GeometryReader { proxy in
                    if desk.items.isEmpty {
                        ManuscriptEmptyState("Your desk is ready", symbol: "rectangle.on.rectangle",
                                             note: "Open a notebook and choose Pages › Pin to desk. The original stays in its notebook.") {
                            Button("Open Library", action: library).grimoirePrimaryButton()
                        }
                    } else if lists(in: proxy.size) {
                        List(desk.items) { item in
                            header(item)
                                .listRowBackground(ReleaseAppearance.panel)
                        }
                        .scrollContentBackground(.hidden)
                    } else if desk.sideBySide {
                        let width = max(246, (proxy.size.width - 36) / 2)
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: ReleaseAppearance.Spacing.panel) {
                                ForEach(desk.items) { item in
                                    card(item).frame(width: width, height: proxy.size.height - 24)
                                }
                            }.padding(ReleaseAppearance.Spacing.panel)
                        }
                    } else {
                        surface(proxy.size)
                    }
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { surfaceSize = $0 }
                .id(desk.id)
                .overlay(alignment: .top) {
                    if let problem = ink.problems.first { refused(problem) }
                }
            }
        }
        .background(ReleaseAppearance.shelf)
        .onAppear(perform: writing.connect)
        .onDisappear(perform: writing.leave)
        .onChange(of: liveIsShown) { _, shown in if !shown { arrange() } }
        .task(id: model.books) {
            let packages = model.books.map { model.package($0) }
            let sources = await Task.detached(priority: .utility) {
                var books = Set<UUID>()
                return packages.compactMap { try? $0.summary() }.filter { source in
                    guard let book = source.bookID else { return false }
                    return books.insert(book).inserted
                }
            }.value
            if !Task.isCancelled { bookSources = sources }
        }
        .alert(creating ? "New desk" : "Rename desk", isPresented: $editingName) {
            TextField("Desk name", text: $draft)
            Button("Cancel", role: .cancel) {}
            Button(creating ? "Create" : "Save") {
                let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                if creating { store.update { $0.add(name, infinite: false) } }
                else { edit { $0.name = name } }
            }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert(problem?.title ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
               presenting: problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
        .sheet(item: $moving, onDismiss: startMove) { address in
            MoveSheetPicker(model: model, sheet: address.notebookID) { notebook in
                movingSheet = address
                target = notebook
            }
        }
        .disabled(busy)
        .overlay { if busy { ProgressView("Moving sheet…").controlSize(.large) } }
        .grimoireToast($toast)
        .confirmationDialog("Remove this desk? Its notebooks and pages will stay in the Library.",
                            isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Remove desk", role: .destructive) { store.update { $0.removeCurrent() } }
        }
    }

    private var toolbar: some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            Menu {
                ForEach(store.state.desks) { option in
                    Button { store.update { $0.select(option.id) } } label: {
                        Label(option.name, systemImage: option.id == desk.id ? "checkmark" : "rectangle.on.rectangle")
                    }
                }
                Divider()
                Button("New desk", systemImage: "plus") { creating = true; draft = ""; editingName = true }
                Button("New loose sheet", systemImage: "doc.badge.plus") {
                    let page = NotebookCreation().document().pages[0]
                    guard let id = model.newNotebook(titled: "Loose sheet", pages: [page]) else {
                        problem = SheetProblem(title: "Could not create sheet", message: model.status)
                        return
                    }
                    let address = PageAddress(notebookID: id, pageID: page.id)
                    edit { $0.pin(address) }
                    open(address)
                }
                Button("Rename desk", systemImage: "pencil") { creating = false; draft = desk.name; editingName = true }
                if store.state.desks.count > 1 {
                    Button("Remove desk", systemImage: "trash", role: .destructive) { confirmRemoval = true }
                }
            } label: {
                HStack { Text(desk.name).manuscriptText(.headline).lineLimit(1); Image(systemName: "chevron.down") }
                    .frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
            }.accessibilityLabel("Switch desk").accessibilityValue(desk.name)
            Spacer(minLength: 0)
            Button {
                let doc = model.document
                if let id = doc.selectedPageID ?? doc.pages.first?.id {
                    edit { $0.pin(PageAddress(notebookID: doc.id, pageID: id)) }
                }
            } label: { Image(systemName: "pin").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget) }
            .accessibilityLabel("Pin current page")
            Button(action: library) { Image(systemName: "books.vertical").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget) }
                .accessibilityLabel("Browse library")
            Menu {
                if let address = desk.focused, desk.items.contains(where: { $0.id == address }) {
                    Button("Resume desk", systemImage: "arrow.uturn.forward") { open(address) }
                    Divider()
                }
                if writing.live != nil {
                    Button("Arrange sheets", systemImage: "hand.draw", action: arrange)
                    Divider()
                }
                Button("Arrange freely", systemImage: "rectangle.on.rectangle") { listing = false; edit { $0.sideBySide = false } }
                Button("Side by side", systemImage: "rectangle.split.2x1") { listing = false; edit { $0.sideBySide = true } }
                Button("List", systemImage: "list.bullet") { listing = true }
                Divider()
                Toggle("Infinite desk", isOn: Binding(get: { desk.infinite }, set: { enabled in
                    edit { $0.setInfinite(enabled) }
                }))
                Button("Reset view", systemImage: "scope") {
                    listing = false
                    edit { $0.resetView(in: surfaceSize) }
                }
                Button("Undo desk change", systemImage: "arrow.uturn.backward") { store.undo() }.disabled(!store.canUndo)
                #if DEBUG
                Toggle("Show contacts", isOn: $showsContacts)
                #endif
            } label: { Image(systemName: "slider.horizontal.3").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget) }
            .accessibilityLabel("Desk options")
        }
        .foregroundStyle(ReleaseAppearance.ink)
        .padding(.horizontal, ReleaseAppearance.Spacing.panel).padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.chrome)
    }

    /// The desk as it is drawn this moment, with whatever the fingers are moving.
    private func shown(in size: CGSize) -> PersonalDesk {
        var view = desk
        if let carry = lifted ?? carried { view.shift(carry.address, by: carry.translation, in: size) }
        travel.apply(to: &view, in: size)
        return view
    }

    private func surface(_ size: CGSize) -> some View {
        let view = shown(in: size)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(ReleaseAppearance.shelf)
            ForEach(view.items) { item in
                if view.frame(for: item, in: size).intersects(CGRect(origin: .zero, size: size)) {
                    placed(item, on: view, in: size)
                }
            }
            DeskContacts(desk: view, sheets: sheets, ink: ink, erasing: writing.erasing, color: writing.color,
                         contact: writing.contact, live: writing.live, open: open, refuse: { reason in
                toast = GrimoireToast(text: reason, symbol: "pencil.slash")
            }, carry: { carry, done in
                carried = done ? nil : carry
                if done, let carry { edit { $0.drag(carry.address, translation: carry.translation, in: size) } }
            }, navigate: { pan, zoom, done in
                let next = DeskTravel(pan: pan, zoom: zoom)
                travel = done ? DeskTravel() : next
                if done { edit { next.apply(to: &$0, in: size) } }
            })
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .overlay(alignment: .bottom) {
            if let tools = writing.tools { tools(arrange).padding(ReleaseAppearance.Spacing.panel) }
        }
    }

    /// Gives the pages back to the fingers, once what was written is saved.
    private func arrange() {
        if let reason = writing.arrange() { toast = GrimoireToast(text: reason, symbol: "exclamationmark.triangle") }
    }

    /// A sheet that could not be written on, by name, and what would let it. Its ink waits on it.
    private func refused(_ problem: DeskInk.Problem) -> some View {
        let holdsInk = ink.holdsInk(for: problem.address)
        return VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
            Label(problem.title, systemImage: "exclamationmark.triangle").manuscriptText(.headline)
            Text(holdsInk ? problem.refusal.reason + " Your ink stays here while Grimoire is open." : problem.refusal.reason)
                .manuscriptText(.callout)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                Button(holdsInk ? "Discard ink" : "Dismiss", role: holdsInk ? .destructive : .cancel) {
                    ink.discard(problem.address)
                }
                .frame(minHeight: ReleaseAppearance.touchTarget)
                Spacer(minLength: 0)
                remedy(for: problem)
            }
        }
        .foregroundStyle(ReleaseAppearance.ink)
        .padding(ReleaseAppearance.Spacing.inset)
        .frame(maxWidth: 480)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border))
        .padding(ReleaseAppearance.Spacing.panel)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func remedy(for problem: DeskInk.Problem) -> some View {
        switch problem.refusal.help {
        case .tryAgain:
            Button("Try again") { ink.retry(problem.address) }.grimoirePrimaryButton()
        case .openPage:
            Button("Open page") { open(problem.address) }.grimoirePrimaryButton()
        case .editHere:
            Button("Edit here") { ink.retry(problem.address, takingOver: true) }.grimoirePrimaryButton()
        case .closeNotebook:
            // The notebook in use is not offered: it may hold the only copy of the last stroke.
            Menu("Close a notebook") {
                ForEach(model.tabs.ids.filter { $0 != model.document.id }, id: \.self) { id in
                    Button(model.title(id)) {
                        model.close(id)
                        ink.retry(problem.address)
                    }
                }
            }
            .frame(minHeight: ReleaseAppearance.touchTarget)
        }
    }

    /// One sheet where it lies: its header, then its page exactly where DeskPaper says the paper is,
    /// because that is where a contact will look for it.
    private func placed(_ item: PersonalDesk.Item, on view: PersonalDesk, in size: CGSize) -> some View {
        let frame = view.frame(for: item, in: size)
        let plain = DomainPage()
        let sheet = sheets[item.id]?.size ?? CGSize(width: plain.width, height: plain.height)
        let paper = DeskPaper(item, on: view, in: size, page: sheet)?.paper.size ?? .zero
        return VStack(spacing: 0) {
            header(item).padding(.leading, ReleaseAppearance.Spacing.panel)
                .frame(width: frame.width, height: PersonalDesk.headerHeight)
                .contentShape(Rectangle())
                .gesture(DragGesture(coordinateSpace: .global)
                    .updating($lifted) { value, state, _ in state = DeskCarry(address: item.id, translation: value.translation) }
                    .onEnded { value in edit { $0.drag(item.id, translation: value.translation, in: size) } })
                .modifier(RestingHand(contact: writing.contact))
            pageButton(item).frame(width: paper.width, height: paper.height)
                .overlay {
                    if writing.live == item.id { writing.canvas }
                    else if let still = writing.stills[item.id] { DeskStill(view: still).allowsHitTesting(false) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: frame.width, height: frame.height)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .overlay {
            if writing.live == item.id {
                RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                    .strokeBorder(ReleaseAppearance.accent, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .shadow(color: .black.opacity(0.15), radius: 6, y: 4)
        .rotationEffect(.degrees(item.angle))
        .position(x: frame.midX, y: frame.midY)
    }

    private func pageButton(_ item: PersonalDesk.Item) -> some View {
        Button { open(item.id) } label: {
            DeskPage(model: model, address: item.id, revision: model.openDocument(item.id.notebookID)?.revision,
                     live: writing.live == item.id, onLoad: { page in
                let info = DeskSheetInfo(page)
                if sheets[item.id] != info { sheets[item.id] = info }
            }, onShown: { writing.clearStill(item.id) })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Focus page")
    }

    private func card(_ item: PersonalDesk.Item) -> some View {
        VStack(spacing: 0) {
            header(item).padding(.leading, ReleaseAppearance.Spacing.panel)
            pageButton(item)
        }
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .shadow(color: .black.opacity(0.15), radius: 6, y: 4)
    }

    private func header(_ item: PersonalDesk.Item) -> some View {
        DeskHeader(model: model, address: item.id, focus: { open(item.id) }) { loose in
            itemMenu(item, loose: loose)
        }
    }

    private func itemMenu(_ item: PersonalDesk.Item, loose: Bool) -> some View {
        Menu {
            Button("Focus page", systemImage: "arrow.up.left.and.arrow.down.right") { open(item.id) }
            if !desk.sideBySide && !listing {
                if writing.live == item.id {
                    Button("Arrange sheets", systemImage: "hand.draw", action: arrange)
                } else {
                    Button("Write on this page", systemImage: "pencil.line") { ink.write(on: item.id) }
                }
            }
            if !desk.sideBySide && desk.items.count > 1 {
                Button("Write beside a reference", systemImage: "rectangle.split.2x1") {
                    listing = false
                    edit { $0.sideBySide = true }
                    open(item.id)
                }
            }
            if !bookSources.isEmpty {
                Menu("Read alongside this page", systemImage: "book.pages") {
                    ForEach(bookSources, id: \.id) { source in
                        if let book = source.bookID {
                            Button(source.title) { study(item.id, book) }
                        }
                    }
                }
            }
            Button("Show on desk", systemImage: "scope") {
                listing = false
                edit { $0.sideBySide = false; $0.pin(item.id) }
            }
            if !desk.sideBySide && !listing {
                Button("Larger", systemImage: "plus.magnifyingglass") { resize(item, by: 0.2) }
                Button("Smaller", systemImage: "minus.magnifyingglass") { resize(item, by: -0.2) }
                if desk.infinite {
                    Button("Tilt page", systemImage: "rotate.right") {
                        edit { value in
                            if let i = value.items.firstIndex(where: { $0.id == item.id }) {
                                value.items[i].angle = item.angle >= 10 ? -10 : item.angle + 5
                            }
                        }
                    }
                }
            }
            if loose {
                Section("Loose sheet") {
                    Button("Duplicate sheet", systemImage: "plus.square.on.square") { duplicate(item.id) }
                    Button("Move to notebook…", systemImage: "arrow.right.doc.on.clipboard") { moving = item.id }
                }
            }
            Button("Remove reference", systemImage: "pin.slash", role: .destructive) {
                edit { $0.unpin(item.id) }
            }
        } label: { Image(systemName: "ellipsis").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget) }
        .accessibilityLabel("Page options")
    }

    /// A separate sheet with the same ink, pinned beside the original.
    private func duplicate(_ address: PageAddress) {
        guard let copy = model.duplicateNotebook(address.notebookID) else {
            problem = SheetProblem(title: "Could not duplicate sheet", message: model.status)
            return
        }
        edit { $0.pin(PageAddress(notebookID: copy, pageID: address.pageID)) }
        toast = GrimoireToast(text: model.status, symbol: "plus.square.on.square")
    }

    private func startMove() {
        guard let address = movingSheet, let target else { return }
        arrange()
        movingSheet = nil
        self.target = nil
        busy = true
        Task {
            defer { busy = false }
            guard let moved = await model.moveSheet(address, to: target) else {
                problem = SheetProblem(title: "Could not move sheet", message: model.status)
                return
            }
            if let kept = moved.kept {
                problem = SheetProblem(title: "Page added to \(model.title(target))", message: kept)
                return
            }
            toast = GrimoireToast(text: "Moved to \(model.title(target))", symbol: "arrow.right.doc.on.clipboard",
                                  actionTitle: "Undo") { undo(moved) }
        }
    }

    private func undo(_ moved: WorkspaceModel.SheetMove) {
        busy = true
        Task {
            defer { busy = false }
            if await !model.undoMove(moved) {
                problem = SheetProblem(title: "Could not undo the move", message: model.status)
            }
        }
    }

    private func resize(_ item: PersonalDesk.Item, by delta: CGFloat) {
        edit { value in
            if let index = value.items.firstIndex(where: { $0.id == item.id }) {
                value.items[index].size = min(2, max(0.5, item.size + delta))
            }
        }
    }
}

private struct SheetProblem {
    let title: String
    let message: String
}

/// Chooses the notebook a loose sheet moves into.
@MainActor private struct MoveSheetPicker: View {
    let model: WorkspaceModel
    let sheet: UUID
    let choose: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var notebooks: [(id: UUID, title: String)]?
    @State private var query = ""

    private var shown: [(id: UUID, title: String)] {
        let all = notebooks ?? []
        return query.isEmpty ? all : all.filter { $0.title.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(shown, id: \.id) { notebook in
                        Button {
                            dismiss()
                            choose(notebook.id)
                        } label: {
                            Label(notebook.title, systemImage: "book.closed")
                                .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                        }
                    }
                } footer: {
                    if !shown.isEmpty {
                        Text("The page goes to the end of that notebook. Desks and links follow it, and the empty sheet goes to Recently Deleted.").manuscriptNote()
                    }
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .manuscriptList()
            .overlay {
                if notebooks == nil { ProgressView() }
                else if shown.isEmpty { Text(query.isEmpty ? "No other notebooks yet" : "No notebooks match") }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a notebook")
            .navigationTitle("Move sheet to").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                notebooks = model.books.filter { $0 != sheet }.map { (id: $0, title: model.title($0)) }
                    .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            }
        }
    }
}

/// What two fingers have done to the desk so far.
private struct DeskTravel: Equatable {
    var pan: CGSize = .zero
    var zoom: CGFloat = 1

    func apply(to desk: inout PersonalDesk, in size: CGSize) {
        if desk.infinite {
            desk.offset.x += pan.width / max(1, size.width * desk.zoom)
            desk.offset.y += pan.height / max(1, size.height * desk.zoom)
        }
        desk.zoom = min(2, max(0.4, desk.zoom * zoom))
    }
}

/// Leaves what it covers alone while the Pencil is down, for the hand that holds it.
private struct RestingHand: ViewModifier {
    let contact: PassthroughSubject<Bool, Never>
    @State private var writing = false
    func body(content: Content) -> some View {
        content.allowsHitTesting(!writing).onReceive(contact) { writing = $0 }
    }
}

@MainActor private struct DeskHeader<Options: View>: View {
    let model: WorkspaceModel
    let address: PageAddress
    let focus: () -> Void
    /// Only loose sheets offer transfer actions.
    let options: (_ loose: Bool) -> Options
    @State private var caption = "Page"
    @State private var loose = false

    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            Button(action: focus) {
                Text(caption).manuscriptText(.callout).foregroundStyle(ReleaseAppearance.ink)
                    .lineLimit(2).frame(minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
            }.buttonStyle(.borderless)
            Spacer(minLength: 0)
            options(loose)
        }
        .task(id: address) {
            let summary: NotebookSummary?
            let name: String?
            if let document = model.openDocument(address.notebookID) {
                summary = NotebookSummary(document)
                name = document.pages.first { $0.id == address.pageID }?.name
            } else {
                let package = model.package(address.notebookID)
                let id = address.pageID
                let result = await Task.detached {
                    (try? package.summary(), try? package.previewPage(id)?.name)
                }.value
                summary = result.0
                name = result.1
            }
            caption = [summary?.title, name ?? "Page unavailable"].compactMap { $0 }.joined(separator: " · ")
            loose = name != nil && summary.map { SheetTransfer.isLoose(pages: $0.pageCount, bookID: $0.bookID) } == true
        }
    }
}

@MainActor struct DeskPage: View {
    let model: WorkspaceModel
    let address: PageAddress
    /// The notebook's revision while it is open, so the page is read again after an edit.
    var revision: Int? = nil
    /// The page has the live canvas over it, and is not drawn again until that has gone.
    var live = false
    /// Called with the page once it has been read.
    var onLoad: ((DomainPage) -> Void)? = nil
    /// Called when the picture shows the page as it is now.
    var onShown: (() -> Void)? = nil
    @State private var page: DomainPage?
    @State private var loaded = false
    private struct Reading: Hashable {
        let address: PageAddress
        let revision: Int?
        let live: Bool
    }
    var body: some View {
        Group {
            if let page { PagePreview23(page: page, maxWidth: .infinity, maxDimension: 1024, onShown: onShown) }
            else if loaded { Label("Page unavailable", systemImage: "exclamationmark.triangle") }
            else { ProgressView() }
        }
        .task(id: Reading(address: address, revision: revision, live: live)) {
            guard !live || page == nil else { return }
            let next: DomainPage?
            if let document = model.openDocument(address.notebookID) {
                next = document.pages.first { $0.id == address.pageID }
            } else {
                let package = model.package(address.notebookID)
                next = await Task.detached { try? package.previewPage(address.pageID) }.value
            }
            guard !Task.isCancelled else { return }
            loaded = true
            guard next != page else {
                onShown?()
                return
            }
            page = next
            if let next { onLoad?(next) }
        }
    }
}
