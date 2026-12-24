import Foundation

func inkEdgeTest() {
    let soft: [PaperFinish] = [.cotton, .laid, .kraft], crisp: [PaperFinish] = [.smooth, .parchment]
    let samples = (0...60).map { i in
        VectorInkSample(x: 20 + Double(i) * 2, y: 40 + 6 * sin(Double(i) / 5), radius: 0.35 + 0.2 * sin(Double(i) / 9), time: Double(i) / 120)
    }
    let round = VectorInkStroke(samples: samples, rgba: [0.1, 0.1, 0.1, 1])
    var broad = VectorInkStroke(samples: samples, rgba: round.rgba); broad.brushProfile = PenFeel.profile(.parallel, width: 6)
    broad.samples = samples.map { var s = $0; s.radius = 3; return s }

    // Crisp papers add nothing. Soft ones reach a little past the line, everywhere, and unevenly.
    for paper in crisp { precondition(round.crept(samples, on: paper) == nil && paper.creepStrength == 0) }
    for paper in soft {
        let rim = round.crept(samples, on: paper)!
        let reach = zip(rim.points, samples).map { $0.radius - $1.radius }
        precondition(reach.allSatisfy { $0 > paper.creep * 0.49 && $0 < paper.creep * 1.51 } && Set(reach.map { Int($0 * 1000) }).count > 10)
        precondition(zip(rim.points, samples).allSatisfy { $0.x == $1.x && $0.y == $1.y && $0.pressure == $1.pressure })
        precondition(paper.creep < 0.5 && paper.creepStrength < 0.35, "slightly soft, never a smudge")
        // The thin side of a broad nib creeps as far as the other, give or take the fibers.
        let nib = broad.brushProfile!.nib!, wide = broad.crept(broad.samples, on: paper)!
        let thin = wide.points.map { $0.radius * wide.stroke.brushProfile!.nib!.thickness - 3 * nib.thickness }
        precondition(thin.allSatisfy { $0 > paper.creep * 0.4 && $0 < paper.creep * 1.6 })
        precondition(wide.stroke.brushProfile!.nib!.valid)
    }
    // Fibers belong to the paper: the same spot always draws the same, and bad numbers are harmless.
    precondition(PaperFinish.draw(x: 12.3, y: 45.6) == PaperFinish.draw(x: 12.3, y: 45.6))
    let draws = (0..<4000).map { PaperFinish.draw(x: Double($0 % 80) * 1.3, y: Double($0 / 80) * 1.3) }
    precondition(draws.allSatisfy { (0.5...1.5).contains($0) } && abs(draws.reduce(0, +) / 4000 - 1) < 0.03)
    precondition([PaperFinish.draw(x: .nan, y: 0), PaperFinish.draw(x: .infinity, y: 0), PaperFinish.draw(x: 1e300, y: 1)] == [1, 1, 1])

    // Graphite, highlighters, imported tips and a drying nib keep their own edge.
    var pencil = round; pencil.brushProfile = PenFeel.profile(.pencil, width: 2)
    var marker = round; marker.brushProfile = Highlighter.layer().vectorBrushProfile
    var dry = broad; dry.brushProfile?.nib?.streaks = true
    precondition([pencil, marker, dry].allSatisfy { $0.crept(samples, on: .kraft) == nil })
    precondition(round.crept([], on: .cotton) == nil)

    // The line over its rim is exactly as strong as it would be alone, at every strength.
    for paper in soft {
        for ink in [0.05, 0.4, 0.8, 1] {
            for density in [0.5, 0.7, 1] {
                let base = ink * density
                let o = VectorInkStroke.creepOpacities(base: base, ink: ink, paper: paper)
                precondition(o.rim > 0 && o.rim < 0.35 && o.line >= 0 && o.line <= 1)
                precondition(abs(1 - (1 - o.rim) * (1 - o.line) - base) < 1e-9)
            }
        }
    }

    // Exports follow the page's paper, a scanned sheet or book page stays crisp, and plain ink too.
    var page = DomainPage()
    var layer = DomainLayer.vectorInk()
    layer.payload = try! JSONEncoder().encode(VectorInkArtwork(strokes: [round, broad]))
    page.layers = [layer]
    func paths(_ page: DomainPage, _ look: InkLook = InkLook()) -> Int {
        String(decoding: try! VectorInkSVG.data(page, look: look), as: UTF8.self).components(separatedBy: "<path").count - 1
    }
    precondition(paths(page) == 2)
    for paper in PaperFinish.allCases {
        page.paperFinish = paper.rawValue
        precondition(paths(page) == (soft.contains(paper) ? 4 : 2) && paths(page, .plain) == 2, "\(paper)")
    }
    page.paperFinish = PaperFinish.kraft.rawValue
    let svg = String(decoding: try! VectorInkSVG.data(page), as: UTF8.self)
    precondition(svg.components(separatedBy: "id=\"stroke-").count == 3 && svg.contains("fill-opacity=\"0.30000\""))
    page.paperBackground = Data([1])
    precondition(page.inkPaper == .smooth && paths(page) == 2)
    precondition(try! VectorInkArtwork.decode(page.layers[0].payload).strokes == [round, broad], "saved strokes never change")
    precondition(InkLook.plain.on(.kraft) == .plain && InkLook().on(.kraft).settings.paper == .kraft)
    print("PASS: soft papers give ink a faint uneven rim, crisp papers and saved strokes stay as they are")
}
