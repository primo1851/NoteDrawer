import SwiftUI

/// Acting on a widget link, a Shortcut or Siri (E14).
extension DomainWorkspace {
    /// Takes the waiting route, if any; the first window to see it acts on it.
    func handlePendingRoute() {
        guard scenePhase != .background, let route = AppRouter.shared.pending else { return }
        // While a Lightbox sheet is up, iPadOS shows nothing else: the route waits until it is gone.
        if lightboxStage.clear(then: { handlePendingRoute() }) { return }
        AppRouter.shared.pending = nil
        switch route {
        case .openNotebook(let id):
            guard model.books.contains(id) else { routeFailed("That notebook is no longer in the Library."); return }
            closePanels()
            openFromLibrary(id)
        case .continueWriting:
            closePanels()
            let recent = (UserDefaults.standard.stringArray(forKey: "grimoire.gallery.recentIDs") ?? [])
                .compactMap(UUID.init(uuidString:))
                .first { model.books.contains($0) }
            if let recent, recent != model.document.id { openFromLibrary(recent) } else { library = false }
        case .newPage(let templateID, let notebook):
            let templates = templateLibrary.load() + StarterTemplates.all
            guard let template = templates.first(where: { $0.id == templateID }) else {
                routeFailed("That template is no longer available.")
                return
            }
            closePanels()
            if let notebook, notebook != model.document.id {
                guard model.books.contains(notebook) else { routeFailed("That notebook is no longer in the Library."); return }
                openFromLibrary(notebook)
                // Opening failed (too many tabs, for one); the alert already says why.
                guard model.document.id == notebook else { return }
            }
            library = false
            insertTemplatePage(template, values: [:])
            showToast("Added a page from “\(template.name)”", symbol: "doc.badge.plus")
        case .moonCalendar:
            closePanels()
            library = false
            showingCalendar = true
        case .page(let notebook, let pageID):
            guard model.books.contains(notebook) else { routeFailed("That notebook is no longer in the Library."); return }
            closePanels()
            library = false
            if !followPage(PageAddress(notebookID: notebook, pageID: pageID)) { statusAlert = true }
        case .capture:
            startCapture()
        case .now:
            closePanels()
            library = false
            showingNow = true
        case .book(let id, let loc, let annotation, let sha256):
            // By its id, or by its file's hash after the book was imported again (KAN-82).
            let library = BookLibrary(notebooks: model.root)
            guard let found = BookLocator.resolve(id: id, sha256: sha256, in: library) else {
                routeFailed("This link needs the original book. Restore it from your backup and open the link again.")
                return
            }
            let link = BookLocator.link(book: found, loc: loc, annotation: annotation)
            guard library.load(link.bookID) != nil else {
                routeFailed("This link needs the original book. Restore it from your backup and open the link again.")
                return
            }
            closePanels()
            openBookHit(readingNotebook(for: link.bookID), link)
        }
    }

    private func routeFailed(_ text: String) {
        model.status = text
        statusAlert = true
    }

    /// A grimoire:// link from a widget.
    func openRouteURL(_ url: URL) {
        guard let route = AppRoute(url: url) else { return }
        AppRouter.shared.pending = route
        handlePendingRoute()
    }
}
