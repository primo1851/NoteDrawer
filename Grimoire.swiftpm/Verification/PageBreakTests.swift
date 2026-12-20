import Foundation

/// KAN-21: a stroke across a page break lands on both pages, continuous and untapered.
func pageBreakTest() {
    func stroke(_ points: [(Double, Double)]) -> VectorInkStroke {
        VectorInkStroke(samples: points.enumerated().map { i, p in
            VectorInkSample(x: p.0, y: p.1, radius: 1.5, pressure: 0.6, time: Double(i) * 0.01)
        }, rgba: [0, 0, 0, 1])
    }
    // Straight down from 980 to 1060 on a 1000-point page with a 30-point gap.
    let down = stroke(stride(from: 980.0, through: 1060, by: 4).map { (100, $0) })
    guard let split = PageBreak.split(down, height: 1000, gap: 30) else { preconditionFailure("must split") }
    precondition(split.here.count == 1 && split.next.count == 1, "one piece on each page")
    let first = split.here[0], second = split.next[0]
    precondition(first.id == down.id && second.id != down.id, "the part on this page keeps the stroke's id")
    precondition(first.samples.last!.y == 1000, "this page's part reaches the foot exactly")
    precondition(second.samples.first!.y == 0, "the next page's part starts at its top exactly")
    precondition(abs(second.samples.last!.y - 30) < 1e-9, "the next page's part is moved past the gap")
    // Neither cut end is thinned: the width carries on.
    precondition(first.samples.last!.radius == 1.5 && second.samples.first!.radius == 1.5)
    precondition(first.samples.allSatisfy { $0.y <= 1000 } && second.samples.allSatisfy { $0.y >= 0 })
    // Time runs on: the second part starts later than the first ends.
    precondition(second.samples.first!.time > first.samples.last!.time)

    // Only overshooting into the gap is not a page break: nothing changes.
    precondition(PageBreak.split(stroke([(10, 990), (10, 1010), (10, 1020)]), height: 1000, gap: 30) == nil)
    precondition(PageBreak.split(stroke([(10, 10), (10, 500)]), height: 1000, gap: 30) == nil)

    // A narrower next page drawn at the same width: the next part is scaled to its points.
    let scaled = PageBreak.split(stroke([(200, 990), (200, 1050)]), height: 1000, gap: 30, scale: 0.5)!
    precondition(abs(scaled.next[0].samples.last!.y - 10) < 1e-9 && scaled.next[0].samples.last!.x == 100)
    precondition(scaled.next[0].samples.last!.radius == 0.75)

    // Down, back up and down again: each visit is its own piece, on the right page.
    let zigzag = PageBreak.split(stroke([(0, 990), (0, 1040), (0, 990), (0, 1040)]), height: 1000, gap: 30)!
    precondition(zigzag.here.count == 2 && zigzag.next.count == 2, "\(zigzag.here.count) here, \(zigzag.next.count) next")
    precondition(Set((zigzag.here + zigzag.next).map(\.id)).count == 4, "every piece has its own id")
    precondition((zigzag.here + zigzag.next).allSatisfy(\.valid))
    // The next page takes the strokes on its top pen layer, or on a new one when it has none.
    var page = DomainPage()
    page.layers = [.vectorInk()]
    let landed = PageBreak.receive(split.next, on: page)
    precondition(landed.layers.count == 1)
    precondition((try? VectorInkArtwork.decode(landed.layers[0].payload))?.strokes == split.next)
    // Received twice (a retried save), a stroke is kept once.
    let twice = PageBreak.receive(split.next, on: landed)
    precondition((try? VectorInkArtwork.decode(twice.layers[0].payload))?.strokes.count == 1)
    var moved = DomainPage()
    var shifted = DomainLayer.vectorInk(); shifted.transform = LayerTransform(x: 40, y: 0, scale: 1, rotation: 0)
    moved.layers = [shifted]
    let added = PageBreak.receive(split.next, on: moved)
    precondition(added.layers.count == 2 && added.layers[0].payload == nil, "a moved layer is left alone")
    var bare = DomainPage(); bare.layers = []
    precondition(PageBreak.receive(split.next, on: bare).layers.count == 1)
    print("PASS: strokes across a page break land on both pages, cut exactly at the edges")
}
