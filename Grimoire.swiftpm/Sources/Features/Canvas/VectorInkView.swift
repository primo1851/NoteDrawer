import UIKit

extension VectorInkStroke {
    var outline:CGPath {
        let p=CGMutablePath()
        let points=renderedSamples
        if let nib=brushProfile?.nib {
            nib.polygons(points) { q in p.addLines(between:q.map(\.cg));p.closeSubpath() }
            return p
        }
        Self.quads(points) { q in p.addLines(between:q.map(\.cg));p.closeSubpath() }
        // Explicit clockwise circles, matching segment winding in page coordinates; only
        // where a join needs one, so dense strokes stay fast to fill.
        for s in Self.joinDiscs(points).map({ points[$0] }) {let center=CGPoint(x:s.x,y:s.y);p.move(to:CGPoint(x:s.x+s.radius,y:s.y));p.addArc(center:center,radius:CGFloat(s.radius),startAngle:0,endAngle:2 * .pi,clockwise:false);p.closeSubpath()}
        return p
    }
    var ink:CGColor {UIColor(red:CGFloat(rgba[0]),green:CGFloat(rgba[1]),blue:CGFloat(rgba[2]),alpha:CGFloat(rgba[3])).cgColor}
}
final class VectorInkView:UIView {
    var artwork=VectorInkArtwork()
    var changed:((Data)->Void)?
    var diameter:Double=3, opacity:Double=1
    var color=UIColor.black
    var brushProfile:VectorBrushProfile?
    var previewReset=0
    var erasing=false
    private var touch:UITouch?
    private var active:VectorInkStroke?
    private var activePath=CGMutablePath()
    private var artworkValid=true
    private var erasePath:[LassoPoint]=[]
    private var strokeStartArtwork:VectorInkArtwork?
    private let committed=CALayer()
    private let preview=CAShapeLayer()
    override init(frame:CGRect){super.init(frame:frame);isOpaque=false;backgroundColor = .clear;isMultipleTouchEnabled=true;layer.addSublayer(committed);layer.addSublayer(preview);preview.fillRule = .nonZero}
    required init?(coder:NSCoder){fatalError()}
    override func layoutSubviews(){super.layoutSubviews();committed.frame=bounds;preview.frame=bounds}
    func restore(_ data:Data?){guard let decoded=try? VectorInkArtwork.decode(data) else{artworkValid=false;artwork=VectorInkArtwork();rebuild();return};artworkValid=true;artwork=decoded;rebuild()}
    private func shape(_ s:VectorInkStroke)->CAShapeLayer {let l=CAShapeLayer();l.name=s.id.uuidString;l.frame=bounds;l.path=s.outline;l.fillColor=s.ink;l.fillRule = .nonZero;return l}
    private func rebuild(){CATransaction.begin();CATransaction.setDisableActions(true);committed.sublayers=artwork.strokes.map(shape);CATransaction.commit()}
    private func sample(_ t:UITouch)->VectorInkSample {
        let p=t.preciseLocation(in:self),pressure=Double(max(0,min(1,t.maximumPossibleForce>0 ? t.force/t.maximumPossibleForce:1)))
        let gamma=UserDefaults.standard.object(forKey:"grimoire.pressureGamma") as? Double ?? 1
        let radius=brushProfile?.radius(diameter:diameter,pressure:pressure,globalGamma:gamma) ?? max(0.05,diameter/2*(0.25+0.75*pow(pressure,max(0.25,min(4,gamma)))))
        var roll:Double?=nil;if #available(iOS 17.5,*){roll=Double(t.rollAngle)}
        return VectorInkSample(x:Double(p.x),y:Double(p.y),radius:radius,pressure:pressure,altitude:Double(t.altitudeAngle),azimuth:Double(t.azimuthAngle(in:self)),time:t.timestamp,roll:roll)
    }
    private func append(_ t:UITouch){let s=sample(t);guard s.valid else{return};if erasing {erasePath.append(s.point);eraseLive()} else if active != nil {if let last=active?.samples.last, hypot(s.x-last.x,s.y-last.y)<0.015 && abs(s.radius-last.radius)<0.01{return};guard (active?.samples.count ?? 0)<200000 else{return};let previous=active?.samples.last;active?.samples.append(s);if let nib=brushProfile?.nib {nib.polygons(previous.map{[$0,s]} ?? [s]){q in activePath.addLines(between:q.map(\.cg));activePath.closeSubpath()};return};let fragment=VectorInkStroke(samples:previous.map{[$0,s]} ?? [s],rgba:[0,0,0,1]);fragment.quads{q in activePath.addLines(between:q.map(\.cg));activePath.closeSubpath()};activePath.move(to:CGPoint(x:s.x+s.radius,y:s.y));activePath.addArc(center:CGPoint(x:s.x,y:s.y),radius:CGFloat(s.radius),startAngle:0,endAngle:2 * .pi,clockwise:false);activePath.closeSubpath()}}
    /// Erase as the Pencil moves rather than on lift: each new segment is applied at once,
    /// and only the strokes it changed are redrawn.
    private func eraseLive(){
        let recent=Array(erasePath.suffix(2))
        guard !recent.isEmpty else{return}
        let hit=artwork.erase(path:recent,radius:max(0.1,diameter/2))
        guard !hit.isEmpty else{return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        var layers:[UUID:CALayer]=[:]
        for l in committed.sublayers ?? [] { if let id=l.name.flatMap(UUID.init(uuidString:)), !hit.contains(id) { layers[id]=l } else { l.removeFromSuperlayer() } }
        committed.sublayers=artwork.strokes.map{ layers[$0.id] ?? shape($0) }
        CATransaction.commit()
    }
    private func refreshPreview(){guard let a=active else{return};CATransaction.begin();CATransaction.setDisableActions(true);preview.path=activePath.copy();preview.fillColor=a.ink;CATransaction.commit()}
    override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent?){guard artworkValid,touch==nil,let t=touches.first(where:{$0.type == .pencil}) else{return};touch=t;erasePath=[];activePath=CGMutablePath();strokeStartArtwork=erasing ? artwork:nil;if !erasing {var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=1;color.getRed(&r,green:&g,blue:&b,alpha:&a);active=VectorInkStroke(samples:[],rgba:[r,g,b,a*CGFloat(opacity)].map{max(0,min(1,Double($0)))},brushProfile:brushProfile)};append(t);refreshPreview()}
    override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent?){guard let t=touch,touches.contains(t) else{return};for s in event?.coalescedTouches(for:t) ?? [t]{append(s)};refreshPreview()}
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            append(sample)
        }

        let before = strokeStartArtwork ?? artwork
        strokeStartArtwork = nil
        var wet: VectorInkStroke?
        // Replace the live path and insert the finished path in the same frame.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if erasing {
            // Already erased and redrawn while moving; the last segment was applied in append.
        } else if var stroke = active, stroke.valid {
            stroke.curveFit = true
            artwork.strokes.append(stroke)
            committed.addSublayer(shape(stroke))
            wet = stroke
        }
        clear()
        CATransaction.commit()
        if let wet { settle(wet) }

        if before != artwork, let data = try? JSONEncoder().encode(artwork) {
            changed?(data)
        }
    }
    /// Fresh ink looks a little darker and fuller, as wet ink does, then settles as it dries.
    private func settle(_ stroke: VectorInkStroke) {
        guard UserDefaults.standard.object(forKey: "grimoire.ink.drying") as? Bool ?? true,
              stroke.rgba.count >= 4, stroke.rgba[3] > 0.6 else { return }
        let ink = stroke.rgba.map { CGFloat($0) }
        let darker = UIColor(red: ink[0] * 0.72, green: ink[1] * 0.72, blue: ink[2] * 0.72, alpha: 1).cgColor
        let wet = CAShapeLayer()
        wet.frame = bounds
        wet.path = stroke.outline
        wet.fillColor = darker
        wet.strokeColor = darker
        wet.lineWidth = 0.7
        wet.lineJoin = .round
        wet.opacity = 0
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        let steps = 8
        fade.values = (0...steps).map { InkDrying.wetness(after: InkDrying.duration * Double($0) / Double(steps)) * 0.6 }
        fade.keyTimes = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
        fade.duration = InkDrying.duration
        CATransaction.begin()
        CATransaction.setCompletionBlock { wet.removeFromSuperlayer() }
        committed.addSublayer(wet)
        wet.add(fade, forKey: "drying")
        CATransaction.commit()
    }
    override func touchesCancelled(_ touches:Set<UITouch>,with event:UIEvent?){if let t=touch,touches.contains(t){if let start=strokeStartArtwork,start != artwork{artwork=start;rebuild()};strokeStartArtwork=nil;clear()}}
    private func clear(){touch=nil;active=nil;activePath=CGMutablePath();erasePath=[];CATransaction.begin();CATransaction.setDisableActions(true);preview.path=nil;CATransaction.commit()}
    static func draw(_ a:VectorInkArtwork,in c:CGContext){for s in a.strokes{c.setFillColor(s.ink);c.addPath(s.outline);c.fillPath()}}
}

// Studio's vector mode uses the same live vector renderer as the notebook.
import SwiftUI
struct VectorBrushTestSurface:UIViewRepresentable {
    let profile:VectorBrushProfile
    let reset:Int
    func makeUIView(context:Context)->VectorInkView{let v=VectorInkView(frame:.zero);v.backgroundColor = .white;return v}
    func updateUIView(_ v:VectorInkView,context:Context){v.brushProfile=profile;v.diameter=profile.size;v.opacity=profile.opacity;if v.previewReset != reset{v.previewReset=reset;v.restore(nil)}}
}
