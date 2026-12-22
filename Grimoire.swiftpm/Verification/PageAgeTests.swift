import Foundation

func pageAgeTest() {
    // The slider and the years agree, with the stops evenly spaced, and nothing escapes the range.
    for (i, years) in PageAge.stops.enumerated() {
        precondition(abs(PageAge.position(years) - Double(i) / 4) < 1e-12 && PageAge.years(at: Double(i) / 4) == years)
    }
    var last = -1.0
    for i in 0...100 {
        let years = PageAge.years(at: Double(i) / 100)
        precondition(years > last && abs(PageAge.position(years) - Double(i) / 100) < 1e-9)
        last = years
    }
    for bad in [-5, 1e9, .nan, .infinity, -.infinity] as [Double] {
        precondition((0...300).contains(PageAge.valid(bad)) && (0...300).contains(PageAge.years(at: bad)))
        let mix = PageAge.mix(bad)
        precondition((0..<4).contains(mix.stop) && (0...1).contains(mix.share))
    }
    precondition(PageAge.mix(300).stop == 3 && PageAge.mix(300).share == 1)
    precondition([0, 0.4, 1, 1.2, 49.7, 300].map(PageAge.name) == ["Now", "Within a year", "1 year", "1 year", "50 years", "300 years"])

    // Paper only ever warms: less light each time, and blue goes first.
    for (a, b) in zip(PageAge.paper, PageAge.paper.dropFirst()) {
        precondition(zip(a, b).allSatisfy { $0 > $1 } && b[0] > b[1] && b[1] > b[2])
    }
    precondition(InkLook().paperWarmth == nil && InkLook().aged(300).paperWarmth == PageAge.paper[4])
    print("PASS: the years slider covers 0 to 300 years evenly, and paper only warms")
}

func agedInkTest() {
    func light(_ c: [Double]) -> Double {
        zip([0.2126, 0.7152, 0.0722], c).reduce(0) { $0 + $1.0 * ($1.1 <= 0.04045 ? $1.1 / 12.92 : pow(($1.1 + 0.055) / 1.055, 2.4)) }
    }
    let samples = [VectorInkSample(x: 1, y: 1, radius: 1), VectorInkSample(x: 20, y: 1, radius: 1)]
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    func stroke(_ ink: ManuscriptInk) -> VectorInkStroke {
        VectorInkStroke(samples: samples, rgba: ManuscriptInk.agedColors[ink]![0] + [0.9], written: start)
    }
    func at(_ years: Double, _ ink: ManuscriptInk) -> [Double] { InkLook().aged(years).ink(stroke(ink)) }

    for ink in ManuscriptInk.allCases {
        precondition(ink.agedHex.count == PageAge.stops.count && ink.agedHex.allSatisfy { $0.count == 6 && Int($0, radix: 16) != nil })
        precondition(at(0, ink) == stroke(ink).rgba, "today it is the chosen ink")
        for (i, years) in PageAge.stops.enumerated() {
            precondition(zip(at(years, ink), ManuscriptInk.agedColors[ink]![i] + [0.9]).allSatisfy { abs($0 - $1) < 1e-9 })
        }
    }
    // What the sources say of each ink.
    let warm: ([Double]) -> Double = { $0[0] - $0[2] }
    precondition(at(300, .carbon) == at(0, .carbon) && at(300, .ultramarine) == at(0, .ultramarine) && at(300, .tyrian) == at(0, .tyrian))
    precondition(warm(at(300, .ironGall)) > 0.15 && warm(at(0, .ironGall)) < 0, "iron gall turns brown")
    precondition(at(0, .verdigris)[1] > at(0, .verdigris)[0] && at(300, .verdigris)[0] > at(300, .verdigris)[1], "verdigris turns brown")
    precondition(light(at(300, .redLead)) < light(at(0, .redLead)) / 3 && light(at(300, .vermilion)) < light(at(0, .vermilion)))
    precondition(light(at(300, .orpiment)) > light(at(0, .orpiment)) * 1.2, "orpiment pales")

    // Writing inks still read clearly on every paper at every age.
    for finish in PaperFinish.allCases {
        for (i, years) in PageAge.stops.enumerated() {
            let paper = zip([finish.tint.red, finish.tint.green, finish.tint.blue], PageAge.paper[i]).map { $0 * $1 }
            for ink in [ManuscriptInk.ironGall, .carbon, .sepia, .oakGall] {
                let contrast = (light(paper) + 0.05) / (light(at(years, ink)) + 0.05)
                precondition(contrast > (finish == .kraft ? 2.3 : 3), "\(ink) on \(finish) at \(years): \(contrast)")
            }
        }
    }

    // Between two stops everything mixes evenly, so one picture laid over another is exact: also
    // for ink with light and dark, to within half a step of color.
    let shade = StrokeShade(strength: 1, width: 4)!
    for i in 0..<4 {
        let (a, b) = (PageAge.stops[i], PageAge.stops[i + 1])
        for share in [0.25, 0.5, 0.8] {
            let years = a + (b - a) * share
            for ink in ManuscriptInk.allCases {
                let mixed = PageAge.blend(at(a, ink), at(b, ink), share)
                precondition(zip(mixed, at(years, ink)).allSatisfy { abs($0 - $1) < 1e-9 })
                for level in 1...shade.darkest {
                    let tone = PageAge.blend(shade.color(at(a, ink), level), shade.color(at(b, ink), level), share)
                    precondition(zip(tone, shade.color(at(years, ink), level)).allSatisfy { abs($0 - $1) * 255 < 0.5 })
                }
            }
        }
    }

    // A color of your own, graphite and plain ink don't age. Ink still wet dries on the way.
    let own = VectorInkStroke(samples: samples, rgba: [0.2, 0.4, 0.6, 1])
    precondition(InkLook().aged(300).ink(own) == own.rgba)
    var pencil = stroke(.ironGall); pencil.brushProfile = PenFeel.profile(.pencil, width: 2)
    precondition(InkLook().aged(300).ink(pencil) == pencil.rgba)
    precondition(InkLook.plain.aged(300).ink(stroke(.ironGall)) == stroke(.ironGall).rgba && InkLook.plain.aged(300).paperWarmth != nil)
    let wet = InkLook(drying: .days, moment: start.timeIntervalSinceReferenceDate)
    precondition(wet.aged(0).ink(stroke(.ironGall)) == InkLook.freshIronGall + [0.9])
    precondition(wet.aged(50).ink(stroke(.ironGall)) == InkLook().aged(50).ink(stroke(.ironGall)))
    precondition(wet.aged(300).aged(0) == wet && InkLook().aged(.nan) == InkLook())

    // An export at an age draws what the slider shows, and saves nothing.
    var page = DomainPage()
    var layer = DomainLayer.vectorInk()
    layer.payload = try! JSONEncoder().encode(VectorInkArtwork(strokes: [stroke(.verdigris)]))
    page.layers = [layer]
    let before = page
    let old = String(decoding: try! VectorInkSVG.data(page, look: InkLook().aged(300)), as: UTF8.self)
    precondition(old.contains("rgb(103,87,54)") && page == before, old)
    print("PASS: each ink ages as its sources say, evenly between the stops, and only to look at")
}
