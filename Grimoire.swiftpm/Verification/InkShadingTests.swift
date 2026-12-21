import Foundation

/// KAN-147: light and dark within a stroke. The tone follows how fast the pen moved, is saved
/// with the stroke, and draws inside the stroke's own outline.
private func written(speed: Double, count: Int = 60, y: Double = 100, start: Double = 0) -> [VectorInkSample] {
    (0..<count).map { VectorInkSample(x: 20 + Double($0) * speed / 240, y: y, radius: 2, time: start + Double($0) / 240) }
}

private func shadedStroke(_ samples: [VectorInkSample], strength: Double = 0.6, width: Double = 4, pen: PenKind? = .fountain) -> VectorInkStroke {
    var stroke = VectorInkStroke(samples: samples, rgba: [0.1, 0.1, 0.2, 1])
    if let pen { stroke.brushProfile = PenFeel.profile(pen, width: width) }
    return stroke.shaded(strength: strength)!
}

func inkFlowTest() {
    // Slower is darker, at rest is full ink, and nothing leaves 0 to 1.
    let speeds = [0.0, 40, 120, 260, 600, 1500, 9000]
    let flows = speeds.map { InkShading.flow(speed: $0) }
    precondition(flows[0] == 1 && zip(flows, flows.dropFirst()).allSatisfy { $0 > $1 } && flows.allSatisfy { $0 > 0 })
    precondition(InkShading.flow(speed: .nan) == 1 && InkShading.flow(speed: -5) == 1)

    // A steady stroke has one steady tone from its first sample, not a dark blob where it lands.
    let quick = InkFlow.reading(written(speed: 900), width: 4)!
    precondition((quick.max()! - quick.min()!) < 0.05, "a quick stroke starts as light as it goes on")
    precondition(abs(quick.last! - InkShading.flow(speed: 900)) < 0.03)
    let slow = InkFlow.reading(written(speed: 60), width: 4)!
    precondition(slow.min()! > quick.max()! + 0.4, "slow writing is darker")

    // Slowing to a stop darkens the end, gradually.
    var stopping = written(speed: 900)
    var x = stopping.last!.x, time = stopping.last!.time
    for i in 0..<40 { time += 1.0 / 240; x += 900.0 / 240 * max(0, 1 - Double(i) / 12); stopping.append(VectorInkSample(x: x, y: 100, radius: 2, time: time)) }
    let end = InkFlow.reading(stopping, width: 4)!
    precondition(end.last! > 0.8 && end[50] < 0.35)
    precondition(zip(end, end.dropFirst()).allSatisfy { abs($0 - $1) < 0.2 }, "no sudden edge")

    // The hand's speed counts, not the magnification: the same movement on the glass, zoomed in.
    var plain = InkFlow(width: 4, zoom: 1), zoomed = InkFlow(width: 1, zoom: 4)
    for s in written(speed: 400) {
        let a = plain.next(x: s.x, y: s.y, time: s.time, zoom: 1)
        let b = zoomed.next(x: s.x / 4, y: s.y / 4, time: s.time, zoom: 4)
        precondition(abs(a - b) < 0.0001)
    }

    // Lifting repeats the last time; the ink keeps its tone.
    var lift = InkFlow(width: 4)
    for s in written(speed: 200) { _ = lift.next(x: s.x, y: s.y, time: s.time) }
    let before = lift.value!
    precondition(lift.next(x: 400, y: 100, time: written(speed: 200).last!.time) == before)

    // Ink without usable times cannot be shaded.
    precondition(InkFlow.reading((0..<5).map { VectorInkSample(x: Double($0), y: 0, radius: 1) }, width: 2) == nil)
    precondition(InkFlow.reading([VectorInkSample(x: 0, y: 0, radius: 1, time: 3)], width: 2) == nil)
    print("PASS: ink flows more where the pen is slow, and evens out where it is steady")
}

func inkToneTest() {
    for strength in [0.35, 0.6, 1] {
        for width in [1.0, 3, 6, 17] {
            let shade = StrokeShade(strength: strength, width: width)!
            precondition((1...12).contains(shade.steps))
            precondition(shade.density(shade.darkest) == 1, "resting ink is the ink's own color")
            precondition(shade.density(0) >= 0.5, "the lightest ink is still easy to see")
            let step = shade.density(1) - shade.density(0)
            precondition(step <= 0.0701, "no tone stands out from the next")
            // Laying each tone over the ones below gives exactly the density asked for.
            for ink in [1.0, 0.55] {
                for lowest in 0...shade.darkest {
                    var clear = 1 - ink * shade.density(lowest)
                    for level in stride(from: lowest + 1, through: shade.darkest, by: 1) {
                        clear *= 1 - shade.overlay(level, ink: ink)
                        precondition(abs((1 - clear) - ink * shade.density(level)) < 0.000001)
                    }
                }
            }
            for flow in stride(from: 0.0, through: 1, by: 0.01) {
                let level = shade.level(flow)
                precondition(level == 0 || flow >= shade.threshold(level) - 0.000001)
                precondition(level == shade.darkest || flow < shade.threshold(level + 1) + 0.000001)
            }
        }
    }
    // Pools are a deeper version of the same ink; pale ink stays pale, so it still shows on dark paper.
    let strong = StrokeShade(strength: 1, width: 3)!, blue = [0.16, 0.29, 0.62, 1], chalk = [0.97, 0.96, 0.93, 1]
    precondition(strong.color(blue, 0) == Array(blue.prefix(3)))
    precondition(strong.color(blue, strong.darkest)[2] < 0.54 && strong.color(blue, strong.darkest)[2] > 0.48)
    precondition(strong.color(chalk, strong.darkest)[0] > 0.95)
    precondition(StrokeShade(strength: 0, width: 3) == nil && StrokeShade(strength: .nan, width: 3) == nil, "None is flat ink")
    precondition(StrokeShade(strength: 1, width: 17)!.steps > StrokeShade(strength: 1, width: 2)!.steps, "a broad nib gets finer tones")

    // Damaged numbers are pulled into range; the page still opens.
    let odd = try! JSONDecoder().decode(StrokeShade.self, from: Data(#"{"strength":9,"steps":-4}"#.utf8))
    precondition(odd.darkest == 1 && odd.density(0) == 0.5 && odd.level(7) == 1 && odd.level(.nan) == 1)
    print("PASS: tones build up to exactly the ink asked for, for every pen strength and width")
}

/// Whether a point is inside any of a set of convex shapes and discs, grown by `slack`.
private func covered(_ p: LassoPoint, _ polygons: [[LassoPoint]], _ discs: [VectorInkSample], slack: Double) -> Bool {
    if discs.contains(where: { hypot(p.x - $0.x, p.y - $0.y) <= $0.radius + slack }) { return true }
    return polygons.contains { q in
        var area = 0.0
        for (a, b) in zip(q, q.dropFirst() + [q[0]]) { area += a.x * b.y - b.x * a.y }
        let side = area >= 0 ? 1.0 : -1.0
        return zip(q, q.dropFirst() + [q[0]]).allSatisfy { a, b in
            let length = hypot(b.x - a.x, b.y - a.y)
            return length < 0.000001 || side * ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / length >= -slack
        }
    }
}

func inkShadingShapeTest() {
    // A hand that speeds up, slows and turns back, with a swelling line.
    var samples: [VectorInkSample] = []
    var x = 40.0, time = 0.0
    for i in 0..<160 {
        let speed = 80 + 900 * pow(sin(Double(i) / 160 * 3 * .pi), 2)
        x += speed / 240 * (i < 110 ? 1 : -1)
        time += 1.0 / 240
        samples.append(VectorInkSample(x: x, y: 100 + 14 * sin(Double(i) / 9), radius: 1.5 + sin(Double(i) / 20), azimuth: 0.4, time: time))
    }
    for pen in [PenKind.fountain, .dip, .parallel] {
        // As wide as the broadest nib sold, where a tone reaching past the line would show most.
        var stroke = shadedStroke(samples.map { var s = $0; if pen == .parallel { s.radius = 8.5 }; return s }, strength: 1, width: 6, pen: pen)
        stroke.curveFit = pen != .parallel
        let points = stroke.renderedSamples
        let shade = stroke.shade!, joins = pen == .parallel ? [] : VectorInkStroke.joinDiscs(points)
        let range = VectorInkStroke.toneRange(points, shade: shade)!
        precondition(range.upperBound - range.lowerBound >= 3, "the stroke really shades")
        var outline: [[LassoPoint]] = []
        if let nib = stroke.brushProfile?.nib { nib.polygons(points) { outline.append($0) } } else { stroke.quads { outline.append($0) } }
        let discs = joins.map { points[$0] }
        for level in (range.lowerBound + 1)...range.upperBound {
            var polygons: [[LassoPoint]] = [], rounds: [VectorInkSample] = []
            stroke.darken(points, to: level, joins: joins, polygon: { polygons.append($0) }, disc: { rounds.append($0) })
            precondition(!polygons.isEmpty)
            // Darker ink never spreads past the line that was written.
            for corner in polygons.joined() { precondition(covered(corner, outline, discs, slack: 0.05), "\(pen) level \(level)") }
        }
    }

    // Each run is cut where the ink crosses into the tone, and holds only ink that dark.
    let shade = StrokeShade(strength: 1, width: 3)!
    var ramp = (0...10).map { VectorInkSample(x: Double($0) * 10, y: 0, radius: 1) }
    for i in ramp.indices { ramp[i].flow = Double(i) / 10 }
    let runs = VectorInkStroke.darker(ramp, than: 2, shade: shade, rotating: false)
    precondition(runs.count == 1 && abs(runs[0].samples[0].x - shade.threshold(2) * 100) < 0.0001 && runs[0].samples.last!.x == 100)
    precondition(runs[0].cutStart && !runs[0].cutEnd)
    precondition(runs[0].samples.allSatisfy { $0.flow! >= shade.threshold(2) - 0.000001 })
    print("PASS: shading stays inside the stroke for round, pointed and flat nibs")
}

func inkShadingKeptTest() {
    let stroke = shadedStroke(written(speed: 300) + written(speed: 60, start: 0.25).map { var s = $0; s.x += 75; return s })
    let art = VectorInkArtwork(strokes: [stroke])
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let bytes = try! encoder.encode(art)
    let back = try! VectorInkArtwork.decode(bytes)
    precondition(back == art, "saving and opening change nothing")
    precondition(back.version == 1)

    // Ink from before keeps its exact saved form and stays flat.
    let old = VectorInkStroke(samples: written(speed: 300), rgba: [0, 0, 0, 1])
    let oldBytes = try! encoder.encode(VectorInkArtwork(strokes: [old]))
    let text = String(decoding: oldBytes, as: UTF8.self)
    precondition(!text.contains("flow") && !text.contains("shade") && !old.shades)

    // Lifting the Pencil thins the samples but keeps the tones to within half a step.
    var live = stroke
    live.samples = PenFeel.simplify(stroke.samples)
    precondition(live.samples.count < stroke.samples.count / 2)
    let shade = stroke.shade!
    for s in stroke.samples {
        let next = live.samples.firstIndex { $0.x >= s.x }!
        let a = live.samples[max(0, next - 1)], b = live.samples[next]
        let flow = b.x > a.x ? a.interpolated(to: b, (s.x - a.x) / (b.x - a.x)).flow! : b.flow!
        precondition(abs(flow - s.flow!) * InkShading.range * shade.strength < 0.02, "the finished stroke keeps its shade")
    }

    // Erasing, moving, copying and page breaks keep it. A straightened line has one even tone.
    var cut = art
    _ = cut.erase(path: [LassoPoint(x: 70, y: 90), LassoPoint(x: 70, y: 110)], radius: 2)
    precondition(cut.strokes.count == 2 && cut.strokes.allSatisfy { $0.shade == shade && $0.samples.allSatisfy { $0.flow != nil } })
    let bigger = stroke.transformed(LassoTransform(x: 4, y: 2, scale: 2, rotation: 30), around: LassoPoint(x: 0, y: 0))
    precondition(bigger.shade == shade && bigger.samples.map(\.flow) == stroke.samples.map(\.flow))
    precondition(art.duplicated().strokes[0].samples == stroke.samples)
    precondition(Set(InkStraightener.line(stroke.samples).map(\.flow)).count == 1)

    // SVG: the whole stroke first, then its darker parts; one flat path when shading is off.
    var page = DomainPage()
    var layer = DomainLayer.vectorInk()
    layer.payload = bytes
    page.layers = [layer]
    let svg = String(decoding: try! VectorInkSVG.data(page), as: UTF8.self)
    let flat = String(decoding: try! VectorInkSVG.data(page, look: .plain), as: UTF8.self)
    let range = VectorInkStroke.toneRange(stroke.renderedSamples, shade: shade)!
    precondition(range.count > 1 && svg.components(separatedBy: "<path").count - 1 == range.count)
    precondition(flat.components(separatedBy: "<path").count == 2 && flat.contains("fill-opacity=\"1.00000\""))
    precondition(svg.components(separatedBy: "id=\"stroke-").count == 2)
    print("PASS: shading survives saving, lifting, erasing, moving and SVG export")
}

func inkShadingSettingsTest() {
    let name = "ink-shading-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    precondition(InkShading.strength(for: .fountain, in: defaults) == 0.6)
    precondition(InkShading.strength(for: .fineliner, in: defaults) == 0 && InkShading.strength(for: nil, in: defaults) == 0)
    InkShading.save(1, for: .fineliner, in: defaults)
    InkShading.save(0, for: .fountain, in: defaults)
    InkShading.save(0.35, for: nil, in: defaults)
    precondition(InkShading.strength(for: .fineliner, in: defaults) == 1 && InkShading.strength(for: .fountain, in: defaults) == 0)
    precondition(InkShading.strength(for: nil, in: defaults) == 0.35 && InkShading.strength(for: .dip, in: defaults) == 0.6)
    InkShading.save(1, for: .pencil, in: defaults)
    precondition(InkShading.strength(for: .pencil, in: defaults) == 0, "graphite has its own grain")
    precondition(InkShading.name(for: 0.6) == "Medium" && InkShading.name(for: 0) == "None")

    // Calm mode, Increase Contrast and the switch each give plain ink.
    precondition(InkLook.chosen(calm: false, highContrast: false, in: defaults).shades)
    precondition(InkLook.chosen(calm: true, highContrast: false, in: defaults) == .plain)
    precondition(InkLook.chosen(calm: false, highContrast: true, in: defaults) == .plain)
    defaults.set(false, forKey: InkLook.switchKey)
    precondition(InkLook.chosen(calm: false, highContrast: false, in: defaults) == .plain)

    // Older ink is shaded only when asked: each pen its own strength, never graphite, highlighter
    // or ink without times, and never twice.
    var pencil = VectorInkStroke(samples: written(speed: 200), rgba: [0, 0, 0, 1]); pencil.brushProfile = PenFeel.profile(.pencil, width: 2)
    var marker = VectorInkStroke(samples: written(speed: 200), rgba: [1, 1, 0, 1]); marker.brushProfile = Highlighter.layer().vectorBrushProfile
    var dip = VectorInkStroke(samples: written(speed: 200), rgba: [0, 0, 0, 1]); dip.brushProfile = PenFeel.profile(.dip, width: 3)
    let plain = VectorInkStroke(samples: written(speed: 200), rgba: [0, 0, 0, 1])
    let still = VectorInkStroke(samples: [VectorInkSample(x: 1, y: 1, radius: 1), VectorInkSample(x: 9, y: 1, radius: 1)], rgba: [0, 0, 0, 1])
    var page = VectorInkArtwork(strokes: [pencil, marker, dip, plain, still])
    precondition(page.shadeOlderInk { $0 == .dip ? 1 : 0 } == 2)
    precondition(page.strokes[2].shade?.strength == 1 && page.strokes[3].shade?.strength == 0.6)
    precondition(page.strokes[0] == pencil && page.strokes[1] == marker && page.strokes[4] == still)
    precondition(page.strokes[2].samples.map(\.x) == dip.samples.map(\.x), "only the look is added")
    precondition(page.shadeOlderInk { _ in 1 } == 0)
    print("PASS: each pen keeps its own shading, and older ink is shaded only when asked")
}

func inkDryingTest() {
    let name = "ink-drying-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    func color(_ ink: ManuscriptInk, opacity: Double = 1) -> [Double] {
        let n = Int(ink.hex, radix: 16)!
        return [16, 8, 0].map { Double((n >> $0) & 255) / 255 } + [opacity]
    }
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let samples = [VectorInkSample(x: 1, y: 1, radius: 1), VectorInkSample(x: 20, y: 1, radius: 1)]
    let gall = VectorInkStroke(samples: samples, rgba: color(.ironGall, opacity: 0.8), written: start)

    // An ink is known by its exact color, through saving and rounding, and only its own color.
    for ink in ManuscriptInk.allCases {
        precondition(ManuscriptInk.matching(color(ink)) == ink)
        precondition(ManuscriptInk.matching(color(ink).map { Double(Float($0)) }) == ink)
    }
    precondition(ManuscriptInk.matching([0, 0, 0, 1]) == nil && ManuscriptInk.matching([]) == nil)
    precondition(ManuscriptInk.matching([.nan, 0, 0, 1]) == nil && ManuscriptInk.matching([.infinity, 0, 0]) == nil)

    // It starts pale, darkens steadily and ends in exactly the chosen color, never touching opacity.
    for pace in InkDryingPace.allCases {
        func look(_ seconds: Double) -> InkLook { InkLook(drying: pace, moment: start.timeIntervalSinceReferenceDate + seconds) }
        precondition(look(0).ink(gall) == InkLook.freshIronGall + [0.8] && look(0).isWet(gall))
        var last = 2.0
        for i in 0...20 {
            let now = look(pace.duration * Double(i) / 20).ink(gall)
            precondition(now[0] < last && now[3] == 0.8)
            last = now[0]
        }
        precondition(look(pace.duration).ink(gall) == gall.rgba && !look(pace.duration).isWet(gall))
        precondition(look(1e12).ink(gall) == gall.rgba)
        // Written just now, a little after the moment shown: still wet. Dated well ahead, because the
        // iPad's clock was changed: dry, whatever the clock says.
        precondition(look(-pace.step).dryness(gall) == 0 && look(-pace.step - 3600).dryness(gall) == 1)
        precondition(look(-1e12).ink(gall) == gall.rgba)
        // Two shades in a row are too close to tell apart.
        let step = look(0).ink(gall)[0] - look(pace.step).ink(gall)[0]
        precondition(step > 0 && step * 255 < 2)
    }

    // Undated ink, other inks and graphite are always dry; so is everything in plain ink.
    let wet = InkLook(drying: .hours, moment: start.timeIntervalSinceReferenceDate)
    var undated = gall; undated.written = nil
    var pencil = gall; pencil.brushProfile = PenFeel.profile(.pencil, width: 2)
    precondition(wet.ink(undated) == gall.rgba && wet.ink(pencil) == gall.rgba)
    for ink in ManuscriptInk.allCases where ink != .ironGall {
        precondition(!wet.isWet(VectorInkStroke(samples: samples, rgba: color(ink), written: start)))
    }
    precondition(InkLook.plain.ink(gall) == gall.rgba && InkLook().ink(gall) == gall.rgba && wet.settings.ink(gall) == gall.rgba)

    // Even fresh, it reads clearly on every paper.
    func light(_ c: [Double]) -> Double {
        zip([0.2126, 0.7152, 0.0722], c).reduce(0) { $0 + $1.0 * ($1.1 <= 0.04045 ? $1.1 / 12.92 : pow(($1.1 + 0.055) / 1.055, 2.4)) }
    }
    for paper in PaperFinish.allCases {
        let tint = [paper.tint.red, paper.tint.green, paper.tint.blue]
        let contrast = (light(tint) + 0.05) / (light(InkLook.freshIronGall) + 0.05)
        precondition(contrast > (paper == .kraft ? 3 : 4.5), "\(paper) \(contrast)")
    }

    // Settings: hours unless chosen; dark at once; nothing dries in Calm mode or with the switch off.
    let now = start.addingTimeInterval(1234)
    func chosen(calm: Bool = false, highContrast: Bool = false) -> InkLook { .chosen(calm: calm, highContrast: highContrast, now: now, in: defaults) }
    precondition(chosen().drying == .hours && chosen().isWet(gall))
    precondition(chosen().moment <= now.timeIntervalSinceReferenceDate && chosen().moment > now.timeIntervalSinceReferenceDate - InkDryingPace.hours.step)
    precondition(chosen() == .chosen(calm: false, highContrast: false, now: Date(timeIntervalSinceReferenceDate: chosen().moment + 1), in: defaults))
    precondition(chosen(calm: true) == .plain && chosen(highContrast: true) == .plain)
    defaults.set(InkDryingPace.days.rawValue, forKey: InkDryingPace.key)
    precondition(chosen().drying == .days)
    for value in [InkDryingPace.atOnce, "something else"] {
        defaults.set(value, forKey: InkDryingPace.key)
        precondition(chosen() == InkLook() && !chosen().isWet(gall))
    }
    defaults.removeObject(forKey: InkDryingPace.key)
    defaults.set(false, forKey: InkLook.switchKey)
    precondition(chosen() == .plain)

    // An export takes the shade of its moment, and the page itself is not changed.
    var page = DomainPage()
    var layer = DomainLayer.vectorInk()
    layer.payload = try! JSONEncoder().encode(VectorInkArtwork(strokes: [gall]))
    page.layers = [layer]
    let fresh = String(decoding: try! VectorInkSVG.data(page, look: wet), as: UTF8.self)
    let dry = String(decoding: try! VectorInkSVG.data(page), as: UTF8.self)
    precondition(fresh != dry && fresh.replacingOccurrences(of: "rgb(92,87,89)", with: "rgb(42,39,51)") == dry, fresh)
    precondition(try! VectorInkArtwork.decode(page.layers[0].payload).strokes == [gall])
    print("PASS: iron gall goes on pale and darkens with time, and nothing else does")
}
