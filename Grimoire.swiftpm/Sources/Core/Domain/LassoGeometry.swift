import Foundation

struct LassoPoint: Equatable {
    var x: Double
    var y: Double
    var finite: Bool { x.isFinite && y.isFinite }

    func interpolated(to end: Self, at t: Double) -> Self {
        Self(x: x + (end.x - x) * t, y: y + (end.y - y) * t)
    }

    func distance(toSegmentFrom a: Self, to b: Self) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(x - a.x, y - a.y) }
        let t = min(1, max(0, ((x - a.x) * dx + (y - a.y) * dy) / lengthSquared))
        let nearest = a.interpolated(to: b, at: t)
        return hypot(x - nearest.x, y - nearest.y)
    }
}
struct LassoRegion: Equatable {
    let points: [LassoPoint]
    let bounds: VectorBounds
    init?(_ points: [LassoPoint]) {
        guard points.count >= 3, points.allSatisfy(\.finite), let bounds = VectorBounds(points),
              bounds.maxX - bounds.minX > 1, bounds.maxY - bounds.minY > 1 else { return nil }
        self.points = points
        self.bounds = bounds
    }
    var center: LassoPoint {
        LassoPoint(x: (bounds.minX + bounds.maxX) / 2, y: (bounds.minY + bounds.maxY) / 2)
    }
    func contains(_ p:LassoPoint)->Bool {
        guard p.finite else{return false}
        var inside=false
        for i in points.indices {
            let a=points[i], b=points[(i+1)%points.count]
            let dx=b.x-a.x,dy=b.y-a.y, len=dx*dx+dy*dy
            if len>0 {
                let t=((p.x-a.x)*dx+(p.y-a.y)*dy)/len
                if t>=0 && t<=1 && hypot(p.x-a.x-t*dx,p.y-a.y-t*dy)<0.001{return true}
            }
            if (a.y>p.y) != (b.y>p.y), p.x < a.x+(p.y-a.y)*dx/dy {inside.toggle()}
        }
        return inside
    }

    func intersectsSegment(from a: LassoPoint, to b: LassoPoint, tolerance: Double = 0) -> Bool {
        guard max(a.x, b.x) + tolerance >= bounds.minX, min(a.x, b.x) - tolerance <= bounds.maxX,
              max(a.y, b.y) + tolerance >= bounds.minY, min(a.y, b.y) - tolerance <= bounds.maxY else {
            return false
        }
        if contains(a) || contains(b) { return true }
        for index in points.indices {
            let c = points[index], d = points[(index + 1) % points.count]
            let ab = (x: b.x - a.x, y: b.y - a.y)
            let cd = (x: d.x - c.x, y: d.y - c.y)
            let determinant = ab.x * cd.y - ab.y * cd.x
            if determinant != 0 {
                let offset = (x: c.x - a.x, y: c.y - a.y)
                let t = (offset.x * cd.y - offset.y * cd.x) / determinant
                let u = (offset.x * ab.y - offset.y * ab.x) / determinant
                if (0...1).contains(t) && (0...1).contains(u) { return true }
            }
            if min(a.distance(toSegmentFrom: c, to: d), b.distance(toSegmentFrom: c, to: d),
                   c.distance(toSegmentFrom: a, to: b), d.distance(toSegmentFrom: a, to: b)) <= tolerance {
                return true
            }
        }
        return false
    }
    // Whole strokes selected by a sampled centerline touching the lasso.
    func indices(centers:[LassoPoint], strokeIDs:[UUID?])->[Int] {
        guard centers.count==strokeIDs.count else{return []}
        let hits=centers.indices.filter{contains(centers[$0])}
        let groups=Set(hits.compactMap{strokeIDs[$0]})
        let single=Set(hits)
        return centers.indices.filter{ i in strokeIDs[i].map{groups.contains($0)} ?? single.contains(i) }
    }
}
struct LassoTransform: Equatable {
    var x=0.0, y=0.0, scale=1.0, rotation=0.0
    var valid:Bool{x.isFinite && y.isFinite && scale.isFinite && rotation.isFinite && (0.1...3).contains(scale)}
    func point(_ p:LassoPoint, around c:LassoPoint)->LassoPoint {
        let a=rotation * .pi/180, dx=(p.x-c.x)*scale, dy=(p.y-c.y)*scale
        return LassoPoint(x:c.x+x+dx*cos(a)-dy*sin(a),y:c.y+y+dx*sin(a)+dy*cos(a))
    }
}
