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
    /// Finished sections of the stroke being written, so a long stroke is not redrawn whole each frame.
    private let sections=CALayer()
    private let preview=CAShapeLayer()
    /// Where the Pencil is about to be, drawn ahead of the ink and replaced every frame.
    private let predicted=CAShapeLayer()
    private var stabilizer=InkStabilizer()
    /// The speed each sample was written at, to work its width out again when pressure is corrected.
    private var speeds:[Double]=[]
    /// Samples whose pressure the Pencil will correct, by the touch's update index.
    private var estimates:[NSNumber:Int]=[:]
    private var sectionStart=0
    private var pooled=1.0
    private var rollStart:Double?
    /// Samples per section before it is set aside as finished.
    private static let sectionLength=96

    override init(frame:CGRect){
        super.init(frame:frame);isOpaque=false;backgroundColor = .clear;isMultipleTouchEnabled=true
        layer.addSublayer(committed);layer.addSublayer(sections);layer.addSublayer(preview);layer.addSublayer(predicted)
        preview.fillRule = .nonZero;predicted.fillRule = .nonZero
    }
    required init?(coder:NSCoder){fatalError()}
    override func layoutSubviews(){super.layoutSubviews();for l in [committed,sections,preview,predicted]{l.frame=bounds}}
    func restore(_ data:Data?){guard let decoded=try? VectorInkArtwork.decode(data) else{artworkValid=false;artwork=VectorInkArtwork();rebuild();return};artworkValid=true;artwork=decoded;rebuild()}
    private func shape(_ s:VectorInkStroke)->CAShapeLayer {let l=CAShapeLayer();l.name=s.id.uuidString;l.frame=bounds;l.path=s.outline;l.fillColor=s.ink;l.fillRule = .nonZero;return l}
    private func rebuild(){CATransaction.begin();CATransaction.setDisableActions(true);committed.sublayers=artwork.strokes.map(shape);CATransaction.commit()}

    private func force(_ t:UITouch)->Double {Double(max(0,min(1,t.maximumPossibleForce>0 ? t.force/t.maximumPossibleForce:1)))}
    private func width(pressure:Double,speed:Double)->Double {
        if let pen=brushProfile?.pen {return PenFeel.radius(pen,diameter:diameter,pressure:pressure,speed:speed)}
        let gamma=UserDefaults.standard.object(forKey:"grimoire.pressureGamma") as? Double ?? 1
        return brushProfile?.radius(diameter:diameter,pressure:pressure,globalGamma:gamma) ?? max(0.05,diameter/2*(0.25+0.75*pow(pressure,max(0.25,min(4,gamma)))))
    }
    /// A sample from a touch, smoothed by `filter`; predicted touches use a copy so the real filter is untouched.
    private func sample(_ t:UITouch,filter:inout InkStabilizer,smooth:Bool=true)->(VectorInkSample,Double) {
        let p=t.preciseLocation(in:self)
        var x=Double(p.x),y=Double(p.y),pressure=force(t)
        if smooth {let out=filter.filter(x:x,y:y,pressure:pressure,time:t.timestamp);x=out.x;y=out.y;pressure=out.pressure}
        let speed=filter.speed
        var roll:Double?=nil;if #available(iOS 17.5,*){roll=Double(t.rollAngle)}
        if brushProfile?.nib?.followsRoll == true, let r=roll {let start=rollStart ?? r;rollStart=start;roll=r-start}
        let s=VectorInkSample(x:x,y:y,radius:width(pressure:pressure,speed:speed),pressure:max(0,min(1,pressure)),altitude:Double(t.altitudeAngle),azimuth:Double(t.azimuthAngle(in:self)),time:t.timestamp,roll:roll)
        return (s,speed)
    }
    /// The outline between two samples, added to `path`.
    private func addFragment(_ previous:VectorInkSample?,_ s:VectorInkSample,to path:CGMutablePath){
        if let nib=brushProfile?.nib {nib.polygons(previous.map{[$0,s]} ?? [s]){q in path.addLines(between:q.map(\.cg));path.closeSubpath()};return}
        let fragment=VectorInkStroke(samples:previous.map{[$0,s]} ?? [s],rgba:[0,0,0,1])
        fragment.quads{q in path.addLines(between:q.map(\.cg));path.closeSubpath()}
        path.move(to:CGPoint(x:s.x+s.radius,y:s.y));path.addArc(center:CGPoint(x:s.x,y:s.y),radius:CGFloat(s.radius),startAngle:0,endAngle:2 * .pi,clockwise:false);path.closeSubpath()
    }
    private func append(_ t:UITouch,smooth:Bool=true){
        if erasing {let p=t.preciseLocation(in:self);erasePath.append(LassoPoint(x:Double(p.x),y:Double(p.y)));eraseLive();return}
        guard active != nil else{return}
        let (s,speed)=sample(t,filter:&stabilizer,smooth:smooth)
        guard s.valid else{return}
        if let last=active?.samples.last, hypot(s.x-last.x,s.y-last.y)<0.015 && abs(s.radius-last.radius)<0.01{return}
        guard (active?.samples.count ?? 0)<200000 else{return}
        // Ink pools where the nib rested before it moved.
        if active?.samples.count == 1, let pen=brushProfile?.pen, let first=active?.samples.first {
            let factor=PenFeel.pooling(pen,dwell:s.time-first.time)
            if factor>1 {pooled=factor;active?.samples[0].radius*=factor;rebuildPreview()}
        }
        let previous=active?.samples.last
        active?.samples.append(s);speeds.append(speed)
        if t.estimatedPropertiesExpectingUpdates.contains(.force), let key=t.estimationUpdateIndex {estimates[key]=speeds.count-1}
        addFragment(previous,s,to:activePath)
        if speeds.count-sectionStart>=Self.sectionLength {setSectionAside()}
    }
    /// Moves the written part of the live path into a finished section.
    private func setSectionAside(){
        guard let a=active else{return}
        let finished=CAShapeLayer();finished.frame=bounds;finished.path=activePath.copy();finished.fillColor=a.ink;finished.fillRule = .nonZero
        CATransaction.begin();CATransaction.setDisableActions(true);sections.addSublayer(finished);CATransaction.commit()
        activePath=CGMutablePath();sectionStart=speeds.count-1
    }
    /// Draws the whole live stroke again, after its first samples changed.
    private func rebuildPreview(){
        guard let a=active else{return}
        CATransaction.begin();CATransaction.setDisableActions(true);sections.sublayers=nil;CATransaction.commit()
        activePath=CGMutablePath();sectionStart=0
        var previous:VectorInkSample?=nil
        for s in a.samples {addFragment(previous,s,to:activePath);previous=s}
    }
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
    private func refreshPreview(predictions:[UITouch]=[]){
        guard let a=active else{return}
        let ahead=CGMutablePath()
        if !predictions.isEmpty {
            var probe=stabilizer
            var previous=a.samples.last
            let saved=rollStart
            for t in predictions {let (s,_)=sample(t,filter:&probe);guard s.valid else{continue};addFragment(previous,s,to:ahead);previous=s}
            rollStart=saved
        }
        CATransaction.begin();CATransaction.setDisableActions(true)
        preview.path=activePath.copy();preview.fillColor=a.ink
        predicted.path=predictions.isEmpty ? nil : ahead;predicted.fillColor=a.ink
        CATransaction.commit()
    }
    override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent?){
        guard artworkValid,touch==nil,let t=touches.first(where:{$0.type == .pencil}) else{return}
        touch=t;erasePath=[];activePath=CGMutablePath();strokeStartArtwork=erasing ? artwork:nil
        stabilizer=InkStabilizer();speeds=[];estimates=[:];sectionStart=0;pooled=1;rollStart=nil
        if !erasing {var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=1;color.getRed(&r,green:&g,blue:&b,alpha:&a);active=VectorInkStroke(samples:[],rgba:[r,g,b,a*CGFloat(opacity)].map{max(0,min(1,Double($0)))},brushProfile:brushProfile)}
        append(t);refreshPreview()
    }
    override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent?){
        guard let t=touch,touches.contains(t) else{return}
        for s in event?.coalescedTouches(for:t) ?? [t]{append(s)}
        refreshPreview(predictions:erasing ? []:(event?.predictedTouches(for:t) ?? []))
    }
    /// The Pencil reports its true pressure a moment after a touch; the start of a stroke is
    /// drawn again with it, so strokes do not begin with a blob or a thin hook.
    override func touchesEstimatedPropertiesUpdated(_ touches:Set<UITouch>){
        guard active != nil else{return}
        var corrected=false
        for t in touches {
            guard let key=t.estimationUpdateIndex, let index=estimates[key], index<speeds.count, let count=active?.samples.count, index<count else{continue}
            let pressure=force(t)
            var radius=width(pressure:pressure,speed:speeds[index])
            if index==0 {radius*=pooled}
            active?.samples[index].pressure=pressure;active?.samples[index].radius=radius
            if !t.estimatedPropertiesExpectingUpdates.contains(.force) {estimates[key]=nil}
            corrected=true
        }
        if corrected {rebuildPreview();refreshPreview()}
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            append(sample)
        }
        // The line ends where the nib left the paper, not where the smoothing had reached.
        append(touch, smooth: false)

        let before = strokeStartArtwork ?? artwork
        strokeStartArtwork = nil
        var wet: VectorInkStroke?
        // Replace the live path and insert the finished path in the same frame.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if erasing {
            // Already erased and redrawn while moving; the last segment was applied in append.
        } else if var stroke = active, stroke.valid {
            if let pen = stroke.brushProfile?.pen {
                stroke.samples = PenFeel.taperEnd(stroke.samples, kind: pen)
            } else {
                stroke.curveFit = true
            }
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
    private func clear(){touch=nil;active=nil;activePath=CGMutablePath();erasePath=[];speeds=[];estimates=[:];sectionStart=0;CATransaction.begin();CATransaction.setDisableActions(true);preview.path=nil;predicted.path=nil;sections.sublayers=nil;CATransaction.commit()}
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
