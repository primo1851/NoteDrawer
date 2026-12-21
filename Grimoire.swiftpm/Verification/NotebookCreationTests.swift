import Foundation

func notebookCreationTest() throws {
    let plain = NotebookCreation().document()
    try plain.validate()
    precondition(plain.defaultSetup == nil && plain.pages[0].layers.first?.kind == .vectorInk)
    precondition(plain.title == "Untitled notebook" && plain.space == nil)
    for size in NotebookPageFormat.Size.allCases {
        for landscape in [false, true] {
            let format = NotebookPageFormat(size: size, landscape: landscape)
            let pen = PenFeel.profile(.fountain, width: 2.6)
            let draft = NotebookCreation(name: " Journal ", space: .work, format: format,
                                         paper: PaperPreset(style: "Grid", spacing: 20), pen: pen)
            let original = draft.document(cover: Data([1, 2, 3]))
            let book = try JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(original))
            try book.validate()
            precondition(book.title == "Journal" && book.space == "Work" && book.coverImage == original.coverImage)
            let first = book.pages[0]
            let next = book.newPage(following: first, layers: []).page
            precondition(first.id == book.selectedPageID && first.layers[0].id != next.layers[0].id)
            for page in [first, next] {
                precondition(NotebookPageFormat.matching(page) == format)
                precondition(page.paperStyle == "Grid" && page.paperSpacing == 20)
                precondition(page.layers.count == 1 && page.layers[0].vectorBrushProfile == pen)
            }
        }
    }
    print("PASS notebook creation preserves format, pen, paper, collection and cover")
}
