import SwiftUI

/// Sorting a notebook after the fact: several pages to the start or the end, or out to another
/// notebook (or a new one), for a notebook of loose pages that gets organised later.
extension DomainWorkspace {
    /// The chosen pages in the notebook's order.
    func orderedPages(_ ids: Set<UUID>) -> [UUID] {
        model.document.pages.map(\.id).filter(ids.contains)
    }

    func pageCountText(_ count: Int) -> String { count == 1 ? "1 page" : "\(count) pages" }

    func movePagesToStart(_ ids: Set<UUID>) {
        let ordered = orderedPages(ids)
        guard !ordered.isEmpty else { return }
        model.execute([.movePages(ordered, to: 0)])
        Haptics.tap()
        showToast("Moved \(pageCountText(ordered.count)) to the start", symbol: "arrow.up.to.line", undo: { model.undo() })
    }

    func movePagesToEnd(_ ids: Set<UUID>) {
        let ordered = orderedPages(ids)
        guard !ordered.isEmpty else { return }
        model.execute([.movePages(ordered, to: model.document.pages.count)])
        Haptics.tap()
        showToast("Moved \(pageCountText(ordered.count)) to the end", symbol: "arrow.down.to.line", undo: { model.undo() })
    }

    /// Dropping one of several chosen pages on another page moves them all to just before it.
    func movePages(_ ids: Set<UUID>, before target: UUID) {
        guard !ids.contains(target) else { return }
        let ordered = orderedPages(ids)
        let rest = model.document.pages.filter { !ids.contains($0.id) }
        guard !ordered.isEmpty, let place = rest.firstIndex(where: { $0.id == target }) else { return }
        model.execute([.movePages(ordered, to: place)])
        Haptics.tap()
    }

    func askWhereToSend(_ ids: Set<UUID>, fromOverview: Bool) {
        sendingPages = orderedPages(ids)
        newNotebookTitle = ""
        if fromOverview { choosingNotebookInOverview = true } else { closePanels(); choosingNotebook = true }
    }

    /// The other notebooks, by name.
    var sendChoices: [(id: UUID, title: String)] {
        model.books.filter { $0 != model.document.id }
            .map { (id: $0, title: model.title($0)) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// Moves pages into another notebook (nil: a new one named `newNotebookTitle`), at its end.
    func sendPages(_ ids: [UUID], to target: UUID?) {
        let chosen = Set(ids)
        let moving = model.document.pages.filter { chosen.contains($0.id) }
        guard !moving.isEmpty else { return }
        guard moving.count < model.document.pages.count else {
            showToast("A notebook keeps at least one page. Add a page here first.", symbol: "exclamationmark.circle")
            return
        }
        var copies: [DomainPage] = []
        let existing = Set(target.flatMap { model.snapshot($0) }?.pages.map(\.id) ?? [])
        for page in moving {
            // A page that has been there before arrives as a fresh copy so the two never clash.
            var copy = existing.contains(page.id) ? page.duplicated() : page
            copy.name = page.name
            copy.sectionID = nil
            copies.append(copy)
        }
        let destination: UUID
        if let target {
            guard model.apply(copies.map { DomainCommand.addPage($0) }, in: target) else {
                showToast(model.status, symbol: "exclamationmark.circle"); return
            }
            destination = target
        } else {
            guard let made = model.newNotebook(titled: newNotebookTitle, pages: copies, paperFinish: model.document.paperFinish, grainPercent: model.document.grainPercent) else {
                showToast(model.status, symbol: "exclamationmark.circle"); return
            }
            destination = made
        }
        model.execute([.removePages(moving.map(\.id))])
        sortingSelection = []
        sortingPages = false
        Haptics.success()
        let arrived = copies.map(\.id)
        let created = target == nil
        showToast("Moved \(pageCountText(moving.count)) to \(model.title(destination))", symbol: "tray.and.arrow.up", undo: {
            if created { model.trashNotebook(destination) } else { model.apply([.removePages(arrived)], in: destination) }
            model.undo()
        })
    }

    var sendPagesSheet: some View {
        let count = sendingPages.count
        let finish: (UUID?) -> Void = { target in
            choosingNotebook = false
            choosingNotebookInOverview = false
            sendPages(sendingPages, to: target)
        }
        return NavigationStack {
            List {
                Section {
                    TextField("Name of the new notebook", text: $newNotebookTitle)
                    Button {
                        finish(nil)
                    } label: {
                        Label("New notebook with \(count == 1 ? "this page" : "these pages")", systemImage: "plus.rectangle.on.rectangle")
                    }
                } header: {
                    Text("A new notebook")
                }
                Section {
                    if sendChoices.isEmpty {
                        Text("No other notebooks yet").foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                    ForEach(sendChoices, id: \.id) { choice in
                        Button { finish(choice.id) } label: {
                            Label(choice.title, systemImage: choice.id == organiser.state.inboxID ? "tray" : "book.closed")
                                .frame(minHeight: 36)
                        }
                    }
                } header: {
                    Text("Your notebooks")
                } footer: {
                    Text("The pages go to the end of that notebook and leave this one. Undo in the message brings them back.")
                }
            }
            .scrollContentBackground(.hidden)
            .grimoireSheetSurface()
            .navigationTitle(count == 1 ? "Move the page to" : "Move \(count) pages to")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { choosingNotebook = false; choosingNotebookInOverview = false }
                }
            }
        }
        .tint(ReleaseAppearance.accent)
    }

    /// The bar under Page overview while choosing pages.
    var sortingBar: some View {
        let count = sortingSelection.count
        return HStack(spacing: 10) {
            Text(count == 0 ? "Tap pages to choose them" : "\(pageCountText(count)) chosen")
                .manuscriptText(.subheadline).fontWeight(.semibold)
                .foregroundStyle(count == 0 ? .secondary : .primary)
            Spacer(minLength: 8)
            Button { movePagesToStart(sortingSelection) } label: { Label("To the start", systemImage: "arrow.up.to.line") }
                .disabled(count == 0)
            Button { movePagesToEnd(sortingSelection) } label: { Label("To the end", systemImage: "arrow.down.to.line") }
                .disabled(count == 0)
            Button { askWhereToSend(sortingSelection, fromOverview: true) } label: {
                Label("To a notebook", systemImage: "tray.and.arrow.up")
            }
            .grimoirePrimaryButton()
            .disabled(count == 0)
        }
        .buttonStyle(.bordered)
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, ReleaseAppearance.Spacing.inset)
        .padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.panel)
    }
}
