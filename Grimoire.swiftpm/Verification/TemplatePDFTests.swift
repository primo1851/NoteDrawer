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
    print("PASS: templates keep PDF paper and tap areas, without page links or ticks")
}
