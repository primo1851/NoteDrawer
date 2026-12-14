import Foundation

// Optional overrides retain the input samples and never modify raw Pencil positions.
struct InkHandles: Codable, Equatable {
    var x1:Double, y1:Double, x2:Double, y2:Double
    var valid:Bool {[x1,y1,x2,y2].allSatisfy{$0.isFinite && abs($0)<=1e7}}
    func transformed(_ t:LassoTransform,around c:LassoPoint)->Self {
        let a=t.point(LassoPoint(x:x1,y:y1),around:c), b=t.point(LassoPoint(x:x2,y:y2),around:c)
        return Self(x1:a.x,y1:a.y,x2:b.x,y2:b.y)
    }
}
extension VectorInkStroke {
    mutating func editHandle(segment:Int,second:Bool,point:LassoPoint)throws {
        guard samples.count>1, samples.count<40000, (0..<samples.count-1).contains(segment),point.finite else{throw DomainError.invalid}
        let c=fittedCubic(at:segment)
        var h=InkHandles(x1:c.c1.x,y1:c.c1.y,x2:c.c2.x,y2:c.c2.y)
        if second{h.x2=point.x;h.y2=point.y}else{h.x1=point.x;h.y1=point.y}
        guard h.valid else{throw DomainError.invalid}
        if handles==nil{handles=[:]};handles?[segment]=h;curveFit=true
    }
}
extension SVGShape {
    mutating func editPoint(command:Int, pair:Int,point:LassoPoint)throws {
        guard commands.indices.contains(command),pair>=0,pair<commands[command].values.count/2,point.finite,abs(point.x)<=1e7,abs(point.y)<=1e7 else{throw DomainError.invalid}
        commands[command].values[pair*2]=point.x;commands[command].values[pair*2+1]=point.y
    }
}
// Conservative bounds include every control point and the maximum stroke radius.
// Use a sorted x-axis index to prune lasso candidates before sampling curves.
struct VectorBounds: Equatable {
    var minX:Double,maxX:Double,minY:Double,maxY:Double
    init?(_ points:[LassoPoint],padding:Double=0){guard let p=points.first else{return nil};minX=p.x;maxX=p.x;minY=p.y;maxY=p.y;for q in points.dropFirst(){minX=min(minX,q.x);maxX=max(maxX,q.x);minY=min(minY,q.y);maxY=max(maxY,q.y)};minX-=padding;maxX+=padding;minY-=padding;maxY+=padding}
    func intersects(_ b:Self)->Bool{maxX>=b.minX && minX<=b.maxX && maxY>=b.minY && minY<=b.maxY}
}
struct VectorBoundsIndex {
    let entries:[(Int,VectorBounds)]
    init(_ bounds:[VectorBounds?]){entries=bounds.enumerated().compactMap{ i,b in b.map{(i,$0)}}.sorted{$0.1.minX<$1.1.minX}}
    func candidates(_ b:VectorBounds)->[Int]{entries.prefix(while:{$0.1.minX<=b.maxX}).filter{$0.1.intersects(b)}.map{$0.0}.sorted()}
}
extension VectorInkStroke {
    var spatialBounds:VectorBounds? {
        var p=samples.map(\.point)
        if curveFit == true {for c in fittedCubics{p.append(c.c1);p.append(c.c2)}}
        return VectorBounds(p,padding:samples.map(\.radius).max() ?? 0)
    }
}
