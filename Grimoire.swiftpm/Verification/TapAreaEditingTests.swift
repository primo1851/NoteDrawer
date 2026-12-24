import Foundation

func tapAreaEditingTest() {
    func same(_ a: PageTapArea, _ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Bool {
        abs(a.x - x) < 1e-9 && abs(a.y - y) < 1e-9 && abs(a.width - w) < 1e-9 && abs(a.height - h) < 1e-9
    }
    let page = DomainPage()
    let w = page.width, h = page.height
    // Drawn in any direction, kept on the page.
    precondition(same(TapAreas.drawn(from: (100, 200), to: (40, 150), on: page), 40, 150, 60, 50))
    precondition(same(TapAreas.drawn(from: (20, 20), to: (-50, -50), on: page), 0, 0, 20, 20))
    precondition(same(TapAreas.drawn(from: (w - 30, h - 40), to: (w + 90, h + 90), on: page), w - 30, h - 40, 30, 40))
    // A small drag round a printed box grows to 12 points about its middle, still on the page.
    precondition(same(TapAreas.drawn(from: (100, 100), to: (108, 106), on: page), 98, 97, 12, 12))
    precondition(same(TapAreas.drawn(from: (0, 0), to: (4, 4), on: page), 0, 0, 12, 12))
    precondition(same(TapAreas.drawn(from: (w - 2, h - 2), to: (w, h), on: page), w - 12, h - 12, 12, 12))
    precondition(TapAreas.valid([TapAreas.drawn(from: (w + 50, h + 50), to: (w + 90, h + 90), on: page)], pageWidth: w, pageHeight: h))

    // Typed addresses: spaces around are dropped; one that goes nowhere or could run something is refused.
    precondition(TapAreas.typedWeb("  https://example.com/a b ".replacingOccurrences(of: "a b", with: "a")) == "https://example.com/a")
    precondition(TapAreas.typedWeb("mailto:sam@example.com") == "mailto:sam@example.com")
    for refused in ["", "example.com", "https://", "http:///x", "mailto:", "file:///etc/passwd", "javascript:alert(1)"] {
        precondition(TapAreas.typedWeb(refused) == nil, refused)
    }

    // Labels: trimmed, never empty, never past the limit.
    precondition(TapAreas.typedLabel("  Call Sam \n") == "Call Sam" && TapAreas.typedLabel("  ") == nil)
    precondition(TapAreas.typedLabel(String(repeating: "a", count: 300))?.count == TapAreas.maxLabel)
    print("PASS: drawn tap areas stay on the page; typed addresses and labels are checked")
}
