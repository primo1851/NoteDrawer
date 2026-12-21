import Foundation

/// Real pens the writing pen can behave like. Each changes how width answers pressure and
/// speed, how a stroke ends, and whether ink pools where the nib rests.
enum PenKind: String, Codable, CaseIterable, Identifiable {
    /// Even width; a little pressure, no pooling. A fineliner or a ballpoint.
    case fineliner
    /// Smooth, gently pressure-sensitive; slow writing lays down a slightly wider, wetter line.
    case fountain
    /// A pointed dip nib: hairlines when light, a strong swell under pressure, pooling at rest.
    case dip
    /// A flat parallel or broad-edge nib held at a fixed angle, for blackletter and italic.
    case parallel
    /// Graphite: grainy on the paper's tooth, a little wider and darker when pressed.
    case pencil
    /// A ballpoint: a thin, almost even line that answers pressure only a little.
    case ballpoint
    /// A smooth sketching pen: tapered at both ends, and quite pressure-sensitive.
    case sketch
    /// An inking pen: a clean, bold line that swells with pressure, with crisp tapered ends.
    case inker

    var id: String { rawValue }

    var supportsSoftEnds: Bool {
        self == .dip || self == .fountain || self == .sketch || self == .inker
    }

    var name: String {
        switch self {
        case .fineliner: return "Fineliner"
        case .fountain: return "Fountain pen"
        case .dip: return "Dip pen"
        case .parallel: return "Parallel pen"
        case .pencil: return "Pencil"
        case .ballpoint: return "Ballpoint"
        case .sketch: return "Sketch pen"
        case .inker: return "Inker"
        }
    }
}

/// The physical behaviour of each pen, kept free of UIKit so the harness can check it.
enum PenFeel {
    /// Points per millimetre on the page (1 pt = 1/72 inch).
    static let pointsPerMillimetre = 72 / 25.4
    /// Parallel pen widths, in millimetres, as the pens are sold.
    static let parallelSizes: [Double] = [1.5, 2.4, 3.8, 6.0]
    /// The usual pen angle for blackletter: the nib's edge 40° up from the writing line.
    static let blackletterAngle = 40.0

    /// The profile a pen draws with. `width` is the nib's full width in points; `angle` is the
    /// pen angle in degrees for flat nibs; `followsRoll` turns the nib with the barrel of a
    /// Pencil that reports roll; `followsAzimuth` (Tilt) keeps the nib's edge square to the
    /// direction the Pencil leans instead, as a held pen turns with the hand.
    static func profile(_ kind: PenKind, width: Double, opacity: Double = 1, angle: Double = blackletterAngle,
                        followsRoll: Bool = false, relativeRoll: Bool = false, streaky: Bool = false,
                        followsAzimuth: Bool = false) -> VectorBrushProfile {
        var profile = VectorBrushProfile(name: kind.name, size: width, opacity: opacity, pressureGamma: 1, response: 1,
                                         pressureEnabled: kind != .parallel, curve: nil)
        profile.pen = kind
        if kind == .parallel {
            // Page y grows downward, so an edge rising to the right has a negative angle.
            var nib = VectorNib(angle: -angle * .pi / 180, followsAzimuth: false, thickness: 0.08)
            nib.followsRoll = followsRoll && !followsAzimuth ? true : nil
            nib.relativeRoll = followsRoll && relativeRoll && !followsAzimuth ? true : nil
            if followsAzimuth {
                // A right hand leans the Pencil down and to the right, so the edge rises to
                // the right at about 45°: the HH Parallel brushes' Clean Tilt offset.
                nib.angle = -.pi / 2
                nib.followsAzimuth = true
            }
            // A drying nib leaves fine gaps along the stroke.
            nib.streaks = streaky ? true : nil
            profile.nib = nib
        }
        return profile
    }

    /// Capture the choice once per stroke. Never re-interpret a saved brush or imported tip.
    static func continuousParallel(_ profile: VectorBrushProfile?, diameter: Double) -> VectorBrushProfile? {
        guard var pen = profile, pen.pen == .parallel, var nib = pen.nib,
              !nib.followsAzimuth, diameter.isFinite, diameter > 0 else { return profile }
        nib.sweepVersion = nib.followsRoll == true ? 2 : 1
        nib.thickness = min(1, max(nib.thickness, 0.5 * pointsPerMillimetre / diameter))
        pen.nib = nib
        return pen
    }

    /// The narrowest a Parallel hairline draws, in screen points. Thinner lines blur to a faint
    /// grey on the glass, which reads as a missing stroke start rather than fine ink.
    static let minimumHairline = 1.25

    /// Widens a fixed Parallel nib's hairline to `minimumHairline` at the zoom the stroke is
    /// written at (screen points per page point). Captured once per stroke, like
    /// `continuousParallel`; zoomed in, the nib's own hairline is already wide enough.
    static func visibleHairline(_ profile: VectorBrushProfile?, diameter: Double, zoom: Double) -> VectorBrushProfile? {
        guard var pen = profile, pen.pen == .parallel, var nib = pen.nib,
              diameter.isFinite, diameter > 0, zoom.isFinite, zoom > 0 else { return profile }
        let floor = minimumHairline / zoom / diameter
        guard nib.thickness < floor else { return profile }
        nib.thickness = min(1, floor)
        pen.nib = nib
        return pen
    }

    /// Half the line's width for one sample. `speed` is in points per second; `altitude` is the
    /// Pencil's angle to the glass in radians (π/2 upright).
    static func radius(_ kind: PenKind, diameter: Double, pressure: Double, speed: Double,
                       altitude: Double = .pi / 2) -> Double {
        let half = max(0.05, diameter / 2)
        let p = max(0, min(1, pressure.isFinite ? pressure : 1))
        let slow = 1 - max(0, min(1, (speed.isFinite ? speed : 0) / 320))
        let fast = max(0, min(1, (speed.isFinite ? speed : 0) / 700))
        switch kind {
        case .fineliner:
            return max(0.05, half * (0.88 + 0.12 * p))
        case .fountain:
            return max(0.05, half * (0.55 + 0.45 * pow(p, 0.8)) * (1 + 0.12 * slow))
        case .dip:
            return max(0.05, half * (0.06 + 0.94 * pow(p, 1.6)) * (1 - 0.18 * fast))
        case .parallel:
            return half
        case .pencil:
            // Tilted over, the side of the lead shades a broad, soft band.
            let tilt = max(0, min(1, (0.95 - (altitude.isFinite ? altitude : .pi / 2)) / 0.6))
            return max(0.05, half * (0.6 + 0.4 * p) * (1 + 2.5 * tilt))
        case .ballpoint:
            return max(0.05, half * (0.78 + 0.22 * p))
        case .sketch:
            return max(0.05, half * (0.25 + 0.75 * pow(p, 1.2)))
        case .inker:
            // Steady, like the HH Parallel reference (KAN-97): pressure moves it only from 70%.
            return max(0.05, half * (0.7 + 0.3 * pow(p, 0.9)))
        }
    }

    /// Subtle extra ink under a slow, loaded nib. Preserve fast joins and light hairlines.
    static func deposition(_ pen: PenKind, pressure: Double, speed: Double) -> Double {
        guard pen == .fountain || pen == .dip, speed.isFinite, pressure.isFinite else { return 1 }
        let load = min(1, max(0, (pressure - 0.15) / 0.7))
        let slow = min(1, max(0, 1 - speed / 260))
        return 1 + (pen == .dip ? 0.10 : 0.06) * load * slow * slow
    }

    /// The plain pen: pressure moves the width between 45% and all of it, as a soft-tipped
    /// pen does, rather than from a hairline, so ordinary writing keeps an even line.
    static func plainRadius(diameter: Double, pressure: Double, gamma: Double) -> Double {
        let p = max(0, min(1, pressure.isFinite ? pressure : 1))
        return max(0.05, diameter / 2 * (0.45 + 0.55 * pow(p, max(0.25, min(4, gamma)))))
    }

    /// How far, in points, a pen's line takes to reach full width as it lands; zero starts full.
    static func landing(_ kind: PenKind?, diameter: Double) -> Double {
        switch kind {
        case .sketch?: return diameter * 3
        default: return 0
        }
    }

    /// The share of the width a pen has `travelled` points after landing: a smooth ramp.
    static func landingFactor(_ kind: PenKind?, diameter: Double, travelled: Double, natural: Bool = false) -> Double {
        if natural, (kind == .dip || kind == .fountain), diameter > 0, travelled.isFinite {
            let t = min(1, max(0, travelled / (diameter * 1.5)))
            let start = kind == .dip ? 0.45 : 0.65
            return start + (1 - start) * t * t * (3 - 2 * t)
        }
        let reach = landing(kind, diameter: diameter)
        guard reach > 0, travelled.isFinite else { return 1 }
        let t = max(0, min(1, travelled / reach))
        return 0.2 + 0.8 * t * t * (3 - 2 * t)
    }

    /// The most the width may change per point travelled. The Pencil's force reading jitters a
    /// little; a nib's line cannot, so the edges stay smooth instead of rippling.
    static let widthSlope = 0.35

    /// `radius` held to within `widthSlope` of the previous sample's, over the distance between them.
    static func steadyRadius(_ radius: Double, after previous: VectorInkSample?, at x: Double, _ y: Double) -> Double {
        guard let previous else { return radius }
        let allowed = widthSlope * hypot(x - previous.x, y - previous.y) + 0.02
        return max(0.05, min(previous.radius + allowed, max(previous.radius - allowed, radius)))
    }

    /// How much wider the first dab is after the nib rested `dwell` seconds before moving.
    static func pooling(_ kind: PenKind, dwell: Double) -> Double {
        guard dwell.isFinite, dwell > 0.12 else { return 1 }
        let soaked = min(1, (dwell - 0.12) / 0.8)
        switch kind {
        case .dip: return 1 + 0.55 * soaked
        case .fountain: return 1 + 0.3 * soaked
        case .fineliner, .parallel, .pencil, .ballpoint, .sketch, .inker: return 1
        }
    }

    // MARK: Finished strokes

    /// How far, in points, a kept stroke may stray from what was written: well under a pixel.
    static let simplifyTolerance = 0.12

    /// The fewest samples that draw the stroke as written, within `tolerance` in position and
    /// width (and nib turn for nibs that follow the barrel). Long pages stay quick to draw.
    static func simplify(_ samples: [VectorInkSample], tolerance: Double = simplifyTolerance) -> [VectorInkSample] {
        guard samples.count > 2, tolerance > 0 else { return samples }
        func deviation(_ s: VectorInkSample, _ a: VectorInkSample, _ b: VectorInkSample) -> Double {
            let dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
            let t = length > 0 ? max(0, min(1, ((s.x - a.x) * dx + (s.y - a.y) * dy) / length)) : 0
            let distance = hypot(s.x - a.x - t * dx, s.y - a.y - t * dy)
            let width = abs(s.radius - (a.radius + (b.radius - a.radius) * t))
            var turn = 0.0
            if let r = s.roll, let ra = a.roll, let rb = b.roll { turn = abs(r - (ra + (rb - ra) * t)) * s.radius }
            // Half a tone at most, so the finished stroke keeps the live one's light and dark.
            var ink = 0.0
            if let f = s.flow, let fa = a.flow, let fb = b.flow { ink = abs(f - (fa + (fb - fa) * t)) * 2 }
            return max(distance, width, turn, ink)
        }
        var keep = [Bool](repeating: false, count: samples.count)
        keep[0] = true
        keep[samples.count - 1] = true
        var stack = [(0, samples.count - 1)]
        while let (start, end) = stack.popLast() {
            guard end > start + 1 else { continue }
            var worst = 0.0, index = start
            for i in (start + 1)..<end {
                let d = deviation(samples[i], samples[start], samples[end])
                if d > worst { worst = d; index = i }
            }
            if worst > tolerance {
                keep[index] = true
                stack.append((start, index))
                stack.append((index, end))
            }
        }
        return samples.indices.filter { keep[$0] }.map { samples[$0] }
    }

    // MARK: A dip pen's ink

    /// A full nib after resting this long: lifting the pen for a moment is the dip.
    static let redipPause = 2.0
    /// Ink a full dip lays down, as stroke area in square points.
    static let dipCapacity = 2600.0

    /// How dark a dip pen writes with `load` of its ink left (1 full, 0 dry).
    static func dipOpacity(load: Double) -> Double { 0.5 + 0.5 * max(0, min(1, load)) }
    /// A drying nib also writes a little thinner.
    static func dipWidth(load: Double) -> Double { 0.85 + 0.15 * max(0, min(1, load)) }

    /// The ink left after writing `samples`, starting from `load`.
    static func inkLeft(_ load: Double, after samples: [VectorInkSample]) -> Double {
        var area = 0.0
        for (a, b) in zip(samples, samples.dropFirst()) {
            area += hypot(b.x - a.x, b.y - a.y) * (a.radius + b.radius)
        }
        return max(0, min(1, load) - area / dipCapacity)
    }

    /// The ink at the start of a stroke: full again after a pause, otherwise what was left.
    static func inkAtStart(left: Double, pause: Double) -> Double {
        pause.isFinite && pause >= redipPause ? 1 : max(0, min(1, left))
    }

    /// A quick lift leaves a tail, as a nib does leaving the paper; a slow lift ends square.
    /// Flat nibs end on the nib's edge and are left alone.
    static func taperEnd(_ samples: [VectorInkSample], kind: PenKind, natural: Bool = false, zoom: Double = 1) -> [VectorInkSample] {
        guard kind != .parallel, kind != .fineliner, samples.count > 3 else { return samples }
        let last = samples[samples.count - 1]
        let earlier = samples[max(0, samples.count - 5)]
        let elapsed = last.time - earlier.time
        guard elapsed > 0 else { return samples }
        let soft = natural && kind.supportsSoftEnds
        let speed = hypot(last.x - earlier.x, last.y - earlier.y) / elapsed * (soft ? zoom : 1)
        guard speed > 180 else { return samples }
        let strength = min(1, (speed - 180) / 600)
        // A swell earlier in a long word should not lengthen the final hairline.
        let base = soft ? samples.suffix(12).map(\.radius).max() ?? last.radius
                        : samples.map(\.radius).max() ?? last.radius
        let tapering = kind == .dip || kind == .sketch
        let reach = base * (tapering ? 6 : 4) * strength
        guard reach > 0 else { return samples }
        var result = samples
        var travelled = 0.0
        var index = result.count - 1
        while index > 0 {
            let t = travelled / reach
            if t >= 1 { break }
            let thinnest = tapering ? 0.15 : 0.35
            let factor = soft ? 1 - (1 - thinnest) * strength * (1 - t * t * (3 - 2 * t))
                              : thinnest + (1 - thinnest) * t
            result[index].radius = max(0.05, result[index].radius * factor)
            travelled += hypot(result[index].x - result[index - 1].x, result[index].y - result[index - 1].y)
            index -= 1
        }
        return result
    }
}

/// Per-stroke state. A prediction gets a copy, never the live calibration.
struct NibRoll {
    private(set) var origin: Double?
    private var last: Double?
    private var time: Double?
    private(set) var turn = 0.0

    init(origin: Double? = nil) { self.origin = origin }

    static func delta(_ angle: Double) -> Double { atan2(sin(angle), cos(angle)) }

    mutating func resolve(_ reading: Double?, altitude: Double, at timestamp: Double) -> Double {
        guard let value = reading, value.isFinite, timestamp.isFinite,
              altitude.isFinite, altitude < 80 * .pi / 180 else {
            // Near vertical, roll is unstable. Rebase on the first reliable reading.
            if last != nil { last = nil }
            return turn
        }
        if let previous = last, let time {
            let dt = min(0.1, max(0, timestamp - time))
            let target = turn + Self.delta(value - (origin ?? previous) - turn)
            turn += (target - turn) * (1 - exp(-dt / 0.012))
        } else if time != nil {
            origin = value - turn
        } else {
            origin = origin ?? value
            turn = Self.delta(value - (origin ?? value))
        }
        last = value
        time = timestamp
        return turn
    }
}

/// Smooths the Pencil's position as it arrives: steady when slow, so lines do not wobble,
/// and quick to follow when fast, so ink does not trail the nib (a "one euro" filter). The
/// same filter runs while writing and for the stored stroke, so nothing moves on lift.
struct InkStabilizer {
    /// Smoothing when the Pencil is nearly still, in hertz; lower is steadier.
    var minimumCutoff = 3.0
    /// How quickly smoothing falls away with speed.
    var speedResponse = 0.075
    private var x: Double?, y: Double?, dx = 0.0, dy = 0.0, time = 0.0
    private var pressure: Double?
    private var raw: LassoPoint?
    private var heading: LassoPoint?
    private var directionOrigin: LassoPoint?
    var natural = false
    /// Screen points per page point, for the distance pressure is smoothed over.
    var zoom = 1.0
    /// Smooths pressure by distance moved (KAN-80): jitter while the nib creeps is calmed, and
    /// a real swell shows as soon as the nib travels. Held still, pressure still settles, slowly.
    var pressureByDistance = false
    /// Screen points over which pressure mostly catches up when smoothing by distance.
    static let pressureSpan = 2.0
    /// How long pressure takes to settle with the nib held still, smoothing by distance.
    static let stillPressureSettle = 0.06
    private var preserveCorners = false
    private var respondsToPressure = false

    static func writing(steadiness: Double, zoom: Double, pressureSensitive: Bool) -> Self {
        let strength = min(1, max(0, steadiness))
        var result = Self(minimumCutoff: 6 - 5 * strength,
                          speedResponse: (0.12 - 0.075 * strength) * zoom)
        result.zoom = zoom
        result.preserveCorners = true
        result.respondsToPressure = pressureSensitive
        return result
    }
    /// How long pressure takes to settle, in seconds.
    static let pressureSettle = 0.025

    init(minimumCutoff: Double = 3, speedResponse: Double = 0.075) {
        self.minimumCutoff = minimumCutoff
        self.speedResponse = speedResponse
    }

    private static func alpha(_ cutoff: Double, _ dt: Double) -> Double {
        let tau = 1 / (2 * .pi * cutoff)
        return 1 / (1 + tau / dt)
    }

    /// The smoothed position and pressure for a raw sample at `t` seconds.
    mutating func filter(x rawX: Double, y rawY: Double, pressure rawPressure: Double, time t: Double)
        -> (x: Double, y: Double, pressure: Double) {
        let previous = natural ? (directionOrigin ?? raw) : raw
        raw = LassoPoint(x: rawX, y: rawY)
        if natural && directionOrigin == nil { directionOrigin = raw }
        guard let px = x, let py = y, let pp = pressure else {
            x = rawX; y = rawY; pressure = rawPressure; time = t
            return (rawX, rawY, rawPressure)
        }
        let dt = max(1.0 / 480, min(0.1, t - time))
        let derivativeAlpha = Self.alpha(8, dt)
        dx += derivativeAlpha * ((rawX - px) / dt - dx)
        dy += derivativeAlpha * ((rawY - py) / dt - dy)
        let speed = hypot(dx, dy)
        var cutoff = minimumCutoff + speedResponse * speed
        if respondsToPressure { cutoff *= 1 + max(0, 1 - 4 * rawPressure) }
        var a = Self.alpha(cutoff, dt)
        if preserveCorners, let previous {
            let vx = rawX - previous.x, vy = rawY - previous.y
            let length = hypot(vx, vy)
            // Ignore sub-point wobble. Bound lag on the incoming edge too, since
            // the outgoing sample is the first evidence of a deliberate turn.
            if length * zoom >= 0.9 {
                let direction = LassoPoint(x: vx / length, y: vy / length)
                let distance = hypot(rawX - px, rawY - py) * zoom
                if distance > 0.42 { a = max(a, 1 - 0.42 / distance) }
                if let heading, heading.x * direction.x + heading.y * direction.y < 0.819152 {
                    a = 1
                }
                heading = direction
                // At high sample rates a deliberate turn spans several tiny steps.
                if natural { directionOrigin = raw }
            }
        }
        let nx = px + a * (rawX - px), ny = py + a * (rawY - py)
        // Pressure settles over about 25 ms: the sensor's jitter goes, a real swell still shows.
        let change = abs(rawPressure - pp)
        let response = natural ? min(1, max(0, (change - 0.06) / 0.35)) : 0
        let settle = Self.pressureSettle - 0.016 * response
        var weight = dt / (settle + dt)
        if pressureByDistance {
            let moved = hypot(nx - px, ny - py) * zoom
            weight = max(-expm1(-moved / Self.pressureSpan), dt / (Self.stillPressureSettle + dt))
        }
        let np = pp + weight * (rawPressure - pp)
        x = nx; y = ny; pressure = np; time = t
        return (nx, ny, np)
    }

    /// The speed the filter last saw, in points per second.
    var speed: Double { hypot(dx, dy) }
}

/// Historical inks and pigments for manuscript work: black text, red rubrics, blue and green capitals.
enum ManuscriptInk: String, CaseIterable, Identifiable {
    case ironGall = "Iron gall"
    case carbon = "Carbon black"
    case sepia = "Sepia"
    case oakGall = "Oak gall brown"
    case vermilion = "Vermilion"
    case redLead = "Red lead"
    case ultramarine = "Ultramarine"
    case verdigris = "Verdigris"
    case orpiment = "Orpiment"
    case tyrian = "Tyrian purple"

    var id: String { rawValue }

    var hex: String {
        switch self {
        case .ironGall: return "2A2733"
        case .carbon: return "1B1916"
        case .sepia: return "5C412B"
        case .oakGall: return "6B4A2E"
        case .vermilion: return "C23B22"
        case .redLead: return "D4613B"
        case .ultramarine: return "2A4A9E"
        case .verdigris: return "3E8E78"
        case .orpiment: return "D9A93A"
        case .tyrian: return "6A2450"
        }
    }
}

/// Draw a line, hold the nib still, and it straightens; moving on sets where it ends.
enum InkStraightener {
    /// How long the nib must rest before the line straightens, in seconds.
    static let hold = 0.55
    /// Movement, in points, that still counts as resting.
    static let restRadius = 2.5
    /// Lines shorter than this, in points, are left as written (about a centimetre).
    static let shortest = 30.0

    /// Whether a stroke is close enough to straight to snap: long enough, and never far from
    /// the line between its ends.
    static func isLine(_ samples: [VectorInkSample]) -> Bool {
        guard let first = samples.first, let last = samples.last else { return false }
        let dx = last.x - first.x, dy = last.y - first.y
        let length = hypot(dx, dy)
        guard length >= shortest else { return false }
        var travelled = 0.0
        for (a, b) in zip(samples, samples.dropFirst()) { travelled += hypot(b.x - a.x, b.y - a.y) }
        // A stroke that doubles back is not a line, however close it stays.
        guard travelled <= length * 1.25 else { return false }
        let allowed = max(3, length * 0.08)
        return samples.allSatisfy { abs(($0.x - first.x) * dy - ($0.y - first.y) * dx) / length <= allowed }
    }

    /// A straight stroke from the first sample to `end` (the last sample if nil), at the
    /// stroke's average width.
    static func line(_ samples: [VectorInkSample], to end: VectorInkSample? = nil) -> [VectorInkSample] {
        guard let first = samples.first, let last = end ?? samples.last else { return samples }
        let length = hypot(last.x - first.x, last.y - first.y)
        let radius = samples.map(\.radius).reduce(0, +) / Double(samples.count)
        let pressure = samples.map(\.pressure).reduce(0, +) / Double(samples.count)
        let flows = samples.compactMap(\.flow)
        let flow = flows.isEmpty ? nil : InkShading.rounded(flows.reduce(0, +) / Double(flows.count))
        let count = max(2, min(2000, Int(length / 2) + 1))
        return (0..<count).map { i in
            let t = Double(i) / Double(count - 1)
            var s = first.interpolated(to: last, t)
            s.radius = max(0.05, radius)
            s.pressure = max(0, min(1, pressure))
            s.flow = flow
            return s
        }
    }
}

/// How each pen sounds on paper: the colour of the noise, its loudness, the flutter of the
/// paper's grain, and how often the point catches a fibre.
struct WritingVoice: Hashable {
    /// Low-pass coefficient for the noise; higher is brighter.
    var grain: Float
    /// Band coefficient; higher keeps more of the scratch.
    var body: Float
    var loudness: Float
    /// Flutter of the grain, in hertz.
    var flutter: Float
    /// Catches per second at full speed: graphite crackle, a nib snagging a fibre.
    var catches: Float

    static func voice(for pen: PenKind?) -> WritingVoice {
        switch pen {
        case nil: return WritingVoice(grain: 0.32, body: 0.55, loudness: 0.22, flutter: 23, catches: 0)
        case .fineliner?: return WritingVoice(grain: 0.3, body: 0.5, loudness: 0.18, flutter: 27, catches: 0)
        case .fountain?: return WritingVoice(grain: 0.24, body: 0.5, loudness: 0.16, flutter: 19, catches: 0)
        case .dip?: return WritingVoice(grain: 0.45, body: 0.6, loudness: 0.2, flutter: 17, catches: 14)
        case .parallel?: return WritingVoice(grain: 0.2, body: 0.45, loudness: 0.18, flutter: 13, catches: 2)
        case .pencil?: return WritingVoice(grain: 0.55, body: 0.7, loudness: 0.26, flutter: 31, catches: 40)
        case .ballpoint?: return WritingVoice(grain: 0.28, body: 0.52, loudness: 0.17, flutter: 29, catches: 6)
        case .sketch?: return WritingVoice(grain: 0.26, body: 0.48, loudness: 0.15, flutter: 21, catches: 0)
        case .inker?: return WritingVoice(grain: 0.22, body: 0.46, loudness: 0.16, flutter: 15, catches: 0)
        }
    }
}

/// Finds the pressure curve for a hand from a few words written as usual: the hand's ordinary
/// pressure is placed at the middle of the range, so a pen swells only when pressed harder.
enum PressureCalibration {
    /// Readings needed before the result means anything.
    static let enough = 120
    /// The settings' choices, lightest to firmest.
    static let choices: [(name: String, gamma: Double)] = [("Very light", 0.65), ("Light", 0.8), ("Neutral", 1), ("Firm", 1.3), ("Very firm", 1.6)]

    /// The ordinary pressure of these readings (0...1): the middle of the firm part of each stroke.
    static func typical(_ forces: [Double]) -> Double? {
        let pressing = forces.filter { $0.isFinite && $0 > 0.03 && $0 <= 1 }.sorted()
        guard pressing.count >= enough else { return nil }
        return pressing[Int(Double(pressing.count - 1) * 0.6)]
    }

    /// The curve that maps the ordinary pressure to half way: pressure ^ gamma = 0.5.
    static func gamma(_ forces: [Double]) -> Double? {
        guard let typical = typical(forces), typical > 0.01, typical < 0.99 else { return nil }
        return max(0.5, min(2, log(0.5) / log(typical)))
    }

    /// The settings' name nearest a curve, for telling the writer what was found.
    static func name(for gamma: Double) -> String {
        choices.min { abs($0.gamma - gamma) < abs($1.gamma - gamma) }?.name ?? "Neutral"
    }
}

/// Local to a pen picker. Opening a saved pen should not change another window's defaults.
struct ParallelSettings: Equatable {
    var angle: Double = PenFeel.blackletterAngle
    var followsRoll = false
    var relative = false
    var streaky = false
    /// Tilt: the nib turns with the direction the Pencil leans. The angle is kept for the
    /// other modes.
    var direction = false

    static let directionKey = "grimoire.parallel.azimuth"

    func forPen(_ profile: VectorBrushProfile?) -> Self {
        guard let profile, profile.pen == .parallel, let nib = profile.nib else { return self }
        if nib.followsAzimuth {
            return Self(angle: angle, followsRoll: false, relative: false, streaky: nib.streaks == true, direction: true)
        }
        return Self(angle: (-nib.angle * 180 / .pi).rounded(), followsRoll: nib.followsRoll == true,
                    relative: nib.relativeRoll == true, streaky: nib.streaks == true)
    }
}


/// Response preferences affect new strokes only. The first profile preserves existing settings.
enum WritingResponseProfile: String, CaseIterable {
    case everyday = "Writing", lettering = "Calligraphy", sketch = "Drawing"

    struct Response: Codable, Equatable {
        var steadiness: Double
        var pressure: Double
        var corners: Bool
        var speedGain: Double = 1
        var natural: Bool? = nil
    }

    func response(in data: Data, fallback: Response) -> Response {
        if let saved = Self.saved(data)[rawValue] { return saved }
        switch self {
        case .everyday: return fallback
        case .lettering: return Response(steadiness: 0.65, pressure: fallback.pressure, corners: true)
        case .sketch: return Response(steadiness: 0.25, pressure: fallback.pressure, corners: false)
        }
    }

    private static func saved(_ data: Data) -> [String: Response] {
        (try? JSONDecoder().decode([String: Response].self, from: data)) ?? [:]
    }

    func saving(_ response: Response, in data: Data) -> Data {
        var values = Self.saved(data)
        values[rawValue] = response
        return (try? JSONEncoder().encode(values)) ?? data
    }
}
