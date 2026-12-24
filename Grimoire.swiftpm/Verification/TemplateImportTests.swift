import Foundation

func templateImportTest() throws {
    // How many fit: 100 at a time, never past the library's 200.
    precondition(TemplateImport.room(existing: 0) == 100 && TemplateImport.room(existing: 100) == 100)
    precondition(TemplateImport.room(existing: 160) == 40 && TemplateImport.room(existing: 200) == 0 && TemplateImport.room(existing: 250) == 0)

    // Names: the page number always shows, within a template's 80 characters.
    precondition(TemplateImport.title(" Planner ", page: 3) == "Planner – page 3")
    let long = TemplateImport.title(String(repeating: "x", count: 120), page: 100)
    precondition(long.count == 80 && long.hasSuffix(" – page 100"))
    precondition(TemplateImport.collection("  Planners ") == "Planners" && TemplateImport.collection("  ") == nil)
    precondition(TemplateImport.collection(String(repeating: "x", count: 60))?.count == 40)

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let library = TemplateLibrary(folder: folder)
    func made(_ n: Int) -> PageTemplate {
        PageTemplate.fromPDFPage(name: TemplateImport.title("Planner", page: n), collection: "Planners",
                                 pdfPage: Data([UInt8(n % 250)]), width: 612, height: 792, printDPI: 300, tapAreas: [])
    }
    try library.save((1...100).map(made))
    precondition(library.load().count == 100 && library.load().allSatisfy { $0.collection == "Planners" })

    // All of them or none: one that cannot be saved, or one too many, leaves the library as it was.
    var nameless = made(1); nameless.name = " "
    precondition((try? library.save([made(101), nameless])) == nil && library.load().count == 100)
    precondition((try? library.save((1...101).map(made))) == nil && library.load().count == 100)
    // Saving one that is already there replaces it and takes no room.
    var renamed = library.load()[0]; renamed.name = "Cover"
    try library.save((1...100).map(made) + [renamed])
    precondition(library.load().count == 200 && library.load().contains { $0.name == "Cover" })
    print("PASS: PDF pages added as templates together, within the library's room")
}
