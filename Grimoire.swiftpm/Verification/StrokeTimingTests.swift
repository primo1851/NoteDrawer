import Foundation

/// KAN-79: each saved stroke keeps a timed centerline (position, width, pressure, tilt, lean,
/// roll, time) and the outline is rebuilt from it. Replay depends on the times surviving the
/// clean-up on lift, saving, and erasing.
func strokeTimingTest() {
    // A fast, wavy stroke, 0.4 s long, as the Pencil reports it.
    let raw = (0...120).map { i -> VectorInkSample in
        let t = Double(i) / 300
        return VectorInkSample(x: Double(i) * 2, y: sin(Double(i) / 6) * 8, radius: 1.5, pressure: 0.6,
                               altitude: 1.1, azimuth: 0.7, time: 1000 + t)
    }
    func monotonic(_ s: [VectorInkSample]) -> Bool { zip(s, s.dropFirst()).allSatisfy { $0.time <= $1.time } }

    for pen in [PenKind.fountain, .parallel, .fineliner, .inker] {
        var samples = PenFeel.taperEnd(raw, kind: pen)
        samples = PenFeel.simplify(samples)
        precondition(samples.count < raw.count, "lift clean-up thins the samples")
        precondition(samples.first!.time == raw.first!.time && samples.last!.time == raw.last!.time,
                     "start and end times kept for \(pen)")
        precondition(monotonic(samples), "times stay in writing order for \(pen)")
        precondition(samples.allSatisfy { s in raw.contains { $0.time == s.time && $0.x == s.x && $0.y == s.y } },
                     "kept samples are the Pencil's own, not invented")
        precondition(samples.allSatisfy { $0.altitude == 1.1 && $0.azimuth == 0.7 && $0.pressure == 0.6 })
    }

    // Saving and reopening keeps every field of the centerline.
    let stroke = VectorInkStroke(samples: PenFeel.simplify(raw), rgba: [0, 0, 0, 1], curveFit: true)
    let data = try! JSONEncoder().encode(VectorInkArtwork(strokes: [stroke]))
    let back = try! VectorInkArtwork.decode(data)
    precondition(back.strokes == [stroke], "centerline round trip")

    // Erasing the middle leaves two pieces that keep their own times, in order.
    var art = VectorInkArtwork(strokes: [VectorInkStroke(samples: raw, rgba: [0, 0, 0, 1])])
    _ = art.erase(path: [LassoPoint(x: 120, y: -20), LassoPoint(x: 120, y: 20)], radius: 3)
    precondition(art.strokes.count == 2)
    precondition(art.strokes[0].samples.last!.time < art.strokes[1].samples.first!.time)
    precondition(art.strokes.allSatisfy { monotonic($0.samples) })
    print("PASS: strokes keep their timed centerline through lift, save and erase")
}

/// Each stroke is saved with the moment it was written, so ink can age on the page later. The date
/// is optional: ink from before it was kept has none, and every edit keeps the date it finds.
func strokeWrittenDateTest() {
    let moment = Date(timeIntervalSinceReferenceDate: 819_849_600.73)
    let written = VectorInkStroke.stamp(moment)
    precondition(written.timeIntervalSinceReferenceDate == 819_849_600, "kept to the second")
    let samples = (0...120).map { VectorInkSample(x: Double($0) * 2, y: 40 + sin(Double($0) / 6) * 8, radius: 1.5, time: Double($0) / 300) }
    let dated = VectorInkStroke(samples: samples, rgba: [0, 0, 0, 1], written: written)

    // Saving and reopening keeps it; the format's version does not change.
    let bytes = try! JSONEncoder().encode(VectorInkArtwork(strokes: [dated]))
    let back = try! VectorInkArtwork.decode(bytes)
    precondition(back.strokes[0].written == written && back.version == 1)

    // Ink from before the date was kept opens without one and is written back unchanged.
    let old = VectorInkStroke(samples: samples, rgba: [0, 0, 0, 1])
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let oldBytes = try! encoder.encode(VectorInkArtwork(strokes: [old]))
    precondition(!String(decoding: oldBytes, as: UTF8.self).contains("written"))
    let reopened = try! VectorInkArtwork.decode(oldBytes)
    precondition(reopened.strokes[0].written == nil)
    precondition(try! encoder.encode(reopened) == oldBytes)

    // Erasing the middle, copying, moving and splitting at a gutter or page foot keep the date.
    var art = VectorInkArtwork(strokes: [dated])
    _ = art.erase(path: [LassoPoint(x: 120, y: 0), LassoPoint(x: 120, y: 80)], radius: 3)
    precondition(art.strokes.count == 2 && art.strokes.allSatisfy { $0.written == written }, "erased pieces")
    precondition(art.duplicated().strokes.allSatisfy { $0.written == written }, "copies")
    precondition(dated.transformed(LassoTransform(x: 4, y: 5, scale: 2, rotation: 10), around: LassoPoint(x: 0, y: 0)).written == written)
    let halves = SpreadPageFrame(x: 0, width: 120, height: 200).fragments(of: dated)
        + SpreadPageFrame(x: 120, width: 200, height: 200).fragments(of: dated)
    precondition(halves.count == 2 && halves.allSatisfy { $0.written == written }, "across the gutter")
    let down = VectorInkStroke(samples: (0...60).map { VectorInkSample(x: 50, y: 60 + Double($0) * 2, radius: 1) },
                               rgba: [0, 0, 0, 1], written: written)
    let split = PageBreak.split(down, height: 100, gap: 10, scale: 1)!
    precondition((split.here + split.next).count >= 2 && (split.here + split.next).allSatisfy { $0.written == written }, "past the foot")

    // Editing a stroke as a curve replaces its shape, not the day it was written.
    var page = DomainPage()
    page.layers = [.vectorInk()]
    page.layers[0].payload = bytes
    let curve = BezierPath(anchors: [BezierAnchor(point: LassoPoint(x: 0, y: 0)), BezierAnchor(point: LassoPoint(x: 90, y: 30))])
    try! page.replaceVectorStroke(curve.stroke(radius: 2, rgba: [0, 0, 0, 1], id: dated.id)!, in: page.layers[0].id)
    let edited = try! VectorInkArtwork.decode(page.layers[0].payload)
    precondition(edited.strokes.count == 1 && edited.strokes[0].samples.count == 2 && edited.strokes[0].written == written, "edited curve")
    print("PASS: strokes keep the day they were written")
}
