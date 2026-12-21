import Foundation

/// KAN-77: one notebook saved in each format Grimoire has written, kept in
/// Verification/Fixtures/Notebooks. Each opens, shows its content, saves and reopens.
/// A change to the notebook format adds a fixture here; an unknown fixture fails the test.
func notebookFormatFixturesTest() {
    let fm = FileManager.default
    let fixtures = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Verification/Fixtures/Notebooks")
    struct Expected { let title: String; let pages: [String]; let selected: Int; let revision: Int }
    let expected: [String: Expected] = [
        "v1-notebook.json": Expected(title: "Fixture v1", pages: ["Leaf 1", "Leaf 2"], selected: 1, revision: 4),
        "v2-whole-revision.grimoire": Expected(title: "Fixture v2 whole", pages: ["Page 1", "Page 2"], selected: 1, revision: 3),
        "v2-incremental.grimoire": Expected(title: "Fixture v2 incremental", pages: ["Page 1", "Page 2", "Renamed"], selected: 2, revision: 1),
        "v2-dated-strokes.grimoire": Expected(title: "Fixture v2 dated strokes", pages: ["Dated", "Undated"], selected: 0, revision: 1),
    ]
    let found = Set((try? fm.contentsOfDirectory(atPath: fixtures.path)) ?? []).subtracting([".DS_Store"])
    precondition(found == Set(expected.keys), "notebook fixtures without expectations, or missing: \(found.symmetricDifference(expected.keys))")

    for (name, want) in expected.sorted(by: { $0.key < $1.key }) {
        let scratch = fm.temporaryDirectory.appendingPathComponent("fixture-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: scratch) }
        try! fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        var doc: DomainDocument
        let package: DomainPackage
        if name.hasSuffix(".grimoire") {
            let copy = scratch.appendingPathComponent(name)
            try! fm.copyItem(at: fixtures.appendingPathComponent(name), to: copy)
            package = DomainPackage(root: copy)
            doc = try! package.load()
        } else {
            let data = try! Data(contentsOf: fixtures.appendingPathComponent(name))
            doc = try! JSONDecoder().decode(LegacyNotebookPayload.self, from: data).migrate()
            package = DomainPackage(root: scratch.appendingPathComponent("migrated.grimoire"))
        }
        precondition(doc.title == want.title, "\(name): title")
        precondition(doc.pages.map(\.name) == want.pages, "\(name): pages")
        precondition(doc.selectedPageID == doc.pages[want.selected].id, "\(name): selected page")
        precondition(doc.revision == want.revision, "\(name): revision")
        precondition(doc.pages.allSatisfy { !$0.layers.isEmpty }, "\(name): layers")
        if name.hasPrefix("v1") {
            precondition(doc.pages[0].layers.map(\.name) == ["Paint", "Vector", "Handwriting", "Image"])
            precondition(doc.pages[0].layers[0].brushSize == 12 && doc.pages[1].layers[1].blendMode == "multiply")
            precondition(doc.pages[0].layers[2].payload == Data("handwriting".utf8))
        }
        if name == "v2-incremental.grimoire" {
            precondition(doc.coverImage == Data([0x89, 0x50, 0x4E, 0x47]) && doc.pages[1].tags == ["fixture"])
            precondition(try! package.summary().tags == ["fixture"])
        }
        if name == "v2-dated-strokes.grimoire" {
            let written = doc.pages.map { try! VectorInkArtwork.decode($0.layers[0].payload).strokes[0].written }
            precondition(written == [Date(timeIntervalSinceReferenceDate: 819_849_600), nil], "\(name): the day each stroke was written")
        }
        // Save a change in today's format and read it back.
        doc.title += " (opened)"
        doc.revision += 1
        try! package.save(doc)
        let reopened = try! DomainPackage(root: package.root).load()
        precondition(reopened == doc, "\(name): round trip")
    }
    print("PASS: notebook formats: v1 file, whole, incremental and dated v2 packages open, keep their content and save again")
}
