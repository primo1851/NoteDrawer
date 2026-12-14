import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

struct SVGCommand: Codable, Equatable {
    var op:String
    var values:[Double]
    var valid:Bool { ["M":2,"L":2,"C":6,"Q":4,"Z":0][op] == values.count && values.allSatisfy{$0.isFinite && abs($0)<=1e7} }
}
struct SVGShape: Codable, Equatable, Identifiable {
    var id=UUID()
    var commands:[SVGCommand]
    var fill:[Double]?, stroke:[Double]?
    var strokeWidth:Double=1
    var evenOdd=false
    var valid:Bool { !commands.isEmpty && commands.first?.op=="M" && commands.allSatisfy(\.valid) && [fill,stroke].compactMap{$0}.allSatisfy{$0.count==4 && $0.allSatisfy{$0.isFinite && (0...1).contains($0)}} && strokeWidth.isFinite && strokeWidth>=0 && strokeWidth<=1e5 }
}
struct NativeSVGArtwork: Codable, Equatable {
    var version=1
    var shapes:[SVGShape]
    static func decode(_ data:Data)throws->Self {let a=try JSONDecoder().decode(Self.self,from:data);guard a.version==1,!a.shapes.isEmpty,a.shapes.count<=5000,a.shapes.allSatisfy(\.valid),Set(a.shapes.map(\.id)).count==a.shapes.count else{throw DomainError.invalid};return a}
    func duplicated()->Self {var a=self;for i in a.shapes.indices{a.shapes[i].id=UUID()};return a}
    static func parse(_ data:Data,pageWidth:Double,pageHeight:Double)throws->Self {
        guard data.count<=4_000_000,pageWidth.isFinite,pageHeight.isFinite,pageWidth>0,pageHeight>0,let xml=String(data:data,encoding:.utf8),!xml.localizedCaseInsensitiveContains("<!DOCTYPE"),!xml.localizedCaseInsensitiveContains("<!ENTITY") else{throw SVGImportFailure.unsupported("File size, encoding or XML declarations")}
        let reader=SVGReader();let parser=XMLParser(data:data);parser.delegate=reader;parser.shouldResolveExternalEntities=false
        guard parser.parse(),reader.error==nil,let box=reader.box,!reader.shapes.isEmpty else{throw reader.error ?? SVGImportFailure.unsupported("Expected an SVG viewBox and supported paths")}
        let scale: Double
        if let width = reader.physicalWidth, let height = reader.physicalHeight {
            let sx = width / box[2], sy = height / box[3]
            guard abs(sx - sy) <= max(sx, sy) * 0.00001 else {
                throw SVGImportFailure.unsupported("Physical dimensions do not match the viewBox aspect ratio")
            }
            scale = (sx + sy) / 2
        } else {
            scale = 0.9 * min(pageWidth / box[2], pageHeight / box[3])
        }
        let tx = (pageWidth - box[2] * scale) / 2 - box[0] * scale
        let ty = (pageHeight - box[3] * scale) / 2 - box[1] * scale
        let a=Self(shapes:reader.shapes.map { shape in var s=shape;s.strokeWidth *= scale;s.commands=s.commands.map { command in var c=command;c.values=c.values.enumerated().map { $0.element*scale+($0.offset%2==0 ? tx:ty) };return c };return s })
        guard a.shapes.allSatisfy(\.valid) else{throw DomainError.invalid};return a
    }
}
enum SVGImportFailure: LocalizedError {case unsupported(String);var errorDescription:String?{switch self{case .unsupported(let s):return "SVG import stopped: \(s). Supported: solid-color paths and basic shapes, uniform transforms, opaque groups, and a viewBox."}}}
private final class SVGReader:NSObject,XMLParserDelegate {
    var box:[Double]?, shapes:[SVGShape]=[],error:SVGImportFailure?
    var physicalWidth: Double?
    var physicalHeight: Double?
    var depth=0,total=0
    var elementStack:[String]=[]
    var transforms:[SVGSimilarity]=[]
    var inherited:[[String:String]]=[]
    private let presentation:Set<String>=["fill","stroke","stroke-width","fill-rule","fill-opacity","stroke-opacity"]
    func fail(_ s:String,_ parser:XMLParser){error = .unsupported(s);parser.abortParsing()}
    func parser(_ parser:XMLParser,didStartElement elementName:String,namespaceURI:String?,qualifiedName:String?,attributes a:[String:String]) {
        depth += 1
        do {
            guard elementStack.last.map({$0=="svg" || $0=="g"}) ?? true else{throw SVGImportFailure.unsupported("Nested path content")};elementStack.append(elementName)
            guard depth<=32 else{throw SVGImportFailure.unsupported("Excessive nesting")}
            if depth==1,elementName=="svg" {
                guard Set(a.keys).isSubset(of:presentation.union(["xmlns","xmlns:svg","version","viewBox","width","height","id"])),let v=a["viewBox"] else{throw SVGImportFailure.unsupported("Root attributes or missing viewBox")}
                let b=try Self.tokens(v).map{try Self.number($0)};guard b.count==4,b[2]>0,b[3]>0 else{throw DomainError.invalid}
                physicalWidth = try Self.physicalPoints(a["width"])
                physicalHeight = try Self.physicalPoints(a["height"])
                box=b;transforms.append(SVGSimilarity());inherited.append(a.filter{presentation.contains($0.key)});return
            }
            guard let parent=transforms.last,let defaults=inherited.last else{throw DomainError.invalid}
            let transform=try parent.composed(SVGSimilarity.parse(a["transform"] ?? ""))
            let props=defaults.merging(a.filter{presentation.contains($0.key)}){$1}
            transforms.append(transform);inherited.append(props)
            if elementName=="g" {
                guard Set(a.keys).isSubset(of:presentation.union(["id","transform","opacity"])),try Self.unit(a["opacity"])==1 else{throw SVGImportFailure.unsupported("Group opacity or unsupported group attributes")};return
            }
            let geometryKeys:[String:Set<String>]=["path":["d"],"rect":["x","y","width","height"],"line":["x1","y1","x2","y2"],"circle":["cx","cy","r"],"ellipse":["cx","cy","rx","ry"],"polygon":["points"],"polyline":["points"]]
            guard let keys=geometryKeys[elementName],shapes.count<5000,Set(a.keys).isSubset(of:presentation.union(keys).union(["id","transform","opacity"])) else{throw SVGImportFailure.unsupported("Element or attributes: \(elementName)")}
            let commands=try Self.geometry(elementName,a);total += commands.count;guard total<=100000 else{throw SVGImportFailure.unsupported("Too many commands")}
            let opacity=try Self.unit(a["opacity"]),fo=try Self.unit(props["fill-opacity"]),so=try Self.unit(props["stroke-opacity"])
            guard ["nonzero","evenodd"].contains(props["fill-rule"] ?? "nonzero") else{throw DomainError.invalid}
            let shape=transform.apply(SVGShape(commands:commands,fill:try Self.color(props["fill"] ?? "black",alpha:opacity*fo),stroke:try Self.color(props["stroke"] ?? "none",alpha:opacity*so),strokeWidth:try Self.number(props["stroke-width"] ?? "1"),evenOdd:props["fill-rule"]=="evenodd"))
            guard opacity==1 || shape.fill==nil || shape.stroke==nil,shape.valid else{throw SVGImportFailure.unsupported("Combined fill/stroke opacity or invalid path")};shapes.append(shape)
        }catch{fail(error.localizedDescription,parser)}
    }

    private static func physicalPoints(_ attribute: String?) throws -> Double? {
        guard let value = attribute?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let pointsPerUnit: [String: Double] = ["mm": 72 / 25.4, "cm": 72 / 2.54, "in": 72, "pt": 1, "pc": 12]
        guard let multiplier = pointsPerUnit[String(value.suffix(2))] else { return nil }
        let points = try number(String(value.dropLast(2))) * multiplier
        guard points.isFinite, points > 0 else { throw DomainError.invalid }
        return points
    }
    func parser(_ parser:XMLParser,didEndElement elementName:String,namespaceURI:String?,qualifiedName:String?){depth -= 1;if !elementStack.isEmpty{elementStack.removeLast()};if !transforms.isEmpty{transforms.removeLast();inherited.removeLast()}}
    func parser(_ parser:XMLParser,foundCharacters string:String){if !string.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{fail("Unexpected text",parser)}}
    static func number(_ s:String)throws->Double {guard let n=Double(s),n.isFinite,abs(n)<=1e7 else{throw DomainError.invalid};return n}
    static func unit(_ s:String?)throws->Double{let n=try number(s ?? "1");guard (0...1).contains(n) else{throw DomainError.invalid};return n}
    static func color(_ text:String,alpha:Double)throws->[Double]? {
        let s=text.lowercased();if s=="none"{return nil};if s=="black"{return [0,0,0,alpha]};if s=="white"{return [1,1,1,alpha]}
        if s.hasPrefix("rgb("),s.hasSuffix(")") {let parts=s.dropFirst(4).dropLast().split(separator:",").map{$0.trimmingCharacters(in:.whitespaces)};let rgb=parts.compactMap{Double($0)};guard rgb.count==3,rgb.allSatisfy({$0.isFinite && (0...255).contains($0)}) else{throw DomainError.invalid};return rgb.map{$0/255}+[alpha]}
        guard s.hasPrefix("#"),[4,7].contains(s.count),let n=UInt32(s.dropFirst(),radix:16) else{throw SVGImportFailure.unsupported("Color \(text)")}
        if s.count==4{return [Double((n>>8)&15)/15,Double((n>>4)&15)/15,Double(n&15)/15,alpha]};return [Double((n>>16)&255)/255,Double((n>>8)&255)/255,Double(n&255)/255,alpha]
    }
    static func tokens(_ s:String)throws->[String]{
        let regex=try NSRegularExpression(pattern:"[A-Za-z]|[-+]?(?:[0-9]*\\.[0-9]+|[0-9]+\\.?[0-9]*)(?:[eE][-+]?[0-9]+)?")
        let ns=s as NSString;var pos=0,items:[String]=[]
        for m in regex.matches(in:s,range:NSRange(location:0,length:ns.length)){
            guard ns.substring(with:NSRange(location:pos,length:m.range.location-pos)).allSatisfy({$0.isWhitespace || $0==","}) else{throw DomainError.invalid};items.append(ns.substring(with:m.range));pos=m.range.location+m.range.length
        };guard ns.substring(from:pos).allSatisfy({$0.isWhitespace || $0==","}) else{throw DomainError.invalid};return items
    }
    static func geometry(_ name:String,_ a:[String:String])throws->[SVGCommand]{
        func n(_ k:String,_ fallback:String="0")throws->Double{try number(a[k] ?? fallback)}
        func command(_ op:String,_ v:[Double])->SVGCommand{SVGCommand(op:op,values:v)}
        switch name {
        case "path":guard let d=a["d"] else{throw DomainError.invalid};return try path(d)
        case "rect":let x=try n("x"),y=try n("y"),w=try n("width"),h=try n("height");guard w>0,h>0 else{throw DomainError.invalid};return [command("M",[x,y]),command("L",[x+w,y]),command("L",[x+w,y+h]),command("L",[x,y+h]),command("Z",[])]
        case "line":return [command("M",[try n("x1"),try n("y1")]),command("L",[try n("x2"),try n("y2")])]
        case "circle","ellipse":
            let x=try n("cx"),y=try n("cy"),rx=try n(name=="circle" ? "r":"rx"),ry=try n(name=="circle" ? "r":"ry");guard rx>0,ry>0 else{throw DomainError.invalid};let k=0.5522847498307936
            return [command("M",[x+rx,y]),command("C",[x+rx,y+k*ry,x+k*rx,y+ry,x,y+ry]),command("C",[x-k*rx,y+ry,x-rx,y+k*ry,x-rx,y]),command("C",[x-rx,y-k*ry,x-k*rx,y-ry,x,y-ry]),command("C",[x+k*rx,y-ry,x+rx,y-k*ry,x+rx,y]),command("Z",[])]
        case "polygon","polyline":let p=try tokens(a["points"] ?? "").map{try number($0)};guard p.count>=4,p.count%2==0 else{throw DomainError.invalid};var out=stride(from:0,to:p.count,by:2).map{command($0==0 ? "M":"L",[p[$0],p[$0+1]])};if name=="polygon"{out.append(command("Z",[]))};return out
        default:throw DomainError.invalid
        }
    }
    static func path(_ d:String)throws->[SVGCommand]{
        let t=try tokens(d);var i=0,op="",previousSource="",out:[SVGCommand]=[],x=0.0,y=0.0,mx=0.0,my=0.0
        while i<t.count {
            if t[i].count==1,t[i].first?.isLetter==true{op=t[i];i+=1}
            let upper=op.uppercased(),relative=op != upper
            guard let count=["M":2,"L":2,"H":1,"V":1,"C":6,"Q":4,"S":4,"T":2,"A":7,"Z":0][upper],i+count<=t.count, !out.isEmpty || upper=="M" else{throw SVGImportFailure.unsupported("Path command \(op)")}
            if upper=="Z"{out.append(SVGCommand(op:"Z",values:[]));x=mx;y=my;op="";previousSource="Z";continue}
            var v=try t[i..<i+count].map{try number($0)};i+=count
            if upper=="A"{if relative{v[5]+=x;v[6]+=y};out += try SVGArc.cubics(from:LassoPoint(x:x,y:y),values:v);x=v[5];y=v[6];previousSource="A";continue}
            if upper=="H"{v=[v[0]+(relative ? x:0),y]}else if upper=="V"{v=[x,v[0]+(relative ? y:0)]}else if relative{for j in v.indices{v[j] += j%2==0 ? x:y}}
            var canonical=(upper=="H" || upper=="V") ? "L":upper
            if upper=="S"{let previous=out.last;let reflected=(previousSource=="C" || previousSource=="S") && previous?.op=="C" ? [2*x-previous!.values[2],2*y-previous!.values[3]]:[x,y];v=reflected+v;canonical="C"}
            if upper=="T"{let previous=out.last;let reflected=(previousSource=="Q" || previousSource=="T") && previous?.op=="Q" ? [2*x-previous!.values[0],2*y-previous!.values[1]]:[x,y];v=reflected+v;canonical="Q"}
            let c=SVGCommand(op:canonical,values:v);guard c.valid else{throw DomainError.invalid};out.append(c);previousSource=upper;x=v[v.count-2];y=v[v.count-1]
            if upper=="M"{mx=x;my=y;op=relative ? "l":"L"}
        };guard !out.isEmpty else{throw DomainError.invalid};return out
    }
}

extension SVGShape {
    var controlPoints:[LassoPoint]{commands.flatMap{ c in stride(from:0,to:c.values.count,by:2).map{LassoPoint(x:c.values[$0],y:c.values[$0+1])}}}

    func intersects(_ region: LassoRegion) -> Bool {
        let filled = (fill?.last ?? 0) > 0
        let stroked = (stroke?.last ?? 0) > 0 && strokeWidth > 0
        guard filled || stroked else { return false }
        let probe = region.points[0]
        var winding = 0
        var current = LassoPoint(x: 0, y: 0)
        var start = current
        var open = false

        func edge(_ from: LassoPoint, _ to: LassoPoint, drawn: Bool = true) -> Bool {
            if filled && (from.y > probe.y) != (to.y > probe.y) {
                let crossing = from.x + (probe.y - from.y) * (to.x - from.x) / (to.y - from.y)
                if crossing > probe.x { winding += to.y > from.y ? 1 : -1 }
            }
            return (filled || (drawn && stroked)) &&
                region.intersectsSegment(from: from, to: to, tolerance: drawn && stroked ? strokeWidth / 2 : 0)
        }

        for command in commands {
            if command.op == "Z" {
                if edge(current, start) { return true }
                current = start
                open = false
                continue
            }
            let values = command.values
            let end = LassoPoint(x: values[values.count - 2], y: values[values.count - 1])
            if command.op == "M" {
                if open && edge(current, start, drawn: false) { return true }
                start = end
            } else if command.op == "L" {
                if edge(current, end) { return true }
            } else {
                let first = LassoPoint(x: values[0], y: values[1])
                let second = LassoPoint(x: values[2], y: values[3])
                var previous = current
                for step in 1...32 {
                    let t = Double(step) / 32
                    let a = current.interpolated(to: first, at: t)
                    let b = first.interpolated(to: second, at: t)
                    var point = a.interpolated(to: b, at: t)
                    if command.op == "C" {
                        let c = second.interpolated(to: end, at: t)
                        point = point.interpolated(to: b.interpolated(to: c, at: t), at: t)
                    }
                    if edge(previous, point) { return true }
                    previous = point
                }
            }
            current = end
            open = true
        }
        if open && edge(current, start, drawn: false) { return true }
        return filled && (evenOdd ? winding % 2 != 0 : winding != 0)
    }
    func transformed(_ t:LassoTransform,around center:LassoPoint)->Self {
        var s=self;s.strokeWidth *= t.scale
        s.commands=commands.map{c in var copy=c;for i in stride(from:0,to:c.values.count,by:2){let p=t.point(LassoPoint(x:c.values[i],y:c.values[i+1]),around:center);copy.values[i]=p.x;copy.values[i+1]=p.y};return copy};return s
    }
}
extension NativeSVGArtwork {
    func selected(in region: LassoRegion) -> [Int] {
        VectorBoundsIndex(shapes.map { VectorBounds($0.controlPoints, padding: $0.strokeWidth / 2) })
            .candidates(region.bounds).filter { shapes[$0].intersects(region) }
    }
    func transformed(_ indices:[Int],_ t:LassoTransform,around center:LassoPoint)throws->Self {
        guard t.valid,indices.allSatisfy({shapes.indices.contains($0)}) else{throw DomainError.invalid};var a=self;for i in Set(indices){a.shapes[i]=a.shapes[i].transformed(t,around:center)};guard a.shapes.allSatisfy(\.valid) else{throw DomainError.invalid};return a
    }
}
extension NativeSVGArtwork {
    static func pageSVG(_ page:DomainPage)throws->Data {
        func n(_ x:Double)->String{String(format:"%.5f",locale:Locale(identifier:"en_US_POSIX"),x)}
        func color(_ c:[Double]?)->String{guard let c else{return "none"};return "#"+c.prefix(3).map{String(format:"%02X",Int(($0*255).rounded()))}.joined()}
        var out="<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(n(page.width/72*25.4))mm\" height=\"\(n(page.height/72*25.4))mm\" viewBox=\"0 0 \(n(page.width)) \(n(page.height))\">\n",count=0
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
            guard l.kind == .vector else{continue}
            guard l.maskPNG==nil,l.clippedToBelow != true,(l.blendMode ?? "normal").lowercased()=="normal",let data=l.payload else{throw DomainError.invalid}
            let a=try decode(data),t=l.transform ?? LayerTransform(),cx=page.width/2,cy=page.height/2
            guard [t.x,t.y,t.scale,t.rotation].allSatisfy(\.isFinite),t.scale>0 else{throw DomainError.invalid}
            if let mask=l.vectorMask {guard mask.valid else{throw DomainError.invalid};out += mask.svgClip(id:l.id,pageWidth:page.width,pageHeight:page.height)}
                let clip=l.vectorMask == nil ? "":" clip-path=\"url(#mask-\(l.id.uuidString))\""
                out += "<g\(clip) opacity=\"\(n(l.opacity))\" transform=\"translate(\(n(cx+t.x)) \(n(cy+t.y))) rotate(\(n(t.rotation))) scale(\(n(t.scale))) translate(\(n(-cx)) \(n(-cy)))\">\n"
            for s in a.shapes {let d=s.commands.map{$0.op+" "+$0.values.map(n).joined(separator:" ")}.joined(separator:" ");out += "<path id=\"path-\(s.id.uuidString)\" d=\"\(d)\" fill=\"\(color(s.fill))\" fill-opacity=\"\(n(s.fill?[3] ?? 1))\" fill-rule=\"\(s.evenOdd ? "evenodd":"nonzero")\" stroke=\"\(color(s.stroke))\" stroke-opacity=\"\(n(s.stroke?[3] ?? 1))\" stroke-width=\"\(n(s.strokeWidth))\"/>\n";count+=1};out += "</g>\n"
        }};try emit(page.layers);guard count>0 else{throw DomainError.missing};return Data((out+"</svg>\n").utf8)
    }
}
