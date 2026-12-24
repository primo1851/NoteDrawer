import Foundation

func showThroughTest() {
    func page(_ name: String, ink: Bool = true) -> DomainPage {
        var page = DomainPage(); page.name = name
        if ink { page.layers[0].payload = Data([1]) }
        return page
    }
    var book = DomainDocument()
    book.pages = ["1", "2", "3", "4", "5"].map { page($0) }
    let ids = book.pages.map(\.id)

    // Off until chosen, and a notebook from before is saved back without the setting.
    precondition(ids.allSatisfy { book.otherSide(of: $0) == nil } && book.otherSides.isEmpty)
    precondition(!String(decoding: try! JSONEncoder().encode(book), as: UTF8.self).contains("showsThrough"))

    // Pages 1 and 2 are one leaf, then 3 and 4. The last page has nothing behind it yet.
    book.showsThrough = true
    precondition(ids.map { book.otherSide(of: $0)?.name } == ["2", "1", "4", "3", nil])
    precondition(book.otherSides.count == 4 && book.otherSides[ids[0]]?.name == "2" && book.otherSide(of: UUID()) == nil)
    precondition(try! JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(book)).showsThrough == true)

    // Nothing shows from an empty back, an endless page or a sheet of another size. A drawing
    // inside a group counts.
    var changed = book
    changed.pages[1] = page("2", ink: false)
    precondition(changed.otherSide(of: ids[0]) == nil && changed.otherSide(of: changed.pages[1].id)?.name == "1")
    var group = DomainLayer(name: "Group", kind: .group); group.children = [page("x").layers[0]]
    changed.pages[1].layers = [group]
    precondition(changed.otherSide(of: ids[0]) != nil)
    changed = book; changed.pages[2].kind = .infinite
    precondition(changed.otherSide(of: ids[2]) == nil && changed.otherSide(of: ids[3]) == nil)
    changed = book; changed.pages[0].width += 40
    precondition(changed.otherSide(of: ids[0]) == nil && changed.otherSide(of: ids[1]) == nil)

    // Thick paper shows less. Even the blackest ink behind the thinnest paper is far fainter than
    // the palest ink in front of it.
    let strengths = [PaperFinish.kraft, .cotton, .smooth, .parchment, .laid].map(ShowThrough.strength)
    precondition(strengths == strengths.sorted() && Set(strengths).count == 5 && strengths.last! <= 0.12)
    func light(_ c: [Double]) -> Double {
        zip([0.2126, 0.7152, 0.0722], c).reduce(0) { $0 + $1.0 * ($1.1 <= 0.04045 ? $1.1 / 12.92 : pow(($1.1 + 0.055) / 1.055, 2.4)) }
    }
    for paper in PaperFinish.allCases {
        let tint = [paper.tint.red, paper.tint.green, paper.tint.blue], open = light(tint) + 0.05
        let ghost = open / (light(PageAge.blend(tint, [0, 0, 0], ShowThrough.strength(on: paper))) + 0.05)
        let fresh = open / (light(InkLook.freshIronGall) + 0.05)
        precondition(ghost < 1.4 && ghost > 1.05 && fresh > ghost * 2, "\(paper) \(ghost) \(fresh)")
    }
    precondition(InkLook.plain.isPlain && !InkLook().isPlain && InkLook.plain.aged(50).on(.kraft).isPlain)
    print("PASS: the back of each leaf shows through when chosen, always fainter than the writing")
}
