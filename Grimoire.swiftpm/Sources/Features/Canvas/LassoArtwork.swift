import UIKit
import PencilKit

extension LassoPoint {
    init(_ p:CGPoint){self.init(x:Double(p.x),y:Double(p.y))}
    var cg:CGPoint{CGPoint(x:x,y:y)}
}
extension LassoTransform {
    func affine(around c:LassoPoint)->CGAffineTransform {
        let a=rotation * .pi/180
        let m=CGFloat(scale*cos(a)), n=CGFloat(scale*sin(a))
        return CGAffineTransform(a:m,b:n,c: -n,d:m,tx:CGFloat(c.x+x)-m*CGFloat(c.x)+n*CGFloat(c.y),ty:CGFloat(c.y+y)-n*CGFloat(c.x)-m*CGFloat(c.y))
    }
}
struct LassoArtwork {
    enum Failure: LocalizedError {
        case unsupported, invalid, empty, dependent
        var errorDescription:String?{switch self{case .unsupported:return "Select a drawing or handwriting layer.";case .invalid:return "Artwork could not be decoded.";case .empty:return "No stroke centers inside the selection.";case .dependent:return "This layer contains wet paint, alpha-locked strokes or transparency erasing. Use whole-layer Transform for now."}}
    }
    enum Content {
        case basic([Dab],[Int])
        case advanced(StyledArtwork,[Int])
        case legacy([AdvancedDab],[Int])
        case ink(PKDrawing,[Int])
        case vectorInk(VectorInkArtwork,[Int])
        case svg(NativeSVGArtwork,[Int])
    }
    let content:Content
    var count:Int{switch content{case .basic(_,let i),.advanced(_,let i),.legacy(_,let i),.ink(_,let i),.vectorInk(_,let i),.svg(_,let i):return i.count}}
    init(layer:DomainLayer,region:LassoRegion)throws {
        guard let data=layer.payload,!data.isEmpty else{throw Failure.empty}
        switch layer.kind {
        case .vector:
            guard let a=try? NativeSVGArtwork.decode(data) else{throw Failure.invalid};content = .svg(a,a.selected(in:region))
        case .vectorInk:
            guard let a=try? VectorInkArtwork.decode(data) else{throw Failure.invalid};content = .vectorInk(a,a.selected(in:region))
        case .ink:
            guard let drawing=try? PKDrawing(data:data) else{throw Failure.invalid}
            let selected=drawing.strokes.indices.filter{i in
                let s=drawing.strokes[i]
                return s.path.contains{point in region.contains(LassoPoint(point.location.applying(s.transform)))}
            }
            content = .ink(drawing,selected)
        case .raster:
            if layer.brushDefinition != nil {
                if let artwork=try? JSONDecoder().decode(StyledArtwork.self,from:data) {
                    content = .advanced(artwork,try Self.select(artwork.dabs,region))
                }else if let dabs=try? JSONDecoder().decode([AdvancedDab].self,from:data){content = .legacy(dabs,try Self.select(dabs,region))}
                else{throw Failure.invalid}
            }else{
                guard let dabs=try? JSONDecoder().decode([Dab].self,from:data) else{throw Failure.invalid}
                content = .basic(dabs,dabs.indices.filter{region.contains(LassoPoint(x:Double(dabs[$0].center.x),y:Double(dabs[$0].center.y)))})
            }
        default:throw Failure.unsupported
        }
        guard count>0 else{throw Failure.empty}
    }
    private static func select(_ dabs:[AdvancedDab],_ region:LassoRegion)throws->[Int]{
        guard !dabs.contains(where:{$0.erase == true || $0.wetAmount != nil || $0.alphaLock == true}) else{throw Failure.dependent}
        return region.indices(centers:dabs.map{LassoPoint(x:Double($0.center.x),y:Double($0.center.y))},strokeIDs:dabs.map(\.strokeID))
    }
    func transformed(_ t:LassoTransform,region:LassoRegion)throws->Data {
        guard t.valid else{throw Failure.invalid}
        let c=region.center
        func move(_ p:SIMD2<Float>)->SIMD2<Float>{let q=t.point(LassoPoint(x:Double(p.x),y:Double(p.y)),around:c);return SIMD2<Float>(Float(q.x),Float(q.y))}
        func advanced(_ dabs:inout [AdvancedDab],_ indices:[Int]){
            for i in indices {dabs[i].center=move(dabs[i].center);dabs[i].radius *= Float(t.scale);dabs[i].angle += Float(t.rotation * .pi/180)}
        }
        let encoder=JSONEncoder()
        switch content {
        case .basic(var dabs,let indices):for i in indices{dabs[i].center=move(dabs[i].center);dabs[i].radius *= Float(t.scale)};return try encoder.encode(dabs)
        case .advanced(var artwork,let indices):
            let ids=Set(indices.compactMap{artwork.dabs[$0].strokeID});advanced(&artwork.dabs,indices)
            if var records=artwork.recordedStrokes{for i in records.indices where ids.contains(records[i].id){records[i].transform(t,around:c)};artwork.recordedStrokes=records};return try encoder.encode(artwork)
        case .legacy(var dabs,let indices):advanced(&dabs,indices);return try encoder.encode(dabs)
        case .svg(let a,let indices):return try encoder.encode(a.transformed(indices,t,around:c))
        case .vectorInk(var a,let indices):
            for i in indices{a.strokes[i]=a.strokes[i].transformed(t,around:c)};return try encoder.encode(a)
        case .ink(let drawing,let indices):
            var strokes=drawing.strokes;let affine=t.affine(around:c)
            for i in indices{let old=strokes[i];strokes[i]=PKStroke(ink:old.ink,path:old.path,transform:old.transform.concatenating(affine),mask:old.mask)}
            return PKDrawing(strokes:strokes).dataRepresentation()
        }
    }
}

extension LassoArtwork {
    /// The layer's payload holding only the selected artwork (`keep: true`), or everything else
    /// (`keep: false`), for Copy, Cut, Duplicate and Delete.
    func payload(keepingSelection keep: Bool) throws -> Data {
        func pick<T>(_ items: [T], _ indices: [Int]) -> [T] {
            let chosen = Set(indices)
            return items.indices.filter { chosen.contains($0) == keep }.map { items[$0] }
        }
        let encoder = JSONEncoder()
        switch content {
        case .basic(let dabs, let indices):
            return try encoder.encode(pick(dabs, indices))
        case .legacy(let dabs, let indices):
            return try encoder.encode(pick(dabs, indices))
        case .advanced(var artwork, let indices):
            let ids = Set(indices.compactMap { artwork.dabs[$0].strokeID })
            artwork.dabs = pick(artwork.dabs, indices)
            artwork.recordedStrokes = artwork.recordedStrokes?.filter { ids.contains($0.id) == keep }
            return try encoder.encode(artwork)
        case .vectorInk(var artwork, let indices):
            artwork.strokes = pick(artwork.strokes, indices)
            return try encoder.encode(artwork)
        case .svg(var artwork, let indices):
            artwork.shapes = pick(artwork.shapes, indices)
            // An SVG layer cannot be empty; nothing left means the layer is cleared.
            return artwork.shapes.isEmpty ? Data() : try encoder.encode(artwork)
        case .ink(let drawing, let indices):
            return PKDrawing(strokes: pick(drawing.strokes, indices)).dataRepresentation()
        }
    }
}
