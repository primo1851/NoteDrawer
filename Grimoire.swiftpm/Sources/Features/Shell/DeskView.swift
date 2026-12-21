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

    func update(_ change: (inout PersonalDesks) -> Void) {
        guard !damaged else { return }
        var next = state
        change(&next)
        guard next != state else { return }
        do {
            let data = try JSONEncoder().encode(next)
            _ = try PersonalDesks.read(data)
            UserDefaults.standard.set(data, forKey: key)
            previous = state
            state = next
        } catch {
            // The change could not be saved. The stored layout is still good, so keep it.
        }
    }

    /// Starts again with an empty desk. The unreadable layout is kept to one side.
    func reset() {
        guard damaged else { return }
        PersonalDesks.setAside(in: .standard)
        state = PersonalDesks()
        previous = nil
        damaged = false
    }

    func undo() {
        guard let previous else { return }
        update { $0 = previous }
        self.previous = nil
    }
}

@MainActor struct DeskView: View {
    @ObservedObject var model: WorkspaceModel
    let open: (PageAddress) -> Void
    let study: (UUID) -> Void
    let library: () -> Void
    @ObservedObject private var store = DeskStore.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editingName = false
    @State private var creating = false
    @State private var draft = ""
    @State private var confirmRemoval = false
    @State private var listing = false
    @State private var sheetError = false
    @GestureState private var pan: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    private var desk: PersonalDesk { store.state.current }

    private func edit(_ action: (inout PersonalDesk) -> Void) {
        store.update { action(&$0.current) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.damaged {
                ContentUnavailableView {
                    Label("Desk layout unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Your notebooks are still available in the Library. Reset desks to start with an empty desk. A copy of the old layout is kept.")
                } actions: {
                    Button("Reset desks") { store.reset() }.grimoirePrimaryButton()
                }
            } else {
                toolbar
                Divider()
                GeometryReader { proxy in
                    if desk.items.isEmpty {
                        ContentUnavailableView {
                            Label("Your desk is ready", systemImage: "rectangle.on.rectangle")
                        } description: {
                            Text("Open a notebook and choose Pages › Pin to desk. The original stays in its notebook.")
                        } actions: {
                            Button("Open Library", action: library).grimoirePrimaryButton()
                        }
                    } else if listing || typeSize.isAccessibilitySize || proxy.size.height < 280 {
                        List(desk.items) { item in
                            header(item)
                        }
                    } else if desk.sideBySide {
                        let width = max(246, (proxy.size.width - 36) / 2)
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 12) {
                                ForEach(desk.items) { item in
                                    card(item).frame(width: width, height: proxy.size.height - 24)
                                }
                            }.padding(12)
                        }
                    } else {
                        surface(proxy.size)
                    }
                }
                .id(desk.id)
            }
        }
        .background(ReleaseAppearance.shelf)
        .alert(creating ? "New desk" : "Rename desk", isPresented: $editingName) {
            TextField("Desk name", text: $draft)
            Button("Cancel", role: .cancel) {}
            Button(creating ? "Create" : "Save") {
                let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                if creating { store.update { $0.add(name, infinite: false) } }
                else { edit { $0.name = name } }
            }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert("Could not create sheet", isPresented: $sheetError) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.status) }
        .confirmationDialog("Remove this desk? Its notebooks and pages will stay in the Library.",
                            isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Remove desk", role: .destructive) { store.update { $0.removeCurrent() } }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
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
                        sheetError = true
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
                    .frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("Switch desk").accessibilityValue(desk.name)
            Spacer(minLength: 0)
            Button {
                let doc = model.document
                if let id = doc.selectedPageID ?? doc.pages.first?.id {
                    edit { $0.pin(PageAddress(notebookID: doc.id, pageID: id)) }
                }
            } label: { Image(systemName: "pin").frame(width: 44, height: 44) }
            .accessibilityLabel("Pin current page")
            Button(action: library) { Image(systemName: "books.vertical").frame(width: 44, height: 44) }
                .accessibilityLabel("Browse library")
            Menu {
                Button("Arrange freely", systemImage: "rectangle.on.rectangle") { listing = false; edit { $0.sideBySide = false } }
                Button("Side by side", systemImage: "rectangle.split.2x1") { listing = false; edit { $0.sideBySide = true } }
                Button("List", systemImage: "list.bullet") { listing = true }
                Divider()
                Toggle("Infinite desk", isOn: Binding(get: { desk.infinite }, set: { enabled in
                    edit { $0.setInfinite(enabled) }
                }))
                Button("Reset view", systemImage: "scope") { edit { $0.zoom = 1; $0.offset = .zero } }
                Button("Undo desk change", systemImage: "arrow.uturn.backward") { store.undo() }.disabled(!store.canUndo)
            } label: { Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44) }
            .accessibilityLabel("Desk options")
        }
        .foregroundStyle(ReleaseAppearance.ink)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(ReleaseAppearance.chrome)
    }

    private func surface(_ size: CGSize) -> some View {
        var view = desk
        view.zoom = min(2, max(0.4, desk.zoom * pinch))
        let scale = CGSize(width: max(1, size.width * desk.zoom), height: max(1, size.height * desk.zoom))
        if desk.infinite {
            view.offset.x += pan.width / scale.width
            view.offset.y += pan.height / scale.height
        }
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(ReleaseAppearance.shelf).contentShape(Rectangle())
                .gesture(DragGesture().updating($pan) { value, state, _ in state = value.translation }
                    .onEnded { value in
                        guard desk.infinite else { return }
                        edit {
                            $0.offset.x += value.translation.width / scale.width
                            $0.offset.y += value.translation.height / scale.height
                        }
                    })
            ForEach(view.items) { item in
                let frame = view.frame(for: item, in: size)
                if frame.intersects(CGRect(origin: .zero, size: size)) {
                    DeskPlacement(frame: frame, angle: item.angle, move: { translation in
                        edit { $0.drag(item.id, translation: translation, in: size) }
                    }) { card(item) }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .simultaneousGesture(MagnificationGesture().updating($pinch) { value, state, _ in state = value }
            .onEnded { value in edit { $0.zoom = min(2, max(0.4, $0.zoom * value)) } })
    }

    private func card(_ item: PersonalDesk.Item) -> some View {
        VStack(spacing: 0) {
            header(item).padding(.leading, 10)
            Button { open(item.id) } label: {
                DeskPage(model: model, address: item.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Focus page")
        }
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.15), radius: 6, y: 4)
    }

    private func header(_ item: PersonalDesk.Item) -> some View {
        DeskHeader(model: model, address: item.id, focus: { open(item.id) }) { hasBook in
            itemMenu(item, hasBook: hasBook)
        }
    }

    private func itemMenu(_ item: PersonalDesk.Item, hasBook: Bool) -> some View {
        Menu {
            Button("Focus page", systemImage: "arrow.up.left.and.arrow.down.right") { open(item.id) }
            if hasBook {
                Button("Resume book with notes", systemImage: "book") { study(item.id.notebookID) }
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
            Button("Remove reference", systemImage: "pin.slash", role: .destructive) {
                edit { $0.items.removeAll { $0.id == item.id } }
            }
        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
        .accessibilityLabel("Page options")
    }

    private func resize(_ item: PersonalDesk.Item, by delta: CGFloat) {
        edit { value in
            if let index = value.items.firstIndex(where: { $0.id == item.id }) {
                value.items[index].size = min(2, max(0.5, item.size + delta))
            }
        }
    }
}

private struct DeskPlacement<Content: View>: View {
    let frame: CGRect
    let angle: Double
    let move: (CGSize) -> Void
    @ViewBuilder let content: () -> Content
    @GestureState private var translation: CGSize = .zero
    var body: some View {
        content().frame(width: frame.width, height: frame.height)
            .rotationEffect(.degrees(angle))
            .gesture(DragGesture(coordinateSpace: .global)
                .updating($translation) { value, state, _ in state = value.translation }
                .onEnded { move($0.translation) })
            .position(x: frame.midX + translation.width, y: frame.midY + translation.height)
    }
}

@MainActor private struct DeskHeader<Options: View>: View {
    let model: WorkspaceModel
    let address: PageAddress
    let focus: () -> Void
    let options: (Bool) -> Options
    @State private var caption = "Page"
    @State private var hasBook = false

    var body: some View {
        HStack(spacing: 2) {
            Button(action: focus) {
                Text(caption).manuscriptText(.callout).foregroundStyle(ReleaseAppearance.ink)
                    .lineLimit(2).frame(minHeight: 44, alignment: .leading)
            }.buttonStyle(.borderless)
            Spacer(minLength: 0)
            options(hasBook)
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
            hasBook = summary?.bookID != nil && name != nil
        }
    }
}

@MainActor private struct DeskPage: View {
    let model: WorkspaceModel
    let address: PageAddress
    @State private var page: DomainPage?
    @State private var loaded = false
    var body: some View {
        Group {
            if let page { PagePreview23(page: page, maxWidth: 1100, maxDimension: 1024) }
            else if loaded { Label("Page unavailable", systemImage: "exclamationmark.triangle") }
            else { ProgressView() }
        }
        .task(id: address) {
            if let document = model.openDocument(address.notebookID) {
                page = document.pages.first { $0.id == address.pageID }
            } else {
                let package = model.package(address.notebookID)
                page = await Task.detached { try? package.previewPage(address.pageID) }.value
            }
            loaded = true
        }
    }
}
