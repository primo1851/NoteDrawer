import SwiftUI

/// Home (KAN-129, plain until KAN-130 dresses it): the notebook to continue, recent ones in the
/// chosen space, and a new notebook.
@MainActor struct ShellHomeView: View {
    @ObservedObject var model: WorkspaceModel
    let space: LibrarySpace?
    let onOpen: (UUID) -> Void
    let onNew: () -> Void

    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    @State private var titles: [UUID: String] = [:]

    private var lists: (continuing: UUID?, others: [UUID]) {
        ShellHome.recent(recent: UserDefaults.standard.stringArray(forKey: "grimoire.gallery.recentIDs") ?? [],
                         available: model.books, spaces: LibrarySpace.decode(spaceData), in: space)
    }

    var body: some View {
        let shown = lists
        ScrollView {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.section) {
                Text(space.map { $0.rawValue } ?? "Home").manuscriptText(.display)
                    .foregroundStyle(ReleaseAppearance.ink)
                    .accessibilityAddTraits(.isHeader)
                if let latest = shown.continuing {
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                        ManuscriptDropCapHeading("Continue")
                        continueCard(latest)
                    }
                } else {
                    Text(space.map { "No notebooks in \($0.rawValue) yet." } ?? "No notebooks yet.")
                        .manuscriptText(.body).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                if !shown.others.isEmpty {
                    VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                        Text("Recent").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent)
                            .textCase(nil)
                            .accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: ReleaseAppearance.Spacing.inset)],
                                  alignment: .leading, spacing: ReleaseAppearance.Spacing.inset) {
                            ForEach(shown.others, id: \.self) { id in recentTile(id) }
                        }
                    }
                }
                Button("New notebook", action: onNew).grimoirePrimaryButton()
            }
            .padding(ReleaseAppearance.Spacing.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(ReleaseAppearance.shelf)
        .task(id: [shown.continuing].compactMap { $0 } + shown.others) { await loadTitles([shown.continuing].compactMap { $0 } + shown.others) }
    }

    private func title(_ id: UUID) -> String { titles[id] ?? "Notebook" }

    private func continueCard(_ id: UUID) -> some View {
        Button { onOpen(id) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.inset) {
                ReleaseNotebookCover(model: model, id: id, fillsCover: true)
                    .frame(width: 72, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    Text(title(id)).manuscriptText(.title2).foregroundStyle(ReleaseAppearance.ink)
                    Text("Continue writing").manuscriptText(.callout).foregroundStyle(ReleaseAppearance.inkMuted)
                }
                Spacer(minLength: 0)
            }
            .padding(ReleaseAppearance.Spacing.inset)
            .manuscriptCard(framed: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Continue \(title(id))")
    }

    private func recentTile(_ id: UUID) -> some View {
        Button { onOpen(id) } label: {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                ReleaseNotebookCover(model: model, id: id, fillsCover: true)
                    .frame(height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
                    .accessibilityHidden(true)
                Text(title(id)).manuscriptText(.callout).foregroundStyle(ReleaseAppearance.ink).lineLimit(2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title(id))
    }

    /// Titles from open notebooks first, then from each closed one's summary, off the main thread.
    private func loadTitles(_ ids: [UUID]) async {
        var found: [UUID: String] = [:]
        for id in ids { if let document = model.openDocument(id) { found[id] = document.title } }
        let packages = ids.filter { found[$0] == nil }.map { ($0, model.package($0)) }
        let read = await Task.detached(priority: .userInitiated) { () -> [UUID: String] in
            var result: [UUID: String] = [:]
            for (id, package) in packages { if let summary = try? package.summary() { result[id] = summary.title } }
            return result
        }.value
        guard !Task.isCancelled else { return }
        titles = found.merging(read) { first, _ in first }
    }
}
