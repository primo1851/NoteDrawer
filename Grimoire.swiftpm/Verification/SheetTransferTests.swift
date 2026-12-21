import Foundation

/// Moving a loose sheet into a notebook: the page arrives whole, is checked on disk before the
/// sheet goes, and desks and links follow it.
func sheetTransferTest() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("sheets-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    func package(_ id: UUID) -> DomainPackage { DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire")) }

    var sheet = NotebookCreation(name: "Rosemary").document()
    sheet.paperFinish = "Laid"
    let old = PageAddress(notebookID: sheet.id, pageID: sheet.pages[0].id)
    sheet.pages[0].links = [old]
    sheet.pages[0].sectionID = nil
    let journal = NotebookCreation(name: "Journal").document()
    precondition(SheetTransfer.isLoose(pages: 1, bookID: nil))
    precondition(!SheetTransfer.isLoose(pages: 2, bookID: nil) && !SheetTransfer.isLoose(pages: 1, bookID: UUID()))

    // The page keeps its ID, takes the sheet's name and finish, and its links to itself follow.
    guard let page = SheetTransfer.arriving(old, from: sheet, in: journal) else { preconditionFailure("no page") }
    let new = PageAddress(notebookID: journal.id, pageID: page.id)
    precondition(page.id == old.pageID && page.name == "Rosemary" && page.paperFinish == "Laid" && page.links == [new])
    precondition(page.layers == sheet.pages[0].layers)
    precondition(SheetTransfer.arriving(PageAddress(notebookID: sheet.id, pageID: UUID()), from: sheet, in: journal) == nil)
    var named = sheet
    named.pages[0].name = "Harvest"
    precondition(SheetTransfer.arriving(old, from: named, in: journal)?.name == "Harvest")

    // Nothing counts as moved until the page can be read back from the destination.
    try package(sheet.id).save(sheet)
    try package(journal.id).save(journal)
    let before = try package(journal.id).load()
    precondition(!SheetTransfer.arrived(page, in: before))
    var history = try DomainHistory(document: journal)
    try history.execute([.addPage(page)])
    try package(journal.id).save(history.document)
    PackageCache.shared.forget(package(journal.id).root)
    let saved = try package(journal.id).load()
    precondition(SheetTransfer.arrived(page, in: saved) && saved.pages.last?.id == old.pageID)
    var cut = saved
    cut.pages[1].layers = []
    precondition(!SheetTransfer.arrived(page, in: cut), "a page without its ink has not arrived")

    // A page that is already there arrives as a separate copy instead of clashing.
    guard let again = SheetTransfer.arriving(old, from: sheet, in: saved) else { preconditionFailure("no page") }
    precondition(again.id != old.pageID && again.name == "Rosemary" && again.layers.count == page.layers.count)
    precondition(Set(again.layers.map(\.id)).isDisjoint(with: page.layers.map(\.id)))

    // Links from other notebooks follow; notebooks without one are left alone.
    var notes = NotebookCreation(name: "Notes").document()
    let object = NotebookObjectLink(page: old, objectID: page.layers[0].id, title: "Sketch")
    notes.pages[0].links = [old, new, old]
    notes.pages[0].objectLinks = [object]
    notes.pages.append(DomainPage(name: "Other"))
    let relinked = SheetTransfer.relinked(notes, from: old, to: new)
    precondition(relinked.map(\.id) == [notes.pages[0].id])
    precondition(relinked[0].links == [new] && relinked[0].objectLinks?.map(\.page) == [new])
    precondition(relinked[0].objectLinks?.first?.objectID == object.objectID && relinked[0].layers == notes.pages[0].layers)
    precondition(SheetTransfer.relinked(journal, from: old, to: new).isEmpty)

    // Undo: links in the notebook the page moved to lead back as well, and the page can leave
    // only while nothing has been added to it.
    var linking = saved
    linking.pages[0].links = [new]
    let back = SheetTransfer.relinked(linking, from: new, to: old)
    precondition(Set(back.map(\.id)) == [linking.pages[0].id, page.id] && back.allSatisfy { $0.links == [old] })
    precondition(SheetTransfer.canReturn(page, from: new, to: old, in: linking))
    linking.pages = linking.pages.map { held in back.first { $0.id == held.id } ?? held }
    precondition(SheetTransfer.canReturn(page, from: new, to: old, in: linking), "its own link leading back is not a change")
    linking.pages[1].layers.append(DomainPage(name: "Added").layers[0])
    precondition(!SheetTransfer.canReturn(page, from: new, to: old, in: linking), "undo would lose what was added")
    precondition(!SheetTransfer.canReturn(page, from: new, to: old, in: before), "the page is not there")

    // Every desk follows, in place, and none shows the page twice.
    var desks = PersonalDesks()
    desks.current.pin(PageAddress(notebookID: UUID(), pageID: UUID()))
    desks.current.pin(old)
    desks.current.move(old, by: CGSize(width: 0.1, height: 0.1))
    let place = desks.current.items[1].center
    desks.add("Research", infinite: true)
    desks.current.pin(new)
    desks.current.pin(old)
    desks.relocate(old, to: new)
    precondition(desks.desks[0].items.map(\.id).last == new && desks.desks[0].items[1].center == place)
    precondition(desks.desks[1].items.map(\.id) == [new])
    let kept = try PersonalDesks.read(JSONEncoder().encode(desks))
    precondition(kept == desks)

    // The sheet itself is still whole, so it can go to Recently Deleted and come back.
    let source = try package(sheet.id).load()
    precondition(source.pages[0].layers == sheet.pages[0].layers)
    try NotebookTrash(notebooks: root).moveToTrash(sheet.id)
    try NotebookTrash(notebooks: root).restore(sheet.id)
    PackageCache.shared.forget(package(sheet.id).root)
    let restored = try package(sheet.id).load()
    precondition(restored.id == sheet.id && restored.pages == source.pages)

    // A duplicate is a separate sheet with the same ink.
    let copy = sheet.independentCopy(title: NotebookNaming.copyTitle(sheet.title, existing: [sheet.title]))
    precondition(copy.id != sheet.id && copy.title == "Rosemary copy" && copy.pages[0].layers == sheet.pages[0].layers)
    precondition(copy.pages[0].links == [PageAddress(notebookID: copy.id, pageID: old.pageID)])
    print("PASS: a loose sheet moves only after its page is saved, and desks and links follow it")
}
