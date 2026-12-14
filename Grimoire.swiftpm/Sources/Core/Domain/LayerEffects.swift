import Foundation

// A clipping chain uses the nearest preceding non-clipped sibling as its base.
// The base is local to the group; hidden or missing bases reveal nothing.
enum LayerBlend: String, Codable, CaseIterable {
    case normal, multiply, screen, overlay, softLight, hardLight, darken, lighten, add, colorDodge, colorBurn, difference, exclusion, hue, saturation, color, luminosity
    var title:String {switch self {case .softLight:return "Soft Light";case .hardLight:return "Hard Light";case .colorDodge:return "Color Dodge";case .colorBurn:return "Color Burn";default:return rawValue.capitalized}}
    var gpuIndex:UInt32 {UInt32(Self.allCases.firstIndex(of:self) ?? 0)}
    static func resolve(_ value:String?)->Self? {let key=(value ?? "normal").lowercased().filter{$0.isLetter};return allCases.first{$0.rawValue.lowercased()==key}}
}
struct VectorLayerMask: Codable, Equatable {
    enum Shape:String,Codable,CaseIterable {case rectangle,ellipse}
    var shape:Shape = .rectangle
    // Normalized local layer coordinates; independent of preview resolution.
    var x=0.1, y=0.1, width=0.8, height=0.8
    var valid:Bool {[x,y,width,height].allSatisfy{ $0.isFinite && (0...1).contains($0) } && width>0 && height>0 && x+width<=1.000001 && y+height<=1.000001}
}
enum LayerEffects {
    static func baseIndex(_ layers:[DomainLayer],at i:Int)->Int? {guard layers.indices.contains(i),layers[i].clippedToBelow==true,i>0 else{return nil};return (0..<i).reversed().first{layers[$0].clippedToBelow != true}}
    static func canClip(_ layers:[DomainLayer],id:UUID)->Bool {if let i=layers.firstIndex(where:{$0.id==id}){return i>0 && (0..<i).contains{layers[$0].clippedToBelow != true}};return layers.contains{canClip($0.children,id:id)}}
    static func needsComposite(_ layers:[DomainLayer])->Bool {layers.contains{$0.visible && $0.opacity>0 && ($0.clippedToBelow==true || LayerBlend.resolve($0.blendMode) != .normal || needsComposite($0.children))}}
    static func clippingBase(_ layers:[DomainLayer],id:UUID)->DomainLayer? {guard let i=layers.firstIndex(where:{$0.id==id}),let base=baseIndex(layers,at:i) else{return nil};return layers[base]}
    static func flattened(_ source:DomainLayer,png:Data)->DomainLayer {var l=DomainLayer(name:source.name+" (flattened)",kind:.image);l.id=source.id;l.payload=png;l.visible=source.visible;l.opacity=source.opacity;l.transform=source.transform;l.blendMode=source.blendMode;l.clippedToBelow=source.clippedToBelow;return l}
}

extension VectorLayerMask {
    // SVG clip geometry is emitted in the layer's local coordinate space.
    func svgClip(id:UUID,pageWidth:Double,pageHeight:Double)->String {
        func n(_ v:Double)->String{String(format:"%.5f",locale:Locale(identifier:"en_US_POSIX"),v)}
        let a=x*pageWidth,b=y*pageHeight,w=width*pageWidth,h=height*pageHeight
        let shapeXML:String
        switch shape {
        case .rectangle:shapeXML="<rect x=\"\(n(a))\" y=\"\(n(b))\" width=\"\(n(w))\" height=\"\(n(h))\"/>"
        case .ellipse:shapeXML="<ellipse cx=\"\(n(a+w/2))\" cy=\"\(n(b+h/2))\" rx=\"\(n(w/2))\" ry=\"\(n(h/2))\"/>"
        }
        return "<defs><clipPath id=\"mask-\(id.uuidString)\" clipPathUnits=\"userSpaceOnUse\">\(shapeXML)</clipPath></defs>\n"
    }
}
