import Foundation

/// Prepare the first revision before opening a new tab. Use the same page format and
/// writing setup as Add page, so opening a backup also restores the selected defaults.
struct NotebookCreation {
    var name = ""
    var space: LibrarySpace?
    var format = NotebookPageFormat()
    var paper = PaperPreset(style: "Blank", spacing: nil)
    var pen: VectorBrushProfile?

    var title: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled notebook" : String(trimmed.prefix(200))
    }

    func document(cover: Data? = nil, created: Date = Date()) -> DomainDocument {
        var book = DomainDocument()
        book.title = title
        book.coverImage = cover
        book.space = space?.rawValue
        book.newPageFormat = format
        var first = DomainPage()
        first.created = created
        format.apply(to: &first)
        paper.applying(nil, to: &first)
        var layer = DomainLayer.vectorInk()
        if let pen {
            layer.vectorBrushProfile = pen
            layer.brushSize = pen.size
            let setup = ManuscriptSetup(name: pen.name, page: first, pen: layer, color: nil)
            book.setups = [setup]
            book.defaultSetupID = setup.id
            first.layers = []
            setup.apply(to: &first)
        } else {
            first.layers = [layer]
        }
        book.pages = [first]
        book.selectedPageID = first.id
        return book
    }
}
