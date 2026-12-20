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
