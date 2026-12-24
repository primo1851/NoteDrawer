import Foundation

func tapAreaModelTest() {
    let w = 595.0, h = 842.0
    let ok = PageTapArea(x: 10, y: 10, width: 40, height: 20, action: .web("https://example.com"), label: "Site")
    precondition(TapAreas.valid([ok], pageWidth: w, pageHeight: h))
    precondition(TapAreas.valid(nil, pageWidth: w, pageHeight: h))
    for bad in [PageTapArea(x: .nan, y: 0, width: 1, height: 1, action: .checkbox(done: false)),
                PageTapArea(x: 0, y: 0, width: 0, height: 5, action: .checkbox(done: false)),
                PageTapArea(x: 700, y: 900, width: 5, height: 5, action: .checkbox(done: false)),
                PageTapArea(x: 0, y: 0, width: 5, height: 5, action: .web("javascript:alert(1)")),
                PageTapArea(x: 0, y: 0, width: 5, height: 5, action: .checkbox(done: false), label: String(repeating: "a", count: 201))] {
        precondition(!TapAreas.valid([bad], pageWidth: w, pageHeight: h))
    }
    precondition(TapAreas.valid([PageTapArea(x: -5, y: -5, width: 10, height: 10, action: .checkbox(done: true))], pageWidth: w, pageHeight: h), "partly on the page is fine")
    precondition(!TapAreas.valid(Array(repeating: ok, count: 501), pageWidth: w, pageHeight: h))
    precondition(TapAreas.allowedWeb("mailto:a@b.c") && !TapAreas.allowedWeb("file:///etc") && !TapAreas.allowedWeb("https://" + String(repeating: "x", count: 2000)))
    // In a document: validation, round trip, duplicate, missing target.
    var doc = DomainDocument(); var a = DomainPage(); let b = DomainPage()
    a.tapAreas = [PageTapArea(x: 1, y: 1, width: 9, height: 9, action: .page(b.id))]
    doc.pages = [a, b]; try! doc.validate()
    let decoded = try! JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(doc))
    precondition(decoded == doc)
    precondition(a.duplicated().tapAreas == a.tapAreas, "a copy keeps its areas and targets")
    precondition(!a.missingTarget(a.tapAreas![0], in: doc))
    doc.pages = [a]; precondition(a.missingTarget(a.tapAreas![0], in: doc), "deleted target reads as gone")
    a.tapAreas![0].x = .infinity; doc.pages = [a]
    do { try doc.validate(); preconditionFailure("non-finite area accepted") } catch {}
    // Making the page smaller leaves out the areas that fall off it, so the notebook still saves.
    var large = DomainPage(); NotebookPageFormat(size: .a4).apply(to: &large)
    large.tapAreas = [PageTapArea(x: 10, y: 10, width: 20, height: 20, action: .checkbox(done: true)),
                      PageTapArea(x: 500, y: 800, width: 20, height: 20, action: .checkbox(done: false))]
    let kept = large.tapAreas![0]
    NotebookPageFormat(size: .a5).apply(to: &large)
    precondition(large.tapAreas == [kept])
    large.tapAreas = [PageTapArea(x: 410, y: 500, width: 5, height: 5, action: .checkbox(done: false))]
    NotebookPageFormat(size: .a5, landscape: true).apply(to: &large)
    precondition(large.tapAreas == nil, "nil when none are left")
    // Ticking a box is not new handwriting to read.
    var plain = DomainPage(); let before = try! plain.recognitionBytes()
    plain.tapAreas = [ok]
    precondition(try! plain.recognitionBytes() == before)
    print("PASS: tap areas validate, round-trip, duplicate and report missing targets")
}
