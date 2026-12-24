import SwiftUI

// The Page card (E7): a panel on the right for the page being worked on. Docked beside the page when
// there is room, floating over it otherwise.
extension DomainWorkspace {
    static let pageCardWidth: CGFloat = 300

    /// Docked when the window is wide enough to keep a usable page beside it and the layers are not docked.
    func pageCardDocked(width: CGFloat, layersDocked: Bool) -> Bool {
        pageCardOpen && !focus && !layersDocked && width >= 900
    }

    var pageCardTemplate: PageCardTemplate? {
        guard let id = page.templateID,
              let template = pageCardTemplates.first(where: { $0.id == id }) ?? StarterTemplates.all.first(where: { $0.id == id })
        else { return nil }
        return PageCardTemplate(name: template.name, collection: template.collection,
                                fields: template.fields,
                                choices: Dictionary(keepingFirst: template.fields.compactMap { field -> (String, [String])? in
                                    let type = template.field(field)
                                    return type.kind == .choice ? (field, type.offered(tables: Correspondences.current)) : nil
                                }),
                                longFields: Set(template.fields.filter { template.field($0).kind == .longText }),
                                pagesMade: pagesMade(from: template))
    }

    var pageCardBacklinks: [KnowledgePage] {
        let address = PageAddress(notebookID: model.document.id, pageID: page.id)
        let pages = KnowledgeGraph([model.document]).pages + pageCardOtherPages.filter { $0.address.notebookID != model.document.id }
        return KnowledgeGraph(pages: pages).backlinks(address)
    }

    var pageCard: some View {
        let number = (model.document.pages.firstIndex(where: { $0.id == page.id }) ?? 0) + 1
        return PageCardView(
            page: page,
            notebookID: model.document.id,
            pageNumber: number,
            pageCount: model.document.pages.count,
            template: pageCardTemplate,
            backlinks: pageCardBacklinks,
            backlinksLoading: pageCardLoading,
            indexCount: page.indexQuery.map { PageIndex.rows(model.document, $0, excluding: page.id).count },
            bookTitle: model.document.bookID == nil ? nil : (page.properties?["Book"] ?? model.document.title),
            bookOpen: readingBookID != nil,
            edit: { id, change in editPage(id, change) },
            updateFromTemplate: {
                guard let id = page.templateID,
                      let template = pageCardTemplates.first(where: { $0.id == id }) ?? StarterTemplates.all.first(where: { $0.id == id })
                else { return }
                updatePages(from: template)
                showToast("Pages updated from the template", symbol: "arrow.triangle.2.circlepath")
            },
            saveAsTemplate: { savingTemplatePage = page },
            editTapAreas: { editingTapAreas = page },
            editIndex: { editingIndex = IndexEdit(pageID: page.id) },
            openPage: { address in _ = followPage(address) },
            openConnections: { connectionsCategory = "Links"; connected = true },
            toggleBook: { toggleBook() },
            close: { pageCardOpen = false },
            handwrittenThemes: pageCardHandwritten,
            openTheme: { theme in themesFocus = theme; showingThemes = true })
        .id(model.document.id)
        .onAppear { reloadPageCard() }
        .task(id: page.id) { await loadHandwrittenThemes() }
        .onChange(of: savingTemplatePage == nil) { _, closed in if closed { pageCardTemplates = templateLibrary.load() } }
    }

    /// The card floating over the page when it is not docked.
    func floatingPageCard(in size: CGSize) -> some View {
        AnyView(pageCard)
            .frame(width: min(Self.pageCardWidth, max(1, size.width - 24)), height: min(560, max(1, size.height - 24)))
            .modifier(WorkspacePanelStyle(radius: ReleaseAppearance.Radius.sheet))
            .padding(ReleaseAppearance.Spacing.panel)
    }

    /// Applies a change to one page of the open notebook as one undo step, and only if it changed anything.
    func editPage(_ id: UUID, _ change: (inout DomainPage) -> Void) {
        guard let current = model.document.pages.first(where: { $0.id == id }) else { return }
        var updated = current
        change(&updated)
        guard updated != current else { return }
        model.execute([.replacePage(updated)])
    }

    /// Reads saved templates, and other notebooks' pages for backlinks off the main thread.
    /// The #themes written on the current page, while its recognized handwriting is up to date.
    func loadHandwrittenThemes() async {
        let current = page, store = model.package(model.document.id).recognitionStore, root = model.root
        let found = await Task.detached(priority: .utility) { () -> [String] in
            guard let fingerprint = current.handwritingFingerprint, let record = store.load(current.id, fingerprint: fingerprint) else { return [] }
            return ThemeStore(notebooks: root).load().resolved(Themes.hashtags(in: record.text))
        }.value
        guard !Task.isCancelled, current.id == page.id else { return }
        pageCardHandwritten = found
    }

    func reloadPageCard() {
        pageCardTemplates = templateLibrary.load()
        let ids = model.books.filter { $0 != model.document.id }
        let open = ids.compactMap { model.openDocument($0) }.flatMap { KnowledgeGraph([$0]).pages }
        let closed = ids.filter { model.openDocument($0) == nil }.map { model.package($0) }
        pageCardOtherPages = open
        pageCardLoading = !closed.isEmpty
        guard !closed.isEmpty else { return }
        Task {
            let read = await Task.detached(priority: .utility) { () -> [KnowledgePage] in
                closed.flatMap { (try? $0.knowledgePages()) ?? [] }
            }.value
            pageCardOtherPages = open + read
            pageCardLoading = false
        }
    }
}
