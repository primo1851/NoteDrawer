import Foundation

/// Light and dark within a stroke (KAN-147). Ink lies thinner where the nib moves fast and pools
/// where it slows, turns or stops. How much ink flowed is saved with each sample as it is
/// written, and how strongly it shows is saved with the stroke, so a later change of setting
/// never alters a page. Ink without either is flat, as all ink was before.
enum InkShading {
    /// How strongly a pen shades. None gives flat ink.
    static let choices: [(name: String, value: Double)] = [("None", 0), ("Light", 0.35), ("Medium", 0.6), ("Strong", 1)]

    /// Graphite has its own grain and holds no ink.
    static func applies(to pen: PenKind?) -> Bool { pen != .pencil }

    /// Pens that shade on paper start with it on; the rest start flat, as they were.
    static func usual(for pen: PenKind?) -> Double {
        switch pen {
        case .fountain?, .dip?, .parallel?: return 0.6
        default: return 0
        }
    }

    static func key(_ pen: PenKind?) -> String { "grimoire.pen.\(pen?.rawValue ?? "plain").shading" }

    static func strength(for pen: PenKind?, in defaults: UserDefaults = .standard) -> Double {
        guard applies(to: pen) else { return 0 }
        guard let saved = defaults.object(forKey: key(pen)) as? Double, saved.isFinite else { return usual(for: pen) }
        return min(1, max(0, saved))
    }

    static func save(_ strength: Double, for pen: PenKind?, in defaults: UserDefaults = .standard) {
        defaults.set(min(1, max(0, strength)), forKey: key(pen))
    }

    /// The nearest choice's name, for a setting's label.
    static func name(for strength: Double) -> String {
        choices.min { abs($0.value - strength) < abs($1.value - strength) }?.name ?? "None"
    }

    /// The share of the ink's color a strong pen can lose at full speed. Ink always stays readable.
    static let range = 0.5

    /// How much ink flows at a speed in screen points per second: 1 at rest, thinning as the
    /// hand speeds up. Ordinary writing moves between about 40 and 260, which covers half the range.
    static func flow(speed: Double) -> Double {
        guard speed.isFinite, speed > 0 else { return 1 }
        return 1 / (1 + pow(speed / 260, 2))
    }

    /// Saved in 64ths, which decimal text holds exactly, so saving and opening change nothing.
    static func rounded(_ flow: Double) -> Double {
        guard flow.isFinite else { return 1 }
        return (min(1, max(0, flow)) * 64).rounded() / 64
    }
}

/// How one stroke shades: its strength, and how many tones it is drawn in.
struct StrokeShade: Codable, Equatable {
    var strength: Double
    /// Tones above the lightest. Fixed as the stroke is written, so the live stroke and the
    /// finished one change tone in the same places.
    var steps: Int

    /// Nil when the pen writes flat. A broad nib shows its tones plainly, so it gets finer ones.
    init?(strength: Double, width: Double) {
        guard strength.isFinite, strength > 0.01, width.isFinite else { return nil }
        self.strength = min(1, strength)
        let broad = min(1, max(0, (width - 3) / 5))
        steps = min(12, max(1, Int((self.strength * InkShading.range / (0.07 - 0.04 * broad)).rounded(.up))))
    }

    /// Damaged values are pulled into range rather than refusing the page.
    private var tones: Int { min(12, max(1, steps)) }

    /// The tone, from 0 for the lightest, that `flow` draws in.
    func level(_ flow: Double) -> Int {
        guard flow.isFinite else { return tones }
        return min(tones, max(0, Int((min(1, max(0, flow)) * Double(tones) + 0.5).rounded(.down))))
    }
    /// The least flow that draws at `level` or darker.
    func threshold(_ level: Int) -> Double { (Double(level) - 0.5) / Double(tones) }
    var darkest: Int { tones }

    /// How much of the ink's color a tone keeps.
    func density(_ level: Int) -> Double {
        let s = strength.isFinite ? min(1, max(0, strength)) : 0
        return 1 - s * InkShading.range * (1 - Double(min(tones, max(0, level))) / Double(tones))
    }
    /// How much deeper the darkest tone of a strong pen is than the ink's own color.
    static let pooling = 0.2

    /// The ink's color in a tone: a little deeper where more of it lies. Pale ink, as on dark
    /// paper, hardly deepens, since a darker color would make it fainter there.
    func color(_ rgba: [Double], _ level: Int) -> [Double] {
        guard rgba.count >= 3 else { return rgba }
        let light = 0.2126 * rgba[0] + 0.7152 * rgba[1] + 0.0722 * rgba[2]
        let s = strength.isFinite ? min(1, max(0, strength)) : 0
        let depth = 1 - Self.pooling * s * (1 - light) * Double(min(tones, max(0, level))) / Double(tones)
        return rgba.prefix(3).map { $0 * depth }
    }
    /// The opacity which, laid over the tone below, brings the ink to `level`. `ink` is the
    /// stroke's own opacity.
    func overlay(_ level: Int, ink: Double = 1) -> Double {
        let below = 1 - ink * density(level - 1), here = 1 - ink * density(level)
        guard below > 0.000001 else { return 0 }
        return min(1, max(0, 1 - here / below))
    }
}

/// Works out how much ink flows at each sample as the nib moves. Ink takes a little distance to
/// thin or gather, so tones run into each other as they do on paper.
struct InkFlow {
    /// Screen points over which the tone mostly catches up with the hand.
    var span = 4.0
    private var last: (x: Double, y: Double, time: Double)?
    private var speed = 0.0, seen = 0.0
    private(set) var value: Double?

    /// Seconds for ink to gather under a nib held still.
    static let gathering = 0.06
    static let speedSettle = 0.015

    init(width: Double = 0, zoom: Double = 1) {
        if width.isFinite, zoom.isFinite { span = min(40, max(3, width * zoom * 0.6)) }
    }

    /// The flow at a sample. `zoom` is the screen points per page point it is written at, so the
    /// tone follows the hand and not the magnification.
    mutating func next(x: Double, y: Double, time: Double, zoom: Double = 1) -> Double {
        defer { last = (x, y, time) }
        // A touch that has not moved yet is a nib at rest.
        guard let last else { return 1 }
        let moved = hypot(x - last.x, y - last.y) * zoom
        // The end of a stroke repeats its last time; no time has passed for the ink to change.
        guard moved.isFinite, time > last.time else { return value ?? 1 }
        let dt = min(0.25, max(0.001, time - last.time))
        // Dividing by the weight seen so far keeps the first readings from looking slow.
        let a = 1 - exp(-dt / Self.speedSettle)
        speed += a * (moved / dt - speed)
        seen += a * (1 - seen)
        let target = InkShading.flow(speed: speed / seen)
        let old = value ?? target
        let follow = max(1 - exp(-moved / span), 1 - exp(-dt / Self.gathering))
        let next = old + follow * (target - old)
        value = next
        return next
    }

    /// The flow of ink written before it was saved, worked out from its times. Nil when the
    /// stroke has no usable times.
    static func reading(_ samples: [VectorInkSample], width: Double) -> [Double]? {
        guard let first = samples.first, let end = samples.last, samples.count > 1, end.time - first.time > 0.01,
              zip(samples, samples.dropFirst()).allSatisfy({ $0.time <= $1.time }) else { return nil }
        var flow = InkFlow(width: width)
        var values = samples.map { flow.next(x: $0.x, y: $0.y, time: $0.time) }
        values[0] = values[1]
        return values.map(InkShading.rounded)
    }
}

extension VectorInkStroke {
    /// Whether the stroke draws in more than one tone. Imported tips and graphite never do.
    var shades: Bool { shade != nil && brushProfile?.pen != .pencil }

    /// The tones between the lightest and darkest in `points`; nil for flat ink.
    static func toneRange(_ points: [VectorInkSample], shade: StrokeShade) -> ClosedRange<Int>? {
        var low = Int.max, high = Int.min
        for p in points {
            guard let flow = p.flow else { return nil }
            let level = shade.level(flow)
            low = min(low, level); high = max(high, level)
        }
        return low <= high ? low...high : nil
    }

    /// Part of a stroke in one tone or darker, and whether each end is cut between two samples.
    struct Run {
        var samples: [VectorInkSample] = []
        var cutStart = false, cutEnd = false
    }

    /// The parts of `points` at `level` or darker, cut exactly where the ink crosses into it.
    static func darker(_ points: [VectorInkSample], than level: Int, shade: StrokeShade, rotating: Bool) -> [Run] {
        let limit = shade.threshold(level)
        var runs: [Run] = [], run = Run()
        func close() { if !run.samples.isEmpty { runs.append(run); run = Run() } }
        for (i, p) in points.enumerated() {
            let flow = p.flow ?? 1
            if i > 0 {
                let q = points[i - 1], before = q.flow ?? 1
                if (before >= limit) != (flow >= limit) {
                    let cut = q.interpolated(to: p, (limit - before) / (flow - before), rotating: rotating)
                    run.samples.append(cut)
                    if flow < limit { run.cutEnd = true; close() } else { run.cutStart = true }
                }
            }
            if flow >= limit { run.samples.append(p) }
        }
        close()
        return runs
    }

    /// The shapes that darken `points` to `level`, all inside the stroke's own outline: `disc`
    /// gives the joins to round, as indices into `points`.
    func darken(_ points: [VectorInkSample], to level: Int, joins: [Int], polygon: ([LassoPoint]) -> Void, disc: (VectorInkSample) -> Void) {
        guard let shade else { return }
        let nib = brushProfile?.nib
        for run in Self.darker(points, than: level, shade: shade, rotating: nib?.sweepVersion == 2) {
            if let nib {
                nib.polygons(run.samples, cutStart: run.cutStart, cutEnd: run.cutEnd, polygon)
            } else {
                Self.quads(run.samples, polygon)
            }
        }
        guard nib == nil else { return }
        let limit = shade.threshold(level)
        for i in joins where (points[i].flow ?? 1) >= limit { disc(points[i]) }
    }

    /// The stroke shaded from the times it was written at, or nil when it is shaded already, has
    /// no usable times or is graphite.
    func shaded(strength: Double) -> VectorInkStroke? {
        guard shade == nil, !isTrace, brushProfile == nil || brushProfile?.pen != nil, InkShading.applies(to: brushProfile?.pen) else { return nil }
        let width = 2 * (samples.map(\.radius).max() ?? 0)
        guard let shade = StrokeShade(strength: strength, width: width),
              let flows = InkFlow.reading(samples, width: width) else { return nil }
        var copy = self
        copy.shade = shade
        for i in copy.samples.indices { copy.samples[i].flow = flows[i] }
        return copy
    }
}

extension VectorInkArtwork {
    /// Shades the strokes written before shading was kept, each with its own pen's strength, or
    /// `fallback` for pens that write flat. Returns how many changed.
    @discardableResult
    mutating func shadeOlderInk(fallback: Double = 0.6, strength: (PenKind?) -> Double) -> Int {
        var changed = 0
        for i in strokes.indices {
            let own = strength(strokes[i].brushProfile?.pen)
            guard let shaded = strokes[i].shaded(strength: own > 0.01 ? own : fallback) else { continue }
            strokes[i] = shaded
            changed += 1
        }
        return changed
    }
}
