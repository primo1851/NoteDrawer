import Foundation

func tapAreaActionTest() {
    var page = DomainPage(); page.name = "Monday"
    let box = PageTapArea(x: 0, y: 0, width: 10, height: 10, action: .checkbox(done: false))
    page.tapAreas = [box, PageTapArea(x: 0, y: 20, width: 10, height: 10, action: .checkbox(done: true), label: "Water plants"),
                     PageTapArea(x: 0, y: 40, width: 10, height: 10, action: .web("https://example.com"), label: "Site")]
    let typed = DomainLayer(name: "Text", kind: .text, payload: Data("- [ ] Call Sam".utf8))
    page.layers.append(typed)
    var doc = DomainDocument(); doc.pages = [page]
    let items = ActionItems.items(in: doc)
    precondition(items.map(\.text) == ["Call Sam", "Checkbox on Monday", "Water plants"] && items.map(\.done) == [false, false, true])
    precondition(items[0].areaID == nil && items[0].id.hasSuffix("/\(typed.id.uuidString)/0"), "typed boxes keep the identity they had")
    precondition(items[1].areaID == box.id && items[1].id.hasSuffix("/area/\(box.id.uuidString)"))
    let ticked = ActionItems.toggling(items[1], in: doc)!
    precondition(ticked.tapAreas![0].action == .checkbox(done: true))
    var other = doc; other.pages = [ticked]
    precondition(ActionItems.toggling(items[1], in: other) == nil, "stale item does nothing")
    other.pages[0].tapAreas!.removeFirst()
    precondition(ActionItems.toggling(items[1], in: other) == nil, "deleted area does nothing")
    precondition(ActionItems.toggling(items[0], in: doc) != nil, "typed boxes still tick")
    precondition(page.togglingArea(box.id)?.tapAreas![0].action == .checkbox(done: true))
    precondition(page.togglingArea(UUID()) == nil && page.togglingArea(page.tapAreas![2].id) == nil)
    // An index page only repeats what other pages hold.
    var index = page; index.id = UUID(); index.indexQuery = PageIndexQuery(title: "Index")
    doc.pages = [index]
    precondition(ActionItems.items(in: doc).isEmpty)
    print("PASS: checkbox areas listed and ticked in Actions")
}
