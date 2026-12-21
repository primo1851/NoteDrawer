import SwiftUI

/// The Library's spaces (KAN-122): rename one, change its symbol, choose how its new notebooks
/// start, or add another. Notebooks keep a space's key, so nothing here changes a notebook.
@MainActor struct SpacesSheet: View {
    @ObservedObject var model: WorkspaceModel
    /// The space the shell is showing, by key; "" is All.
    @Binding var chosen: String
    @AppStorage(SpaceList.storageKey) private var stored = ""
    @Environment(\.dismiss) private var dismiss
    @State private var editing: SpaceDraft?
    /// The notebooks without a space, once read.
    @State private var unsorted: NotebookSorting?
    @State private var sorting: NotebookSorting?

    private var list: SpaceList { SpaceList(stored: stored) }

    var body: some View {
        NavigationStack {
            List {
                if list.damaged {
                    Section {
                        Label("Your spaces couldn’t be read, so the original three are shown. A copy of the old list is kept when you save a change.",
                              systemImage: "exclamationmark.triangle")
                            .manuscriptText(.callout)
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
                Section {
                    ForEach(list.spaces) { space in row(space) }
                    Button("New space", systemImage: "plus") { editing = SpaceDraft() }
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                } footer: {
                    Text("Move a notebook to a space from its menu in the Library.")
                        .manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                .listRowBackground(ReleaseAppearance.panel)
                if let unsorted, !unsorted.entries.isEmpty {
                    Section {
                        Button("Sort notebooks…", systemImage: "tray.and.arrow.down") { sorting = unsorted }
                            .frame(minHeight: ReleaseAppearance.touchTarget)
                    } footer: {
                        Text(unsorted.entries.count == 1 ? "1 notebook has no space. It shows under All."
                             : "\(unsorted.entries.count) notebooks have no space. They show under All.")
                            .manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .scrollContentBackground(.hidden).grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .task(id: stored) { await findUnsorted() }
            .sheet(item: $sorting, onDismiss: { Task { await findUnsorted() } }) { found in
                SortNotebooksSheet(model: model, sorting: found)
            }
            .navigationTitle("Spaces").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $editing) { draft in
                SpaceEditor(draft: draft) { removed in if chosen == removed.key { chosen = "" } }
            }
        }
    }

    private func findUnsorted() async {
        if let found = await NotebookSorting.load(model) { unsorted = found }
    }

    private func row(_ space: LibrarySpace) -> some View {
        Button { editing = SpaceDraft(space, in: list) } label: {
            HStack {
                Label(list.name(space), systemImage: list.symbol(space)).foregroundStyle(ReleaseAppearance.ink)
                Spacer(minLength: ReleaseAppearance.Spacing.control)
                Image(systemName: "chevron.right").foregroundStyle(ReleaseAppearance.inkMuted).accessibilityHidden(true)
            }
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(list.name(space))
        .accessibilityHint("Edits this space")
    }
}

/// A space being edited, or a new one when `space` is nil.
struct SpaceDraft: Identifiable {
    let id = UUID()
    var space: LibrarySpace?
    var name = ""
    var symbol = "leaf"
    var start = NotebookStart()

    init() {}

    init(_ space: LibrarySpace, in list: SpaceList) {
        self.space = space
        name = list.name(space)
        symbol = list.symbol(space)
        start = list.start(space)
    }
}

@MainActor private struct SpaceEditor: View {
    @State var draft: SpaceDraft
    let onRemove: (LibrarySpace) -> Void
    @AppStorage(SpaceList.storageKey) private var stored = ""
    @Environment(\.dismiss) private var dismiss
    @State private var designing = false
    @State private var confirmsRemoval = false
    @State private var failed = false

    private var problem: String? { SpaceList(stored: stored).problem(with: draft.name, for: draft.space) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Space") {
                    TextField("Space name", text: $draft.name).frame(minHeight: ReleaseAppearance.touchTarget)
                    if let problem, !draft.name.isEmpty {
                        Text(problem).manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.accent)
                    }
                    symbols
                }
                .listRowBackground(ReleaseAppearance.panel)
                Section {
                    cover
                    Picker("Paper", selection: $draft.start.paperStyle) {
                        ForEach(NotebookPaperStyle.allCases) { style in Text(style.rawValue).tag(style) }
                    }
                    if NotebookPaperStyle(stored: draft.start.paper.style) != .blank {
                        Picker("Line spacing", selection: $draft.start.paperSpacing) {
                            ForEach(PaperSpacingChoice.allCases) { choice in
                                Text(choice.rawValue + " · " + choice.millimetres)
                                    .tag(choice == .standard ? nil : Optional(choice.points))
                            }
                        }
                    }
                    Picker("Default pen", selection: $draft.start.penChoice) {
                        Text("Standard").tag(PenKind?.none)
                        ForEach(PenKind.allCases) { kind in Text(kind.name).tag(Optional(kind)) }
                    }
                } header: {
                    Text("New notebooks start with")
                } footer: {
                    Text("These are suggestions. You can change them for each notebook, and existing notebooks stay as they are.")
                        .manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                .listRowBackground(ReleaseAppearance.panel)
                if let space = draft.space, !LibrarySpace.original.contains(space) {
                    Section {
                        Button("Remove space", systemImage: "trash", role: .destructive) { confirmsRemoval = true }
                            .frame(minHeight: ReleaseAppearance.touchTarget)
                            .confirmationDialog("Remove this space? Its notebooks stay in the Library, without a space.",
                                                isPresented: $confirmsRemoval, titleVisibility: .visible) {
                                Button("Remove space", role: .destructive) {
                                    if change({ $0.remove(space) }) { onRemove(space) }
                                }
                            }
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .scrollContentBackground(.hidden).grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle(draft.space == nil ? "New space" : "Edit space")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(draft.space == nil ? "Create" : "Save") { change(save) }.disabled(problem != nil)
                }
            }
            .sheet(isPresented: $designing) {
                NotebookCoverDesigner(title: "New notebook", initial: draft.start.jacket ?? NotebookJacket()) { design in
                    draft.start.cover = design.style
                    return true
                }
            }
            .alert("Couldn’t save the space", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your spaces and notebooks are unchanged. Try again.")
            }
        }
    }

    private var symbols: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: ReleaseAppearance.touchTarget))]) {
            ForEach(SpaceList.symbols, id: \.symbol) { choice in
                let selected = draft.symbol == choice.symbol
                Button { draft.symbol = choice.symbol } label: {
                    Image(systemName: choice.symbol)
                        .foregroundStyle(selected ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                        .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                        .background(selected ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                                    in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var cover: some View {
        Button { designing = true } label: {
            HStack {
                if let jacket = draft.start.jacket {
                    NotebookJacketView(design: jacket, title: "New notebook")
                        .frame(width: 98, height: 132)
                        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                }
                Label("Design cover", systemImage: "paintpalette")
            }
            .frame(minHeight: ReleaseAppearance.touchTarget)
        }
        if draft.start.cover != nil {
            Button("Use first page as cover") { draft.start.cover = nil }.frame(minHeight: ReleaseAppearance.touchTarget)
        }
    }

    private func save(_ list: inout SpaceList) {
        if let space = draft.space {
            list.rename(space, to: draft.name)
            list.setSymbol(draft.symbol, for: space)
            list.setStart(draft.start, for: space)
        } else {
            list.add(draft.name, symbol: draft.symbol, start: draft.start)
        }
    }

    /// Changes the list as it is stored now, so another window's change is kept.
    @discardableResult private func change(_ edit: (inout SpaceList) -> Void) -> Bool {
        var list = SpaceList.load()
        edit(&list)
        do { try list.save() } catch { failed = true; return false }
        dismiss()
        return true
    }
}

/// The choices of a notebook's start, as the pickers want them.
extension Binding where Value == NotebookStart {
    var paperStyle: Binding<NotebookPaperStyle> {
        Binding<NotebookPaperStyle>(
            get: { NotebookPaperStyle(stored: wrappedValue.paper.style) },
            set: { wrappedValue.paper = PaperPreset(style: $0.rawValue, spacing: wrappedValue.paper.spacing) })
    }
    var paperSpacing: Binding<Double?> {
        Binding<Double?>(get: { wrappedValue.paper.spacing },
                         set: { wrappedValue.paper = PaperPreset(style: wrappedValue.paper.style, spacing: $0) })
    }
    var penChoice: Binding<PenKind?> {
        Binding<PenKind?>(get: { wrappedValue.penKind }, set: { wrappedValue.pen = $0?.rawValue })
    }
}
