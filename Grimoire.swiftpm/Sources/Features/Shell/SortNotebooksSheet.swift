import SwiftUI

/// "Sort your notebooks" (KAN-122): a space for each notebook that has none. Not now leaves every
/// notebook as it was, and one without a choice stays under All.
@MainActor struct SortNotebooksSheet: View {
    @ObservedObject var model: WorkspaceModel
    @State var sorting: NotebookSorting
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    @AppStorage(NotebookSorting.offeredKey) private var offered = false
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    /// How many notebooks could not keep their space inside them; nil while there is nothing to say.
    @State private var failed: Int?

    private var list: SpaceList { SpaceList(stored: spaceListData) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Choose a space for each notebook. Home, search and themes can then show one space at a time. Any you skip stay under All.")
                        .fixedSize(horizontal: false, vertical: true)
                    restMenu
                } footer: {
                    Text(sorting.progress).manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                .listRowBackground(ReleaseAppearance.panel)
                Section {
                    ForEach(sorting.entries) { entry in row(entry) }
                } footer: {
                    Text("You can change a notebook's space later from its menu in the Library.")
                        .manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .scrollContentBackground(.hidden).grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .disabled(saving)
            .overlay { if saving { ProgressView("Saving…").controlSize(.large) } }
            .navigationTitle("Sort your notebooks").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(saving || sorting.choices.isEmpty)
                }
            }
            .alert("Some notebooks couldn’t be updated", isPresented: Binding(
                get: { failed != nil }, set: { if !$0 { failed = nil } }
            ), presenting: failed) { _ in
                Button("OK") { dismiss() }
            } message: { count in
                Text("Every space you chose is set on this iPad. It couldn’t be saved inside \(count == 1 ? "1 notebook" : "\(count) notebooks"), so an exported copy won’t carry it.")
            }
        }
        .interactiveDismissDisabled(saving || !sorting.choices.isEmpty)
        // Counted as offered only once it is on screen, so one that never appeared comes back.
        .onAppear { offered = true }
    }

    private var restMenu: some View {
        Menu {
            ForEach(list.spaces) { space in
                Button(list.name(space), systemImage: list.symbol(space)) { sorting.putRest(in: space) }
            }
        } label: {
            Label("Put the rest in…", systemImage: "tray.and.arrow.down")
                .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .disabled(sorting.remaining == 0)
        .accessibilityHint("Fills in the notebooks you haven’t chosen a space for")
    }

    private func row(_ entry: NotebookSorting.Entry) -> some View {
        Picker(selection: Binding(get: { sorting.choices[entry.id] }, set: { sorting.choose($0, for: entry.id) })) {
            Text("No space").tag(LibrarySpace?.none)
            ForEach(list.spaces) { space in
                Label(list.name(space), systemImage: list.symbol(space)).tag(Optional(space))
            }
        } label: {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(entry.title).lineLimit(2)
                Text(entry.detail).manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
        .pickerStyle(.menu)
        .frame(minHeight: ReleaseAppearance.touchTarget)
    }

    private func save() {
        saving = true
        Task {
            let missed = await model.assignSpaces(sorting.choices)
            saving = false
            if missed == 0 { dismiss() } else { failed = missed }
        }
    }
}

extension NotebookSorting {
    /// Reads each notebook's title and space off the main thread. nil when the view that asked has gone.
    @MainActor static func load(_ model: WorkspaceModel) async -> NotebookSorting? {
        let open = model.books.compactMap { id in model.openDocument(id).map { NotebookSummary($0) } }
        let known = Set(open.map(\.id))
        let packages = model.books.filter { !known.contains($0) }.map { model.package($0) }
        let read = await Task.detached(priority: .userInitiated) { () -> [NotebookSummary] in
            var found: [NotebookSummary] = []
            for package in packages { if let summary = try? package.summary() { found.append(summary) } }
            return found
        }.value
        guard !Task.isCancelled else { return nil }
        let defaults = UserDefaults.standard
        return NotebookSorting(notebooks: open + read,
                               stored: defaults.string(forKey: "grimoire.gallery.spaces") ?? "{}",
                               list: SpaceList.load(from: defaults),
                               recent: defaults.stringArray(forKey: "grimoire.gallery.recentIDs") ?? [])
    }
}

/// Shows "Sort your notebooks" once, over Home or the Library, after an update that finds
/// notebooks without a space.
@MainActor struct SortingOffer: ViewModifier {
    let model: WorkspaceModel
    /// The welcome card has been closed, so this library was in use before.
    let welcomed: Bool
    /// Something else is on screen, such as What's new. The offer waits for it to close.
    let waiting: Bool
    @AppStorage(NotebookSorting.offeredKey) private var offered = false
    @State private var sorting: NotebookSorting?

    func body(content: Content) -> some View {
        content
            .task(id: waiting) { await offer() }
            .sheet(item: $sorting) { found in SortNotebooksSheet(model: model, sorting: found) }
    }

    private func offer() async {
        guard !offered, !waiting else { return }
        guard NotebookSorting.offers(alreadyOffered: offered, welcomed: welcomed, notebooks: model.books.count) else {
            offered = true
            return
        }
        // Lets Home draw, and a closing sheet finish, first.
        try? await Task.sleep(for: .milliseconds(800))
        guard !Task.isCancelled, let found = await NotebookSorting.load(model), !Task.isCancelled else { return }
        if found.entries.isEmpty { offered = true } else { sorting = found }
    }
}
