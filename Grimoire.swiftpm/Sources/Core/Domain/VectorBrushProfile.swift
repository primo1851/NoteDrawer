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
    var valid:Bool { angle.isFinite && abs(angle) <= 4 * .pi && thickness.isFinite && (0.01...1).contains(thickness) }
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

    /// Polygons whose non-zero union is the stroke, each wound with positive area.
    func polygons(_ samples:[VectorInkSample], _ visit:([LassoPoint])->Void) {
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
        var previous:(LassoPoint,LassoPoint,Double,Double)?
        for s in samples {
            let e = ends(s)
            // The nib itself: a thin rectangle that keeps strokes along the nib a hairline.
            let h = max(0.05, s.radius * thickness)
            let nx = -e.3 * h, ny = e.2 * h
            emit([LassoPoint(x: e.0.x + nx, y: e.0.y + ny), LassoPoint(x: e.1.x + nx, y: e.1.y + ny),
                  LassoPoint(x: e.1.x - nx, y: e.1.y - ny), LassoPoint(x: e.0.x - nx, y: e.0.y - ny)])
            // The area the nib sweeps between two samples.
            if let p = previous { emit([p.0, p.1, e.1, e.0]) }
            previous = e
        }
    }
}
