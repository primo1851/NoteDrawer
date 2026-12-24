import Foundation

func pdfRectConversionTest() {
    let crop = PDFRect(x: 0, y: 0, width: 600, height: 800)
    let link = PDFRect(x: 10, y: 700, width: 50, height: 20)   // near the top-left in PDF space
    func eq(_ a: (x: Double, y: Double, width: Double, height: Double), _ b: (Double, Double, Double, Double)) -> Bool {
        abs(a.x - b.0) < 1e-9 && abs(a.y - b.1) < 1e-9 && abs(a.width - b.2) < 1e-9 && abs(a.height - b.3) < 1e-9
    }
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 0), (10, 80, 50, 20)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 90), (700, 10, 20, 50)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 180), (540, 700, 50, 20)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 270), (80, 540, 20, 50)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: -270), (700, 10, 20, 50)))
    let offset = PDFRect(x: 100, y: 50, width: 600, height: 800)
    precondition(eq(PDFLinks.pageRect(PDFRect(x: 110, y: 750, width: 50, height: 20), cropBox: offset, rotation: 0), (10, 80, 50, 20)))

    let ids: [UUID?] = [UUID(), nil, UUID()]
    let found: [[PDFFoundLink]] = [[
        PDFFoundLink(rect: link, target: .page(2), name: "March"),
        PDFFoundLink(rect: link, target: .page(1), name: nil),                 // skipped page
        PDFFoundLink(rect: link, target: .url("javascript:x()"), name: nil),
        PDFFoundLink(rect: link, target: .url("https://example.com"), name: nil),
        PDFFoundLink(rect: link, target: .checkbox(on: true), name: "Call Sam"),
    ], [], Array(repeating: PDFFoundLink(rect: link, target: .checkbox(on: false), name: nil), count: 600)]
    let boxes = [crop, crop, crop], rots = [0, 0, 0]
    let notebook = PDFLinks.resolve(found, cropBoxes: boxes, rotations: rots, pageIDs: ids, forTemplate: false)
    precondition(notebook[0].map(\.action) == [.page(ids[2]!), .web("https://example.com"), .checkbox(done: true)])
    precondition(notebook[0][0].label == "March" && notebook[0][2].label == "Call Sam")
    precondition(notebook[2].count == 500, "capped per page")
    let template = PDFLinks.resolve(found, cropBoxes: boxes, rotations: rots, pageIDs: ids, forTemplate: true)
    precondition(template[0].map(\.action) == [.web("https://example.com"), .checkbox(done: false)])

    let longName = String(repeating: "a", count: 300)
    let labelled = PDFLinks.resolve([[
        PDFFoundLink(rect: link, target: .checkbox(on: false), name: "  \(longName)  "),
        PDFFoundLink(rect: link, target: .checkbox(on: false), name: "   "),
    ]], cropBoxes: [crop], rotations: [0], pageIDs: [UUID()], forTemplate: false)
    precondition(labelled[0][0].label?.count == 200 && labelled[0][1].label == nil)
    let bad = PDFLinks.resolve([[
        PDFFoundLink(rect: PDFRect(x: .nan, y: 10, width: 5, height: 5), target: .checkbox(on: false), name: nil),
        PDFFoundLink(rect: PDFRect(x: 10, y: 10, width: 0, height: 5), target: .checkbox(on: false), name: nil),
        PDFFoundLink(rect: PDFRect(x: 5000, y: 10, width: 5, height: 5), target: .checkbox(on: false), name: nil),
        PDFFoundLink(rect: link, target: .page(99), name: nil),
        PDFFoundLink(rect: link, target: .checkbox(on: false), name: nil),
    ]], cropBoxes: [crop], rotations: [0], pageIDs: [UUID()], forTemplate: false)
    precondition(bad[0].count == 1, "hostile rectangles and targets dropped")
    print("PASS: PDF link rectangles in every rotation, and links resolved for notebooks and templates")
}
