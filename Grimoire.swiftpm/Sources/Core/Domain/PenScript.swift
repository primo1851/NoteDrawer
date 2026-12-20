import Foundation

/// Pencil strokes as data, for the simulator's verification mode (KAN-99): the simulator has no
/// Apple Pencil, so a script plays readings through the ink view's real input path. Points are
/// in page points; times are seconds from the start of the script.
struct PenScript: Codable, Equatable {
    enum Tool: String, Codable { case pen, eraser }
    /// What the verification checks after a stroke.
    enum Check: String, Codable {
        /// Fully dark on the first frame after lift, and still so once settled.
        case solid
        /// A Parallel hairline: dark, not a faint grey line.
        case hairline
        /// Written to be erased by the next `eraser` stroke.
        case eraseTarget
        /// Erases the `eraseTarget` strokes before it; nothing may remain.
        case eraser
    }
    struct Point: Codable, Equatable {
        var x: Double, y: Double, time: Double
        var pressure = 0.55, altitude = 1.0, azimuth = 0.8
    }
    struct Stroke: Codable, Equatable {
        var tool = Tool.pen
        /// The built-in pen; nil writes with the plain pen.
        var pen: PenKind?
        /// The pen or eraser size in page points.
        var width = 2.0
        /// Parallel only: the nib follows the Pencil's lean.
        var tilt = false
        var check: Check?
        var points: [Point] = []
    }
    struct Region: Equatable {
        var minX: Double, minY: Double, maxX: Double, maxY: Double
        func intersects(_ other: Region) -> Bool {
            minX < other.maxX && other.minX < maxX && minY < other.maxY && other.minY < maxY
        }
    }

    var strokes: [Stroke]
    var duration: Double { strokes.last?.points.last?.time ?? 0 }

    /// The area the strokes can mark, with their width and a small margin.
    func region(for list: [Stroke]) -> Region? {
        var r: Region?
        for s in list {
            let pad = s.width / 2 + 2
            for p in s.points {
                let box = Region(minX: p.x - pad, minY: p.y - pad, maxX: p.x + pad, maxY: p.y + pad)
                r = r.map { Region(minX: min($0.minX, box.minX), minY: min($0.minY, box.minY),
                                   maxX: max($0.maxX, box.maxX), maxY: max($0.maxY, box.maxY)) } ?? box
            }
        }
        return r
    }

    /// Pencil readings arrive 120 times a second here: enough for smooth curves.
    static let rate = 120.0
    static let pause = 0.35

    /// The standard check: a plain line and a dot, Parallel downstroke, hairline and a Tilt loop,
    /// then three short strokes and an eraser scribble over them. Kept to the upper left of the
    /// page, clear of the floating tools.
    static func verification(width: Double, height: Double) -> PenScript {
        var strokes: [Stroke] = []
        var clock = 0.0
        func add(_ stroke: Stroke, duration: Double, _ at: (Double) -> (x: Double, y: Double, azimuth: Double)) {
            let count = max(2, Int(duration * rate))
            var s = stroke
            s.points = (0...count).map { i in
                let f = Double(i) / Double(count)
                let p = at(f)
                // A real hand presses harder in the middle of a stroke than at its ends.
                return Point(x: p.x, y: p.y, time: clock + f * duration, pressure: 0.35 + 0.4 * sin(.pi * f),
                             altitude: 1.0, azimuth: p.azimuth)
            }
            strokes.append(s)
            clock += duration + pause
        }
        let parallel = PenFeel.blackletterAngle * .pi / 180
        add(Stroke(pen: .fineliner, width: 2, check: .solid), duration: 0.6) { f in (60 + 160 * f, 120 + 12 * sin(f * 4 * .pi), 0.8) }
        add(Stroke(pen: .fineliner, width: 3, check: .solid), duration: 0.12) { f in (260 + 0.3 * f, 120, 0.8) }
        add(Stroke(pen: .parallel, width: 8, check: .solid), duration: 0.35) { f in (80, 170 + 60 * f, 0.8) }
        let dx = 70 * cos(parallel), dy = 70 * sin(parallel)
        add(Stroke(pen: .parallel, width: 8, check: .hairline), duration: 0.3) { f in
            (140 + dx * f, 230 - dy * f, 0.8)
        }
        add(Stroke(pen: .parallel, width: 8, tilt: true, check: .solid), duration: 0.7) { f in
            let turn: Double = 2 * Double.pi * f
            return (290 + 25 * cos(turn), 200 + 25 * sin(turn), Double.pi / 4)
        }
        for k in 0..<3 {
            let left = 60 + Double(k) * 60
            add(Stroke(pen: .fineliner, width: 2, check: .eraseTarget), duration: 0.3) { f in
                (left + 50 * f, 340 + 30 * abs(sin(f * 3 * .pi)), 0.8)
            }
        }
        // Back and forth, each pass 8 points below the last, so a 24-point eraser leaves no gap.
        let rows = stride(from: 325.0, through: 385.0, by: 8).map { $0 }
        add(Stroke(tool: .eraser, width: 24, check: .eraser), duration: 1.2) { f in
            let position = f * Double(rows.count - 1)
            let row = min(rows.count - 2, Int(position))
            let within = position - Double(row)
            let x = row % 2 == 0 ? 45 + 200 * within : 245 - 200 * within
            return (x, rows[row] + 8 * within, 0.8)
        }
        _ = (width, height)
        return PenScript(strokes: strokes)
    }

    /// The longest pause kept between strokes when a real page is played back.
    static let longestPause = 1.0

    /// A page of real writing as a script, with the writer's own pace and pauses, so the
    /// simulator writes it again as the writer did.
    static func from(_ artwork: VectorInkArtwork) -> PenScript {
        var strokes: [Stroke] = []
        var clock = 0.0
        var lastEnd: Double?
        for s in artwork.strokes where !s.samples.isEmpty {
            let timed = InkReplay.timed(s)
            if let lastEnd, let first = s.samples.first {
                let real = timed && first.time > lastEnd ? first.time - lastEnd : pause
                clock += min(longestPause, max(0.1, real))
            }
            var points: [Point] = []
            var travelled = 0.0
            for (i, sample) in s.samples.enumerated() {
                if i > 0 { travelled += hypot(sample.x - s.samples[i - 1].x, sample.y - s.samples[i - 1].y) }
                let offset = timed ? sample.time - s.samples[0].time : travelled / InkReplay.steadySpeed
                points.append(Point(x: sample.x, y: sample.y, time: clock + offset, pressure: sample.pressure,
                                    altitude: sample.altitude, azimuth: sample.azimuth))
            }
            if points.count == 1, let only = points.first {
                var end = only; end.time += 0.05; points.append(end)
            }
            let profile = s.brushProfile
            strokes.append(Stroke(pen: profile?.pen, width: profile?.size ?? (s.samples.map(\.radius).max() ?? 1) * 2,
                                  tilt: profile?.nib?.followsAzimuth == true, points: points))
            clock = points.last?.time ?? clock
            lastEnd = timed ? s.samples.last?.time : nil
        }
        return PenScript(strokes: strokes)
    }
}

/// A gray image of the screen, 0 black to 255 white, for measuring ink in verification mode.
struct InkCoverage {
    struct Box: Equatable { var x: Int, y: Int, width: Int, height: Int }
    /// Gray levels below this count as ink: well under the page's ruling and paper.
    static let inkLevel: UInt8 = 110

    let width: Int, height: Int
    let gray: [UInt8]

    private func clipped(_ box: Box) -> (Range<Int>, Range<Int>)? {
        let x0 = max(0, box.x), y0 = max(0, box.y)
        let x1 = min(width, box.x + box.width), y1 = min(height, box.y + box.height)
        guard x0 < x1, y0 < y1, gray.count >= width * height else { return nil }
        return (x0..<x1, y0..<y1)
    }

    func darkCount(in box: Box, below level: UInt8 = inkLevel) -> Int {
        guard let (xs, ys) = clipped(box) else { return 0 }
        var count = 0
        for y in ys { for x in xs where gray[y * width + x] < level { count += 1 } }
        return count
    }

    func darkest(in box: Box) -> UInt8 {
        guard let (xs, ys) = clipped(box) else { return 255 }
        var value: UInt8 = 255
        for y in ys { for x in xs { value = min(value, gray[y * width + x]) } }
        return value
    }
}
