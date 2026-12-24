import Foundation

enum BrushRenderingMethod:String,Codable,CaseIterable {case automatic,solidVector}
// Explicit solid-ink approximation; not a conversion of shape/grain textures.
struct VectorBrushProfile:Codable,Equatable {
    var name:String
    var size:Double,opacity:Double,pressureGamma:Double,response:Double
    var pressureEnabled:Bool
    var curve:[BrushPressurePoint]?
    /// A flat nib, as on parallel and broad-edge pens. Nil draws round ink.
    var nib:VectorNib? = nil
    /// The real pen this profile behaves like; nil keeps the plain pressure pen.
    var pen:PenKind? = nil
    func radius(diameter:Double,pressure:Double,globalGamma:Double)->Double{
        let force=BrushSensors.globalPressure(Float(pressure),gamma:Float(globalGamma))
        let response=BrushSensors.pressure(force,gamma:Float(pressureGamma),curve:curve,response:Float(response),enabled:pressureEnabled)
        return max(0.05,diameter/2*Double(response))
    }
}

/// A flat nib drawn as a thin rectangle swept along the stroke, so ink is thick across the
/// nib and a hairline along it. Its length is the stroke width; thickness is a fraction of that.
struct VectorNib:Codable,Equatable {
    /// Radians, added to the Pencil's azimuth when the nib follows it.
    var angle:Double
    var followsAzimuth:Bool
    var thickness:Double
    /// Turns the nib with the Pencil's barrel, on a Pencil that reports roll.
    var followsRoll:Bool? = nil
    /// Input only. Saved samples already contain the resolved turn.
    var relativeRoll: Bool? = nil
    /// A drying nib: ink leaves fine gaps along the stroke.
    var streaks:Bool? = nil
    /// Absent on legacy strokes. Version 1 sweeps a fixed rectangle, version 2 a rotating one.
    var sweepVersion: Int? = nil
    /// The parts of the nib that carry ink when it streaks, from one end (0) to the other (1).
    static let streakBands:[(Double,Double)] = [(0,0.14),(0.19,0.41),(0.45,0.57),(0.62,0.86),(0.9,1)]
    var valid:Bool { (sweepVersion == nil || (!followsAzimuth && sweepVersion == (followsRoll == true ? 2 : 1))) && angle.isFinite && abs(angle) <= 4 * .pi && thickness.isFinite && (0.01...1).contains(thickness) }
    func direction(azimuth:Double)->Double { angle + (followsAzimuth && azimuth.isFinite ? azimuth : 0) }
    func direction(azimuth:Double, roll:Double?)->Double {
        guard followsRoll == true, let roll, roll.isFinite else { return direction(azimuth: azimuth) }
        return direction(azimuth: azimuth) + roll
    }

    /// From a tip's extent in its image: the long side gives the nib's direction. Round or
    /// square tips are not nibs.
    static func fromTip(width:Double,height:Double,offset:Double,followsAzimuth:Bool)->VectorNib? {
        guard width.isFinite, height.isFinite, width > 0, height > 0, offset.isFinite else { return nil }
        let long = max(width, height), short = min(width, height)
        let ratio = short / long
        guard ratio <= 0.5 else { return nil }
        return VectorNib(angle: (width >= height ? 0 : Double.pi / 2) + offset, followsAzimuth: followsAzimuth,
                         thickness: min(1, max(0.02, ratio)))
    }

    /// Polygons whose non-zero union is the stroke, each wound with positive area. A part of a
    /// stroke cut between two samples leaves out the nib's own print at that end, which would
    /// stand out past the line.
    func polygons(_ samples:[VectorInkSample], cutStart:Bool=false, cutEnd:Bool=false, _ visit:([LassoPoint])->Void) {
        if sweepVersion != nil {
            rectangleSweep(samples, visit)
            return
        }
        func ends(_ s:VectorInkSample)->(LassoPoint,LassoPoint,Double,Double) {
            let theta = direction(azimuth: s.azimuth, roll: s.roll), r = s.radius
            let ux = cos(theta), uy = sin(theta)
            return (LassoPoint(x: s.x - ux * r, y: s.y - uy * r), LassoPoint(x: s.x + ux * r, y: s.y + uy * r), ux, uy)
        }
        func emit(_ q:[LassoPoint]) {
            var area = 0.0
            for (a, b) in zip(q, q.dropFirst() + [q[0]]) { area += a.x * b.y - b.x * a.y }
            guard abs(area) > 1e-9 else { return }
            visit(area > 0 ? q : Array(q.reversed()))
        }
        func along(_ a:LassoPoint, _ b:LassoPoint, _ t:Double)->LassoPoint { LassoPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        let bands = streaks == true ? Self.streakBands : [(0.0, 1.0)]
        var previous:(LassoPoint,LassoPoint,Double,Double)?
        for (index, s) in samples.enumerated() {
            let e = ends(s)
            let printed = !(cutStart && index == 0) && !(cutEnd && index == samples.count - 1)
            // The nib itself: a thin rectangle that keeps strokes along the nib a hairline.
            let h = max(0.05, s.radius * thickness)
            let nx = -e.3 * h, ny = e.2 * h
            for (from, to) in bands {
                let a = along(e.0, e.1, from), b = along(e.0, e.1, to)
                if printed {
                    emit([LassoPoint(x: a.x + nx, y: a.y + ny), LassoPoint(x: b.x + nx, y: b.y + ny),
                          LassoPoint(x: b.x - nx, y: b.y - ny), LassoPoint(x: a.x - nx, y: a.y - ny)])
                }
                // The area this part of the nib sweeps between two samples.
                if let p = previous { emit([along(p.0, p.1, from), along(p.0, p.1, to), b, a]) }
            }
            previous = e
        }
    }

    /// Convex hull of consecutive rectangular prints. The two short edges carry
    /// ink even when the direction of travel is parallel to the nib.
    private func rectangleSweep(_ samples: [VectorInkSample], _ visit: ([LassoPoint]) -> Void) {
        guard let first = samples.first else { return }
        let rotating = sweepVersion == 2
        let bands = streaks == true ? Self.streakBands : [(0.0, 1.0)]
        for (start, end) in bands {
            func printAt(_ s: VectorInkSample) -> [LassoPoint] {
                let theta = direction(azimuth: s.azimuth, roll: s.roll)
                let ux = cos(theta), uy = sin(theta)
                let h = max(0.05, s.radius * thickness)
                let left = (2 * start - 1) * s.radius
                let right = (2 * end - 1) * s.radius
                func corner(_ u: Double, _ v: Double) -> LassoPoint {
                    LassoPoint(x: s.x + ux * u - uy * v, y: s.y + uy * u + ux * v)
                }
                return [corner(left, -h), corner(right, -h), corner(right, h), corner(left, h)]
            }
            var previous = printAt(first)
            if samples.count == 1 { visit(previous) }
            for (a, b) in zip(samples, samples.dropFirst()) {
                // Limit each turn to five degrees so an abrupt twist doesn't fill a counter.
                let turn = rotating ? a.shortestTurn(to: b) : 0
                let steps = max(1, Int(ceil(abs(turn) * 36 / .pi)))
                for step in 1...steps {
                    let sample = step == steps ? b : a.interpolated(to: b, Double(step) / Double(steps), rotating: true)
                    let next = printAt(sample)
                    visit(Self.hull(previous + next))
                    previous = next
                }
            }
        }
    }

    private static func hull(_ points: [LassoPoint]) -> [LassoPoint] {
        let sorted = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        var result: [LassoPoint] = []
        result.reserveCapacity(10)
        func append(_ p: LassoPoint, base: Int) {
            while result.count >= base + 2 {
                let a = result[result.count - 2], b = result[result.count - 1]
                if (b.x - a.x) * (p.y - a.y) > (b.y - a.y) * (p.x - a.x) { break }
                result.removeLast()
            }
            result.append(p)
        }
        for p in sorted { append(p, base: 0) }
        result.removeLast()
        let lower = result.count
        for p in sorted.reversed() { append(p, base: lower) }
        result.removeLast()
        return result
    }
}
