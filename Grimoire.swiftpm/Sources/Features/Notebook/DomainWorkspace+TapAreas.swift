import SwiftUI

// Tap areas (KAN-163): what a tap does, the question before a website, and the editor.
extension DomainWorkspace {
    var workspaceTapAreaSheets: some View {
        AnyView(workspaceManuscriptSheets)
            .fullScreenCover(item: $editingTapAreas) { source in
                TapAreaEditor(page: source, pages: model.document.pages) { areas in
                    editPage(source.id) { $0.tapAreas = areas }
                }
            }
            .alert(TapAreas.question(for: openingWeb ?? ""),
                   isPresented: Binding(get: { openingWeb != nil }, set: { if !$0 { openingWeb = nil } }),
                   presenting: openingWeb) { address in
                Button("Open") {
                    openingWeb = nil
                    if TapAreas.allowedWeb(address), let url = URL(string: address) { UIApplication.shared.open(url) }
                }
                Button("Cancel", role: .cancel) { openingWeb = nil }
            } message: { address in
                Text(address.count > 200 ? String(address.prefix(200)) + "…" : address)
            }
    }

    /// Follows or ticks an area of a page. Going to a page keeps the way back to this one.
    func handleTapArea(_ area: PageTapArea, on id: UUID) {
        guard let source = model.document.pages.first(where: { $0.id == id }) else { return }
        switch TapAreas.result(of: area, in: model.document) {
        case .goTo(let target):
            guard target != page.id else { return }
            Haptics.tap()
            _ = followPage(PageAddress(notebookID: model.document.id, pageID: target))
        case .toggle(let box):
            guard let ticked = source.togglingArea(box) else { return }
            model.execute([.replacePage(ticked)])
            Haptics.selection()
        case .web(let address):
            openingWeb = address
        case .missingPage:
            showToast("Linked page is gone", symbol: "exclamationmark.triangle")
        }
    }
}
