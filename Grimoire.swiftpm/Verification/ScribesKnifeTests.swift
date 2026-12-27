import Foundation

func scribesKnifeTest() {
    func line(_ y: Double, from: Double = 0, to: Double = 100, pen: PenKind? = .fineliner) -> VectorInkStroke {
        let samples = stride(from: from, through: to, by: 2).map { VectorInkSample(x: $0, y: y, radius: 1.5, pressure: 0.5, time: $0 / 100) }
        return VectorInkStroke(samples: samples, rgba: [0.1, 0.1, 0.2, 0.9], curveFit: true,
                               brushProfile: pen.map { PenFeel.profile($0, width: 3, angle: 40) }, written: Date(timeIntervalSinceReferenceDate: 700_000_000))
    }
    func length(_ s: VectorInkStroke) -> Double { zip(s.samples, s.samples.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } }
    func down(_ x: Double) -> [LassoPoint] { [LassoPoint(x: x, y: -10), LassoPoint(x: x, y: 10)] }
    let word = line(0), other = line(40)

    // One scrape through the middle: ink, trace, ink. Together they are as long as the stroke was.
    var page = VectorInkArtwork(strokes: [word, other])
    precondition(page.scrape(path: down(50), radius: 5) == [word.id])
    precondition(page.strokes.map(\.isTrace) == [false, true, false, false])
    precondition(page.strokes[0].id == word.id && page.strokes[3] == other && Set(page.strokes.map(\.id)).count == 4)
    precondition(abs(page.strokes.prefix(3).map(length).reduce(0, +) - 100) < 2.5)
    let trace = page.strokes[1]
    precondition(abs(trace.rgba[3] - 0.9 * VectorInkStroke.traceStrength) < 1e-9 && trace.rgba.prefix(3) == word.rgba.prefix(3))
    precondition(trace.written == word.written && trace.shade == nil && trace.valid)
    precondition(page.strokes[0].rgba == word.rgba && page.strokes[0].samples.last!.x < 45 && trace.samples.first!.x <= page.strokes[0].samples.last!.x)

    // The eraser on the same ink leaves the same writing and no trace.
    var erased = VectorInkArtwork(strokes: [word, other])
    precondition(erased.erase(path: down(50), radius: 5) == [word.id] && erased.strokes.count == 3 && !erased.strokes.contains(where: \.isTrace))
    precondition(zip(erased.strokes, page.strokes.filter { !$0.isTrace }).allSatisfy { $0.samples == $1.samples && $0.rgba == $1.rgba })

    // The knife passes over a trace. The eraser takes it away completely.
    let scraped = page
    precondition(page.scrape(path: down(50), radius: 3).isEmpty && page == scraped)
    precondition(page.erase(path: down(50), radius: 7) .contains(trace.id) && !page.strokes.contains(where: \.isTrace))

    // As the Pencil moves the knife scrapes a little at a time. The trace is one stroke without
    // seams in either direction, and every stroke that changed is reported to be drawn again.
    for path in [Array(stride(from: 20.0, through: 80, by: 3)), Array(stride(from: 80.0, through: 20, by: -3))] {
        var live = VectorInkArtwork(strokes: [word, other])
        for (a, b) in zip(path, path.dropFirst()) {
            let before = live
            let changed = live.scrape(path: [LassoPoint(x: a, y: 0), LassoPoint(x: b, y: 0)], radius: 4)
            let same = Dictionary(uniqueKeysWithValues: before.strokes.map { ($0.id, $0) })
            precondition(live.strokes.allSatisfy { changed.contains($0.id) || same[$0.id] == $0 || same[$0.id] == nil })
        }
        precondition(live.strokes.map(\.isTrace) == [false, true, false, false], "\(live.strokes.map(\.isTrace))")
        precondition(abs(length(live.strokes[1]) - 71) < 6, "\(length(live.strokes[1]))")
    }

    // Whole strokes, dots, slivers, and every pen.
    var whole = VectorInkArtwork(strokes: [word, other])
    precondition(whole.scrape(path: down(50), radius: 2, whole: true) == [word.id])
    precondition(whole.strokes.map(\.isTrace) == [true, false] && whole.strokes[0].id == word.id && length(whole.strokes[0]) > 99)
    var dot = VectorInkArtwork(strokes: [VectorInkStroke(samples: [VectorInkSample(x: 5, y: 5, radius: 2)], rgba: [0, 0, 0, 1])])
    precondition(!dot.scrape(path: [LassoPoint(x: 5, y: 5)], radius: 3).isEmpty && dot.strokes.map(\.isTrace) == [true])
    var sliver = VectorInkArtwork(strokes: [line(0, from: 0, to: 14)])
    _ = sliver.scrape(path: [LassoPoint(x: 10, y: 0)], radius: 5)
    precondition(sliver.strokes.map(\.isTrace) == [true], "too little is left to be writing")
    for pen in PenKind.allCases {
        var one = VectorInkArtwork(strokes: [line(0, pen: pen)])
        _ = one.scrape(path: down(50), radius: 5)
        precondition(one.strokes.count == 3 && one.strokes.allSatisfy(\.valid) && one.strokes[1].isTrace, "\(pen)")
        let look = InkLook().on(.laid)
        precondition(look.ink(one.strokes[1])[3] < 0.16 && one.strokes[1].crept(one.strokes[1].samples, on: .laid) == nil && one.strokes[1].shaded(strength: 1) == nil)
    }

    // A new color keeps a trace faint. Writing over it goes on top.
    var recolored = scraped
    try! recolored.restyle(indices: [0, 1], widthScale: nil, rgba: [1, 0, 0, 1])
    precondition(recolored.strokes[0].rgba == [1, 0, 0, 1] && abs(recolored.strokes[1].rgba[3] - VectorInkStroke.traceStrength) < 1e-9)

    // Saved as it is, and a page never scraped is saved without a word about it.
    precondition(try! VectorInkArtwork.decode(JSONEncoder().encode(scraped)) == scraped)
    precondition(!String(decoding: try! JSONEncoder().encode(erased), as: UTF8.self).contains("scraped"))

    // Handwriting reading sees the page without what was scraped off, and reads it again after.
    func sheet(_ ink: VectorInkArtwork) -> DomainPage {
        var p = DomainPage(); var layer = DomainLayer.vectorInk()
        layer.payload = try! JSONEncoder().encode(ink); p.layers = [layer]
        return p
    }
    let before = sheet(VectorInkArtwork(strokes: [word, other])), after = sheet(whole)
    let seen = try! VectorInkArtwork.decode(after.recognitionArtwork.layers[0].payload)
    precondition(seen.strokes == [other] && after.hasRecognizableArtwork)
    precondition(before.recognitionArtwork.layers[0].payload == before.layers[0].payload)
    let everything = VectorInkArtwork(strokes: whole.strokes.filter(\.isTrace))
    precondition(!sheet(everything).hasRecognizableArtwork && sheet(everything).recognitionArtwork.layers.isEmpty)

    // Looking for traces is quick even on a page of a few megabytes.
    let large = Data(repeating: UInt8(ascii: "s"), count: 4_000_000)
    let start = Date()
    precondition(VectorInkArtwork.readable(large) == large)
    let took = Date().timeIntervalSince(start)
    precondition(took < 1, "\(took)")
    print("PASS: the scribe's knife leaves one faint trace that is not read and that the eraser removes")
}
