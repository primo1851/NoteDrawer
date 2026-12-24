import Foundation

func templatePDFTest() {
    var source = DomainPage(); source.pdfBackground = Data("%PDF-1.4 fake".utf8)
    let other = UUID()
    source.tapAreas = [PageTapArea(x: 0, y: 0, width: 10, height: 10, action: .page(other)),
                       PageTapArea(x: 20, y: 0, width: 10, height: 10, action: .checkbox(done: true), label: "Water"),
                       PageTapArea(x: 40, y: 0, width: 10, height: 10, action: .web("https://example.com"))]
    let t = PageTemplate(name: "Day", collection: "Planning", from: source)
    precondition(t.valid && t.page.pdfBackground == source.pdfBackground)
    precondition(t.page.tapAreas!.map(\.action) == [.checkbox(done: false), .web("https://example.com")])
    let made = PageTemplate.fromPDFPage(name: "P1", collection: "Planning", pdfPage: Data("%PDF".utf8), width: 595, height: 842, printDPI: 300,
                                        tapAreas: [PageTapArea(x: 1, y: 1, width: 5, height: 5, action: .checkbox(done: false))])
    precondition(made.valid && made.page.layers.count == 1 && made.page.width == 595)
    let ctx = TemplateContext(date: Date(), dateText: "", timeText: "", weekdayText: "", pageNumber: 1, notebook: "N")
    let page = made.instantiate(context: ctx, values: [:])
    precondition(page.pdfBackground == made.page.pdfBackground && page.tapAreas?.count == 1)
    precondition(page.tapAreas![0].id != made.page.tapAreas![0].id, "each page gets its own area ids")
    // A page that no longer fits, or a wrong area, is not a template.
    var wrong = t; wrong.page.tapAreas![0].action = .web("javascript:alert(1)")
    precondition(!wrong.valid)

    // Replacing the template and updating its pages brings the new paper and only the new areas.
    var ticked = page; ticked.tapAreas![0].action = .checkbox(done: true)
    var redesigned = made; redesigned.page.pdfBackground = Data("%PDF-new".utf8)
    let added = PageTapArea(x: 200, y: 1, width: 5, height: 5, action: .web("https://example.com"))
    redesigned.page.tapAreas!.append(added)
    let updated = redesigned.updating(ticked, context: ctx)
    precondition(updated.pdfBackground == redesigned.page.pdfBackground)
    precondition(updated.tapAreas!.map(\.action) == [.checkbox(done: true), .web("https://example.com")], "the tick stays and the new area arrives")
    precondition(updated.tapAreas![1].id != added.id)
    precondition(redesigned.updating(updated, context: ctx) == updated, "updating twice changes nothing more")
    var cleared = updated; cleared.tapAreas = nil
    precondition(redesigned.updating(cleared, context: ctx).tapAreas == nil, "areas the person removed stay removed")
    // A template saved again from one of its pages carries that page's area ids; other pages do not get them twice.
    let resaved = PageTemplate(id: made.id, name: "P1", collection: "Planning", from: PageTemplate.restoringFields(in: ticked, from: made))
    let sibling = made.instantiate(context: ctx, values: [:])
    precondition(resaved.updating(sibling, context: ctx).tapAreas == sibling.tapAreas)
    print("PASS: templates keep PDF paper and tap areas, without page links or ticks")
}
