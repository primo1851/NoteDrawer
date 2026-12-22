import Foundation

// A local, interpolating cubic fitted to confirmed input. Legacy strokes keep
// their original straight sample sweep; the raw input remains authoritative.
struct InkCubic: Equatable {
    var start: VectorInkSample, end: VectorInkSample
    var c1: LassoPoint, c2: LassoPoint
    func sample(_ t:Double)->VectorInkSample {
        let u=1-t
        var p=start.interpolated(to:end,t)
        p.x=u*u*u*start.x+3*u*u*t*c1.x+3*u*t*t*c2.x+t*t*t*end.x
        p.y=u*u*u*start.y+3*u*u*t*c1.y+3*u*t*t*c2.y+t*t*t*end.y
        return p
    }
    var lengthEstimate:Double { hypot(c1.x-start.x,c1.y-start.y)+hypot(c2.x-c1.x,c2.y-c1.y)+hypot(end.x-c2.x,end.y-c2.y) }
}
extension VectorInkStroke {
    func fittedCubic(at i:Int)->InkCubic {
        let a=samples[i], b=samples[i+1]
        if let h=handles?[i]{return InkCubic(start:a,end:b,c1:LassoPoint(x:h.x1,y:h.y1),c2:LassoPoint(x:h.x2,y:h.y2))}
        let prev=samples[max(0,i-1)], next=samples[min(samples.count-1,i+2)]
        let limit=hypot(b.x-a.x,b.y-a.y)/3
        func handle(_ x:Double,_ y:Double)->LassoPoint {let d=hypot(x,y);let f=d>0 ? min(1,limit/d):0;return LassoPoint(x:x*f,y:y*f)}
        let h1=handle((b.x-prev.x)/6,(b.y-prev.y)/6),h2=handle((next.x-a.x)/6,(next.y-a.y)/6)
        return InkCubic(start:a,end:b,c1:LassoPoint(x:a.x+h1.x,y:a.y+h1.y),c2:LassoPoint(x:b.x-h2.x,y:b.y-h2.y))
    }
    var fittedCubics:[InkCubic] {
        guard samples.count>1 else{return []}
        return (0..<samples.count-1).map{fittedCubic(at:$0)}
    }
    var renderedSamples:[VectorInkSample] {
        guard curveFit == true, samples.count>1, (samples.count>2 || handles != nil), samples.count<40000 else{return samples}
        var result=[samples[0]]
        for c in fittedCubics {
            let n=max(1,Int(min(32,ceil(c.lengthEstimate/max(0.35,min(1.5,min(c.start.radius,c.end.radius)/2))))))
            if result.count+n>200000{return samples}
            for j in 1...n{result.append(c.sample(Double(j)/Double(n)))}
        }
        return result
    }
}
extension VectorInkArtwork {
    mutating func restyle(indices:[Int],widthScale:Double?,rgba:[Double]?) throws {
        guard widthScale.map({$0.isFinite && (0.1...3).contains($0)}) ?? true, rgba.map({$0.count==4 && $0.allSatisfy{$0.isFinite && (0...1).contains($0)}}) ?? true, indices.allSatisfy({strokes.indices.contains($0)}) else{throw DomainError.invalid}
        var copy=self
        for i in Set(indices) {
            if let w=widthScale {for j in copy.strokes[i].samples.indices{copy.strokes[i].samples[j].radius *= w}}
            if let rgba {copy.strokes[i].rgba=rgba;if copy.strokes[i].isTrace {copy.strokes[i].rgba[3] *= VectorInkStroke.traceStrength}}
            guard copy.strokes[i].valid else{throw DomainError.invalid}
        }
        self=copy
    }
}
