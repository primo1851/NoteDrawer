import Foundation

func tapAreaHitTest() {
    var doc = DomainDocument(); var a = DomainPage(); var b = DomainPage(); b.name = "March"
    let under = PageTapArea(x: 0, y: 0, width: 100, height: 100, action: .web("https://example.com/a"))
    let over = PageTapArea(x: 50, y: 50, width: 20, height: 20, action: .checkbox(done: false), label: "Call Sam")
    let gone = PageTapArea(x: 200, y: 200, width: 10, height: 10, action: .page(UUID()))
    let march = PageTapArea(x: 300, y: 0, width: 10, height: 10, action: .page(b.id))
    a.tapAreas = [under, over, gone, march]
    doc.pages = [a, b]
    precondition(TapAreas.hit(x: 10, y: 10, on: a, in: doc) == .web("https://example.com/a"))
    precondition(TapAreas.hit(x: 60, y: 60, on: a, in: doc) == .toggle(over.id), "topmost wins")
    precondition(TapAreas.hit(x: 205, y: 205, on: a, in: doc) == .missingPage)
    precondition(TapAreas.hit(x: 305, y: 5, on: a, in: doc) == .goTo(b.id))
    precondition(TapAreas.hit(x: 500, y: 500, on: a, in: doc) == nil)

    // A finger beside a small area still means it; one already on an area is never moved to another.
    precondition(TapAreas.hit(x: 195, y: 205, on: a, in: doc) == nil)
    precondition(TapAreas.area(x: 195, y: 205, in: a.tapAreas!, slop: 6) == gone)
    precondition(TapAreas.area(x: 193, y: 205, in: a.tapAreas!, slop: 6) == nil)
    precondition(TapAreas.area(x: 48, y: 60, in: a.tapAreas!, slop: 6) == under)
    let left = PageTapArea(x: 0, y: 0, width: 10, height: 10, action: .checkbox(done: false))
    let right = PageTapArea(x: 20, y: 0, width: 10, height: 10, action: .checkbox(done: false))
    precondition(TapAreas.area(x: 13, y: 5, in: [left, right], slop: 20) == left, "the nearest one")
    precondition(TapAreas.area(x: 17, y: 5, in: [left, right], slop: 20) == right)

    // What VoiceOver reads and what is asked before leaving the app.
    precondition(TapAreas.name(of: under, in: doc) == "Open example.com")
    precondition(TapAreas.name(of: over, in: doc) == "Checkbox: Call Sam, not done")
    precondition(TapAreas.name(of: PageTapArea(x: 0, y: 0, width: 1, height: 1, action: .checkbox(done: true)), in: doc) == "Checkbox, done")
    precondition(TapAreas.name(of: march, in: doc) == "Go to March")
    precondition(TapAreas.name(of: gone, in: doc) == "Linked page is gone")
    var labelled = march; labelled.label = "Spring"
    precondition(TapAreas.name(of: labelled, in: doc) == "Go to Spring")
    precondition(TapAreas.question(for: "https://www.example.com:8080/x?y") == "Open www.example.com in Safari?")
    precondition(TapAreas.question(for: "mailto:sam@example.com?subject=Hi") == "Write an email to sam@example.com?")

    let tick = TapAreas.tickPath(for: PageTapArea(x: 0, y: 0, width: 20, height: 10, action: .checkbox(done: true)))
    precondition(tick.count == 3 && tick.allSatisfy { (3...17).contains($0.x) && (1.499...8.501).contains($0.y) })
    precondition(abs(tick.map(\.y).max()! - tick.map(\.y).min()! - 7) < 1e-9, "70% of the shorter side")
    print("PASS: tap area hits, overlap and missing targets; tick geometry")
}
