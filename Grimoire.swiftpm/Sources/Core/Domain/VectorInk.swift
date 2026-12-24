import Foundation

// Page-space samples are the authoritative data, independent of DPI or viewport.
struct VectorInkSample: Codable, Equatable {
    var x: Double, y: Double, radius: Double
    var pressure: Double = 1, altitude: Double = .pi/2, azimuth: Double = 0, time: Double = 0
    var roll:Double? = nil
    /// How much ink flowed here, 0 to 1 (KAN-147). Nil on ink written before it was kept.
    var flow:Double? = nil
    var point: LassoPoint { LassoPoint(x:x,y:y) }
    var valid: Bool { [x,y,radius,pressure,altitude,azimuth,time].allSatisfy{$0.isFinite} && (roll?.isFinite ?? true) && radius>0 && radius<=10000 && abs(x)<=1e7 && abs(y)<=1e7 && (0...1).contains(pressure) }
    func shortestTurn(to b: Self) -> Double {
        let delta = (b.roll ?? 0) - (roll ?? 0)
        return delta.isFinite ? NibRoll.delta(delta) : 0
    }
    func interpolated(to b:Self, _ t:Double, rotating: Bool = false)->Self {
        func mix(_ a:Double,_ b:Double)->Double{a+(b-a)*t}
        let rotation: Double? = rotating ? (roll ?? 0) + shortestTurn(to: b) * t
            : ((roll == nil && b.roll == nil) ? nil : mix(roll ?? b.roll ?? 0, b.roll ?? roll ?? 0))
        let ink: Double? = (flow == nil && b.flow == nil) ? nil : mix(flow ?? b.flow ?? 1, b.flow ?? flow ?? 1)
        return Self(x:mix(x,b.x),y:mix(y,b.y),radius:mix(radius,b.radius),pressure:mix(pressure,b.pressure),altitude:mix(altitude,b.altitude),azimuth:mix(azimuth,b.azimuth),time:mix(time,b.time),roll:rotation,flow:ink)
    }
}
struct VectorInkStroke: Codable, Equatable, Identifiable {
    var id=UUID()
    var samples:[VectorInkSample]
    var rgba:[Double]
    var curveFit:Bool? = nil
    var handles:[Int:InkHandles]? = nil
    var brushProfile:VectorBrushProfile? = nil
    var spreadStrokeID: UUID? = nil
    /// When the stroke was written, to the second. Sample times count from when the iPad started,
    /// so only this says which day. Nil on ink from before it was kept, which counts as long dry.
    var written: Date? = nil
    /// How strongly the stroke shades from light to dark. Nil draws it flat.
    var shade: StrokeShade? = nil
    /// True for the faint trace the scribe's knife leaves (KAN-152). It is not read as writing.
    var scraped: Bool? = nil
    static func stamp(_ now: Date = Date()) -> Date {
        Date(timeIntervalSinceReferenceDate: now.timeIntervalSinceReferenceDate.rounded(.down))
    }
    var valid:Bool{!samples.isEmpty && samples.count<=200000 && samples.allSatisfy(\.valid) && (handles?.allSatisfy{(0..<max(0,samples.count-1)).contains($0.key) && $0.value.valid} ?? true) && rgba.count==4 && rgba.allSatisfy{$0.isFinite && (0...1).contains($0)} && (brushProfile?.nib?.valid ?? true)}
    // Each swept segment is an oriented quadrilateral; round sample discs close joins.
    // All subpaths use matching winding so overlap is filled once, not accumulated.
    func quads(_ visit:([LassoPoint])->Void) { Self.quads(renderedSamples, visit) }
    /// Outline depth, in points, that may be left unfilled at a join; well under a pixel at 600 DPI.
    static let joinTolerance = 0.01
    /// The samples whose round disc the outline needs: both ends, turns sharp enough to leave a
    /// visible notch between segments, steep width changes, and ends of skipped segments.
    /// Dense, gently curving strokes need few discs, which keeps their outline fast to fill.
    static func joinDiscs(_ p:[VectorInkSample]) -> [Int] {
        guard p.count > 2 else { return Array(p.indices) }
        var needed = [0]
        for i in 1..<(p.count - 1) {
            let ax = p[i].x - p[i-1].x, ay = p[i].y - p[i-1].y, bx = p[i+1].x - p[i].x, by = p[i+1].y - p[i].y
            let da = hypot(ax, ay), db = hypot(bx, by)
            if da <= 0.000001 || db <= 0.000001 { needed.append(i); continue }
            let cosine = max(-1, min(1, (ax * bx + ay * by) / (da * db)))
            // Depth of the notch on the outside of the turn: r(1 - cos(θ/2)).
            let notch = p[i].radius * (1 - sqrt((1 + cosine) / 2))
            let steep = abs(p[i].radius - p[i-1].radius) > 0.3 * da || abs(p[i+1].radius - p[i].radius) > 0.3 * db
            if notch > joinTolerance || steep { needed.append(i) }
        }
        needed.append(p.count - 1)
        return needed
    }
    static func quads(_ points:[VectorInkSample], _ visit:([LassoPoint])->Void) {
        for (a,b) in zip(points,points.dropFirst()) {
            let dx=b.x-a.x,dy=b.y-a.y,d=hypot(dx,dy);guard d>0.000001 else{continue}
            let nx = -dy/d, ny=dx/d
            visit([LassoPoint(x:a.x-nx*a.radius,y:a.y-ny*a.radius),LassoPoint(x:b.x-nx*b.radius,y:b.y-ny*b.radius),LassoPoint(x:b.x+nx*b.radius,y:b.y+ny*b.radius),LassoPoint(x:a.x+nx*a.radius,y:a.y+ny*a.radius)])
        }
    }
    func transformed(_ t:LassoTransform,around c:LassoPoint)->Self {
        var copy = self
        if var nib = copy.brushProfile?.nib, nib.sweepVersion != nil {
            let rotated = nib.angle + t.rotation * .pi / 180
            nib.angle = atan2(sin(rotated), cos(rotated))
            copy.brushProfile?.nib = nib
        }
        copy.samples=samples.map{ s in var p=s;let q=t.point(s.point,around:c);p.x=q.x;p.y=q.y;p.radius *= t.scale;p.azimuth += t.rotation * .pi/180;return p };copy.handles=handles?.mapValues{$0.transformed(t,around:c)};return copy
    }
}
struct VectorInkArtwork: Codable, Equatable {
    var strokes: [VectorInkStroke]
    // Older editors reject v2 instead of silently dropping the nib geometry on re-save.
    var version: Int { strokes.contains { $0.brushProfile?.nib?.sweepVersion != nil } ? 2 : 1 }

    init(strokes: [VectorInkStroke] = []) { self.strokes = strokes }

    private enum CodingKeys: CodingKey { case version, strokes }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let stored = try values.decode(Int.self, forKey: .version)
        guard stored == 1 || stored == 2 else { throw DomainError.invalid }
        strokes = try values.decode([VectorInkStroke].self, forKey: .strokes)
        guard stored == version else { throw DomainError.invalid }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(version, forKey: .version)
        try values.encode(strokes, forKey: .strokes)
    }

    /// Strokes already encoded, by id, with the stroke they were encoded from.
    typealias EncodedStrokes = [UUID: (stroke: VectorInkStroke, data: Data)]
    /// The same JSON `JSONEncoder().encode(self)` gives, but strokes unchanged since the last
    /// call are reused, so saving after each stroke encodes only what changed.
    func encoded(reusing cache: inout EncodedStrokes) -> Data? {
        let encoder = JSONEncoder()
        var data = Data("{\"version\":\(version),\"strokes\":[".utf8)
        var kept = EncodedStrokes()
        for (index, stroke) in strokes.enumerated() {
            let piece: Data
            if let cached = cache[stroke.id], cached.stroke == stroke {
                piece = cached.data
            } else {
                guard let fresh = try? encoder.encode(stroke) else { return try? encoder.encode(self) }
                piece = fresh
            }
            kept[stroke.id] = (stroke, piece)
            if index > 0 { data.append(UInt8(ascii: ",")) }
            data.append(piece)
        }
        data.append(contentsOf: Array("]}".utf8))
        cache = kept
        return data
    }
    static func decode(_ data:Data?) throws -> Self {
        guard let data,!data.isEmpty else{return Self()}
        let a=try JSONDecoder().decode(Self.self,from:data)
        guard a.strokes.allSatisfy(\.valid),Set(a.strokes.map(\.id)).count==a.strokes.count else{throw DomainError.invalid};return a
    }
    func duplicated() -> Self {
        var copy = self
        for index in copy.strokes.indices {
            copy.strokes[index].id = UUID()
            copy.strokes[index].spreadStrokeID = nil
        }
        return copy
    }
    func selected(in region: LassoRegion) -> [Int] {
        VectorBoundsIndex(strokes.map(\.spatialBounds)).candidates(region.bounds).filter { index in
            let samples = strokes[index].renderedSamples
            guard let first = samples.first else { return false }
            if samples.count == 1 {
                return region.intersectsSegment(from: first.point, to: first.point, tolerance: first.radius)
            }
            return zip(samples, samples.dropFirst()).contains { start, end in
                region.intersectsSegment(from: start.point, to: end.point, tolerance: min(start.radius, end.radius))
            }
        }
    }
    // Erase a swept circular region by splitting centerline samples. Approximate
    // partial stroke erasure; never flatten the source to pixels.
    /// Returns the ids of strokes that were cut or removed; the first piece of a cut stroke keeps its id.
    @discardableResult
    /// Erases what the path touches; `whole` removes every touched stroke entirely (E21).
    /// `leavingTraces` is for the scribe's knife: use `scrape`.
    mutating func erase(path:[LassoPoint],radius:Double,whole:Bool=false,leavingTraces:Bool=false) -> Set<UUID> {
        guard !path.isEmpty,radius.isFinite,radius>0,path.allSatisfy(\.finite) else{return []}
        var hitIDs=Set<UUID>()
        func hit(_ s:VectorInkSample)->Bool {
            let reach=radius+s.radius
            if path.count==1{return hypot(s.x-path[0].x,s.y-path[0].y)<=reach}
            for (a,b) in zip(path,path.dropFirst()) {
                let dx=b.x-a.x,dy=b.y-a.y,len=dx*dx+dy*dy
                let t=len>0 ? max(0,min(1,((s.x-a.x)*dx+(s.y-a.y)*dy)/len)):0
                if hypot(s.x-a.x-t*dx,s.y-a.y-t*dy)<=reach{return true}
            };return false
        }
        let xs=path.map(\.x),ys=path.map(\.y),minX=xs.min()!-radius,maxX=xs.max()!+radius,minY=ys.min()!-radius,maxY=ys.max()!+radius
        strokes=strokes.flatMap{ stroke -> [VectorInkStroke] in
            if leavingTraces, stroke.isTrace {return [stroke]}
            let rendered=stroke.renderedSamples
            guard let first=rendered.first else{return []}
            let sx=rendered.map(\.x),sy=rendered.map(\.y),r=rendered.map(\.radius).max() ?? 0
            guard sx.max()!+r>=minX,sx.min()!-r<=maxX,sy.max()!+r>=minY,sy.min()!-r<=maxY else{return [stroke]}
            var runs:[[VectorInkSample]]=[],run:[VectorInkSample]=[],didHit=false
            // For the knife: what was scraped, each with the run it comes before.
            var gone:[(before:Int,points:[VectorInkSample])]=[],scraping=false
            func accept(_ s:VectorInkSample){
                let isHit=hit(s)
                if leavingTraces, isHit || scraping {
                    // A trace meets the ink beside it, so it holds one point of each.
                    if !scraping {gone.append((runs.count+(run.isEmpty ? 0:1),run.last.map{[$0]} ?? []))}
                    gone[gone.count-1].points.append(s)
                }
                scraping=isHit
                if isHit{didHit=true;if !run.isEmpty{runs.append(run);run=[]}}else{run.append(s)}
            }
            accept(first)
            for (a,b) in zip(rendered,rendered.dropFirst()) {
                let steps=max(1,Int(min(4096,ceil(hypot(b.x-a.x,b.y-a.y)/max(0.25,min(2,radius/3))))))
                for i in 1...steps {accept(a.interpolated(to:b,Double(i)/Double(steps), rotating: stroke.brushProfile?.nib?.sweepVersion == 2))}
            }
            if !run.isEmpty{runs.append(run)};guard didHit else{return [stroke]};hitIDs.insert(stroke.id);if whole{return leavingTraces ? [stroke.trace(rendered)]:[]}
            // A piece shorter than the eraser is a sliver of what was erased, not writing:
            // kept, it would draw as a lone nib print, a thin dash for the Parallel pen.
            func isWriting(_ points:[VectorInkSample])->Bool {zip(points,points.dropFirst()).reduce(0.0){$0+hypot($1.1.x-$1.0.x,$1.1.y-$1.0.y)}>=radius}
            if leavingTraces {return stroke.pieces(kept:runs,scraped:gone,isWriting:isWriting)}
            runs=runs.filter(isWriting)
            return runs.enumerated().flatMap{ index,points in
                // Cap the payload of unusually large imported strokes.
                stride(from:0,to:points.count,by:199999).map{ start in
                    var copy=stroke;if index>0 || start>0 {copy.id=UUID()};copy.curveFit=false;copy.handles=nil;copy.samples=Array(points[max(0,start-1)..<min(points.count,start+199999)]);return copy
                }
            }
        }
        return hitIDs
    }
}
extension DomainLayer {
    static func vectorInk()->Self {var l=Self(name:"Vector ink",kind:.vectorInk);l.brushSize=3;return l}
    mutating func renewVectorIDs(){if kind == .vectorInk,let a=try? VectorInkArtwork.decode(payload){payload=try? JSONEncoder().encode(a.duplicated())};if kind == .vector,let data=payload,let a=try? NativeSVGArtwork.decode(data){payload=try? JSONEncoder().encode(a.duplicated())};for i in children.indices{children[i].renewVectorIDs()}}
    var representation:String {switch kind{case .vectorInk,.geometry,.text,.vector:return "Vector";case .ink:return "PencilKit";case .raster:return brushDefinition == nil ? "Raster" : "Textured";case .image:return "Image";case .group:return "Group"}}
}

// Explicit ink-only export; no rasterization, no silent mask/blend approximation.
enum VectorInkSVG {
    /// `look` is how ink is shown: its light and dark, and how dry it is.
    static func data(_ page:DomainPage,look:InkLook=InkLook())throws->Data {
        let paper=look.on(page.inkPaper).paper
        func n(_ x:Double)->String{String(format:"%.5f",locale:Locale(identifier:"en_US_POSIX"),x)}
        func point(_ p:LassoPoint)->String{"\(n(p.x)) \(n(p.y))"}
        var out="<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(n(page.width/72*25.4))mm\" height=\"\(n(page.height/72*25.4))mm\" viewBox=\"0 0 \(n(page.width)) \(n(page.height))\">\n"
        var count=0
        func emit(_ layers:[DomainLayer]) throws {
        for l in layers where l.visible && l.opacity>0 {
            if l.kind == .group {
                guard l.maskPNG==nil,l.clippedToBelow != true,(l.blendMode ?? "normal").lowercased()=="normal" else{throw DomainError.invalid}
                let t=l.transform ?? LayerTransform(),cx=page.width/2,cy=page.height/2
                guard [t.x,t.y,t.scale,t.rotation].allSatisfy(\.isFinite),t.scale>0 else{throw DomainError.invalid}
                if let mask=l.vectorMask {guard mask.valid else{throw DomainError.invalid};out += mask.svgClip(id:l.id,pageWidth:page.width,pageHeight:page.height)}
                let clip=l.vectorMask == nil ? "":" clip-path=\"url(#mask-\(l.id.uuidString))\""
                out += "<g\(clip) opacity=\"\(n(l.opacity))\" transform=\"translate(\(n(cx+t.x)) \(n(cy+t.y))) rotate(\(n(t.rotation))) scale(\(n(t.scale))) translate(\(n(-cx)) \(n(-cy)))\">\n"
                try emit(l.children);out += "</g>\n";continue
            }
            guard l.kind == .vectorInk else{continue}
            guard l.maskPNG==nil,l.clippedToBelow != true,(l.blendMode ?? "normal").lowercased()=="normal" else{throw DomainError.invalid}
            let a=try VectorInkArtwork.decode(l.payload),t=l.transform ?? LayerTransform(),cx=page.width/2,cy=page.height/2
            guard [t.x,t.y,t.scale,t.rotation].allSatisfy({$0.isFinite}),t.scale>0 else{throw DomainError.invalid}
            if let mask=l.vectorMask {guard mask.valid else{throw DomainError.invalid};out += mask.svgClip(id:l.id,pageWidth:page.width,pageHeight:page.height)}
                let clip=l.vectorMask == nil ? "":" clip-path=\"url(#mask-\(l.id.uuidString))\""
                out += "<g\(clip) opacity=\"\(n(l.opacity))\" transform=\"translate(\(n(cx+t.x)) \(n(cy+t.y))) rotate(\(n(t.rotation))) scale(\(n(t.scale))) translate(\(n(-cx)) \(n(-cy)))\">\n"
            func circle(_ s:VectorInkSample)->String{let r=n(s.radius),y=n(s.y),right=n(s.x+s.radius),left=n(s.x-s.radius);return "M \(right) \(y) A \(r) \(r) 0 1 1 \(left) \(y) A \(r) \(r) 0 1 1 \(right) \(y) Z "}
            func polygon(_ q:[LassoPoint])->String{"M "+q.map(point).joined(separator:" L ")+" Z "}
            for stroke in a.strokes {
                let rendered=stroke.renderedSamples
                var d=""
                let joins=stroke.brushProfile?.nib == nil ? VectorInkStroke.joinDiscs(rendered) : []
                if let nib=stroke.brushProfile?.nib {nib.polygons(rendered){d += polygon($0)}}
                else {VectorInkStroke.quads(rendered){d += polygon($0)}}
                for i in joins {d += circle(rendered[i])}
                func rgb(_ color:[Double])->String{color.prefix(3).map{String(Int(($0*255).rounded()))}.joined(separator:",")}
                let ink=look.ink(stroke)
                // On soft paper, the rim the ink creeps into lies under the line.
                let rim=stroke.crept(rendered,on:paper)
                let shade=stroke.shades && look.shades ? stroke.shade : nil
                let tones=shade.flatMap{VectorInkStroke.toneRange(rendered,shade:$0)}
                var base=ink[3]*(tones.flatMap{t in shade?.density(t.lowerBound)} ?? 1)
                let whole=tones.flatMap{t in shade?.color(ink,t.lowerBound)} ?? ink
                if let rim {
                    let opacity=VectorInkStroke.creepOpacities(base:base,ink:ink[3],paper:paper)
                    var edge=""
                    if let nib=rim.stroke.brushProfile?.nib {nib.polygons(rim.points){edge += polygon($0)}}
                    else {VectorInkStroke.quads(rim.points){edge += polygon($0)};for i in VectorInkStroke.joinDiscs(rim.points) {edge += circle(rim.points[i])}}
                    out += "<path fill=\"rgb(\(rgb(whole)))\" fill-opacity=\"\(n(opacity.rim))\" fill-rule=\"nonzero\" d=\"\(edge)\"/>\n"
                    base=opacity.line
                }
                out += "<path id=\"stroke-\(stroke.id.uuidString)\" fill=\"rgb(\(rgb(whole)))\" fill-opacity=\"\(n(base))\" fill-rule=\"nonzero\" d=\"\(d)\"/>\n";count += 1
                // The darker parts of the ink, each laid over the tone below it.
                if let shade, let tones, tones.upperBound > tones.lowerBound {
                    for level in (tones.lowerBound+1)...tones.upperBound {
                        var darker=""
                        stroke.darken(rendered,to:level,joins:joins,polygon:{darker += polygon($0)},disc:{darker += circle($0)})
                        if !darker.isEmpty {out += "<path fill=\"rgb(\(rgb(shade.color(ink,level))))\" fill-opacity=\"\(n(shade.overlay(level,ink:ink[3])))\" fill-rule=\"nonzero\" d=\"\(darker)\"/>\n"}
                    }
                }
            };out += "</g>\n"
        }
        };try emit(page.layers)
        guard count>0 else{throw DomainError.missing};return Data((out+"</svg>\n").utf8)
    }
}
