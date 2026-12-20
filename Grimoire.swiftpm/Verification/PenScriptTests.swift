import Foundation

/// KAN-99: scripted Pencil strokes for the simulator's verification mode, and the pixel
/// measurements its checks use.
func penScriptTest() {
    let script = PenScript.verification(width: 612, height: 792)
    precondition(!script.strokes.isEmpty && script.duration > 2, "a script with real timing")
    for stroke in script.strokes {
        precondition(stroke.points.count >= 2, "every stroke has a start and an end")
        precondition(zip(stroke.points, stroke.points.dropFirst()).allSatisfy { $0.time <= $1.time }, "times in order")
        precondition(stroke.points.allSatisfy { $0.x > 20 && $0.x < 612 * 0.72 && $0.y > 60 && $0.y < 792 * 0.6 },
                     "inside the page, clear of the floating tools")
        precondition(stroke.points.allSatisfy { (0...1).contains($0.pressure) && $0.altitude > 0 && $0.altitude <= .pi / 2 })
    }
    // Strokes are in time order with a pen-up between them.
    for (a, b) in zip(script.strokes, script.strokes.dropFirst()) {
        precondition(b.points[0].time > a.points[a.points.count - 1].time + 0.1, "a pause between strokes")
    }
    // The checks the script covers.
    let checks = Set(script.strokes.compactMap(\.check))
    precondition(checks.isSuperset(of: [.solid, .hairline, .eraseTarget, .eraser]), "\(checks)")
    precondition(script.strokes.contains { $0.pen == .parallel && $0.tilt }, "Tilt mode is written")
    // The eraser covers every stroke it is meant to erase, with room to spare.
    let eraser = script.strokes.first { $0.check == .eraser }!
    let reach = script.region(for: script.strokes.filter { $0.check == .eraseTarget })!
    let swept = script.region(for: [eraser])!
    precondition(swept.minX <= reach.minX && swept.maxX >= reach.maxX && swept.minY <= reach.minY && swept.maxY >= reach.maxY)
    // Checked strokes do not overlap, so each can be measured on its own.
    let measured = script.strokes.filter { $0.check == .solid || $0.check == .hairline }.compactMap { script.region(for: [$0]) }
    for (i, a) in measured.enumerated() { for b in measured.dropFirst(i + 1) { precondition(!a.intersects(b), "\(a) overlaps \(b)") } }
    // The script round-trips as JSON, so a real page can be sent to the simulator as one.
    precondition((try? JSONDecoder().decode(PenScript.self, from: JSONEncoder().encode(script))) == script)

    // A page of real writing becomes a script with the writer's own timing and pauses.
    let real = (0..<3).map { k -> VectorInkStroke in
        let start = 5000 + Double(k) * 0.9
        let samples = (0...10).map { i in
            VectorInkSample(x: 100 + Double(k) * 40 + Double(i) * 2, y: 200, radius: 1.2, pressure: 0.4,
                            altitude: 0.9, azimuth: 0.5, time: start + Double(i) * 0.03)
        }
        return VectorInkStroke(samples: samples, rgba: [0, 0, 0, 1])
    }
    let replayed = PenScript.from(VectorInkArtwork(strokes: real))
    precondition(replayed.strokes.count == 3 && replayed.strokes[0].points[0].time == 0)
    precondition(abs(replayed.strokes[1].points[0].time - 0.9) < 1e-9, "the writer's pause")
    precondition(abs(replayed.strokes[0].points.last!.time - 0.3) < 1e-9, "the writer's pace")
    precondition(replayed.strokes[0].points[0].pressure == 0.4 && replayed.strokes[0].points[0].azimuth == 0.5)
    // Long pauses and untimed strokes are kept short.
    var slow = real; slow[2].samples = slow[2].samples.map { var s = $0; s.time += 600; return s }
    precondition(PenScript.from(VectorInkArtwork(strokes: slow)).strokes[2].points[0].time < 2.5)

    // Pixel measurements on a gray image, 0 black to 255 white.
    var gray = [UInt8](repeating: 240, count: 20 * 10)
    for x in 2..<8 { gray[5 * 20 + x] = 20 }            // a dark line
    for x in 12..<18 { gray[5 * 20 + x] = 170 }         // a faint grey line
    let image = InkCoverage(width: 20, height: 10, gray: gray)
    precondition(image.darkCount(in: InkCoverage.Box(x: 0, y: 0, width: 10, height: 10)) == 6)
    precondition(image.darkCount(in: InkCoverage.Box(x: 10, y: 0, width: 10, height: 10)) == 0, "grey is not ink")
    precondition(image.darkest(in: InkCoverage.Box(x: 10, y: 0, width: 10, height: 10)) == 170)
    precondition(image.darkCount(in: InkCoverage.Box(x: -5, y: -5, width: 100, height: 100)) == 6, "clipped to the image")
    print("PASS: pen scripts keep real timing and the checks can measure ink")
}
