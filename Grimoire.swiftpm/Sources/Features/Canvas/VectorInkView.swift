import UIKit

extension VectorInkStroke {
    var outline:CGPath { swept(renderedSamples) }
    private func swept(_ points:[VectorInkSample])->CGPath {
        let p=CGMutablePath()
        if let nib=brushProfile?.nib {
            nib.polygons(points) { q in p.addLines(between:q.map(\.cg));p.closeSubpath() }
            return p
        }
        Self.quads(points) { q in p.addLines(between:q.map(\.cg));p.closeSubpath() }
        // Explicit clockwise circles, matching segment winding in page coordinates; only
        // where a join needs one, so dense strokes stay fast to fill.
        for s in Self.joinDiscs(points).map({ points[$0] }) {p.addDisc(s)}
        return p
    }
    var ink:CGColor {Self.color(rgba,opacity:rgba[3])}
    /// `rgb` is a red, green and blue; anything after them is ignored.
    static func color(_ rgb:[Double],opacity:Double)->CGColor {UIColor(red:CGFloat(rgb[0]),green:CGFloat(rgb[1]),blue:CGFloat(rgb[2]),alpha:CGFloat(opacity)).cgColor}

    /// One tone of a stroke: an area, its color, and how strongly the color fills it.
    struct Tone {
        var path:CGPath
        var rgb:[Double]
        var opacity:Double
        /// Which of the stroke's tones it is; nil for flat ink.
        var level:Int?
        /// The faint rim under the line where paper lets ink creep.
        var isRim=false
        var color:CGColor {VectorInkStroke.color(rgb,opacity:opacity)}
    }
    /// What to fill, in order, to draw the stroke: any rim, its whole outline in its lightest tone,
    /// then each darker part over it (KAN-147). Flat ink on crisp paper is the outline alone.
    func tones(_ look:InkLook)->[Tone] {
        let points=renderedSamples
        let ink=look.ink(self)
        func line(_ base:Tone)->[Tone] {
            // On soft paper, the rim the ink creeps into lies under the line (KAN-151).
            guard let rim=crept(points,on:look.paper) else {return [base]}
            let opacity=Self.creepOpacities(base:base.opacity,ink:ink[3],paper:look.paper)
            var edge=base, over=base
            edge.path=rim.stroke.swept(rim.points);edge.opacity=opacity.rim;edge.isRim=true
            over.opacity=opacity.line
            return [edge,over]
        }
        guard look.shades, shades, let shade, let range=Self.toneRange(points,shade:shade) else {return line(Tone(path:swept(points),rgb:ink,opacity:ink[3]))}
        var result=line(Tone(path:swept(points),rgb:shade.color(ink,range.lowerBound),opacity:ink[3]*shade.density(range.lowerBound),level:range.lowerBound))
        guard range.upperBound>range.lowerBound else {return result}
        let joins=brushProfile?.nib == nil ? Self.joinDiscs(points) : []
        for level in (range.lowerBound+1)...range.upperBound {
            result.append(Tone(path:darkerPath(points,to:level,joins:joins),rgb:shade.color(ink,level),opacity:shade.overlay(level,ink:ink[3]),level:level))
        }
        return result
    }
    func darkerPath(_ points:[VectorInkSample],to level:Int,joins:[Int])->CGMutablePath {
        let p=CGMutablePath()
        darken(points,to:level,joins:joins,polygon:{q in p.addLines(between:q.map(\.cg));p.closeSubpath()},disc:{p.addDisc($0)})
        return p
    }
}
extension CGMutablePath {
    /// The round print of a nib at a sample, wound like the outline's other parts.
    func addDisc(_ s:VectorInkSample){move(to:CGPoint(x:s.x+s.radius,y:s.y));addArc(center:CGPoint(x:s.x,y:s.y),radius:CGFloat(s.radius),startAngle:0,endAngle:2 * .pi,clockwise:false);closeSubpath()}
}
extension InkLook {
    /// A look for one drawing, such as an export, in place of the settings'.
    @MainActor private static var forced:InkLook?
    /// Set when ink that is still drying is drawn, so that a kept picture of it is not kept too long.
    @MainActor static var drewWetInk=false
    /// The look ink is drawn with now.
    @MainActor static var current:InkLook {
        (forced ?? .chosen(calm:UserDefaults.standard.bool(forKey:ReleaseAppearance.calmKey),highContrast:UIAccessibility.isDarkerSystemColorsEnabled)).on(drawnPaper)
    }
    /// The paper of the page being drawn, for as long as it takes.
    @MainActor private static var drawnPaper=PaperFinish.smooth
    /// Draws on this page's paper, then goes back.
    @MainActor static func onPaper<T>(of page:DomainPage,_ body:()->T)->T {
        let before=drawnPaper
        drawnPaper=page.inkPaper
        defer {drawnPaper=before}
        return body()
    }
    /// Draws with this look, then goes back.
    @MainActor func drawing<T>(_ body:()->T)->T {
        let before=Self.forced
        Self.forced=self
        defer {Self.forced=before}
        return body()
    }
}
/// Graphite on the paper's tooth: a fixed speckled tile in the ink's colour. Fixed to the page,
/// as paper grain is, so strokes that cross share the same tooth.
enum PencilGrain {
    private static var tiles:[String:CGColor]=[:]
    static func color(_ rgba:[Double])->CGColor {
        let key=rgba.prefix(3).map{String(Int(($0*255).rounded()))}.joined(separator:",")
        if let tile=tiles[key] {return tile}
        let size=96
        var bytes=[UInt8](repeating:0,count:size*size*4)
        var seed:UInt64=0x9E3779B97F4A7C15
        func next()->Double {seed ^= seed<<13;seed ^= seed>>7;seed ^= seed<<17;return Double(seed%10000)/10000}
        let r=rgba.count>2 ? rgba[0]:0, g=rgba.count>2 ? rgba[1]:0, b=rgba.count>2 ? rgba[2]:0
        for i in 0..<(size*size) {
            // Most of the tooth takes graphite; some pits stay pale.
            let tooth=next()
            let alpha=tooth<0.18 ? 0.25+tooth : 0.72+0.28*next()
            bytes[i*4]=UInt8(r*alpha*255);bytes[i*4+1]=UInt8(g*alpha*255);bytes[i*4+2]=UInt8(b*alpha*255);bytes[i*4+3]=UInt8(alpha*255)
        }
        let made:CGColor=bytes.withUnsafeMutableBytes { raw in
            guard let context=CGContext(data:raw.baseAddress,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
                  let image=context.makeImage() else {return UIColor(red:r,green:g,blue:b,alpha:0.85).cgColor}
            return UIColor(patternImage:UIImage(cgImage:image,scale:2,orientation:.up)).cgColor
        }
        tiles[key]=made
        return made
    }
}

final class VectorInkView:UIView {
    var artwork=VectorInkArtwork()
    var changed:((Data)->Void)?
    /// Circle and hold to select (KAN-22): the loop's stroke and the selection it makes. The
    /// workspace removes the stroke in the loop's own undo step and opens the lasso with it.
    var circleSelected:((UUID, LassoRegion)->Void)?
    /// Whether anything takes the selection here; a book's margin canvas, for one, does not.
    var allowsCircleSelect:(()->Bool)?
    private var loopCandidate: CircleSelect.Candidate?
    private var loopHold: (candidate: CircleSelect.Candidate, start: LassoPoint, timer: Timer)?
    private lazy var loopHint: CAShapeLayer = {
        let hint = CAShapeLayer()
        hint.fillColor = UIColor.tintColor.withAlphaComponent(0.06).cgColor
        hint.strokeColor = UIColor.tintColor.cgColor
        hint.lineWidth = 1.5
        hint.lineDashPattern = [6, 4]
        self.layer.addSublayer(hint)
        return hint
    }()
    var diameter:Double=3, opacity:Double=1
    var color=UIColor.black
    var brushProfile:VectorBrushProfile?
    var previewReset=0
    var testSession: BarrelSession?
    private var keepLiveOutline = false
    /// Continuous scrolling (KAN-21): the gap to the next page in this page's points, the next
    /// page's points per point of this one, and where the part written onto it goes. Nil elsewhere.
    var pageBreak: (gap: Double, scale: Double, carry: ([VectorInkStroke]) -> Void)?
    /// The pen's own pressure curve (KAN-80), read once as each stroke starts.
    private var strokeCurve: [BrushPressurePoint]?
    var erasing=false
    /// Erase with the scribe's knife, which leaves a faint trace of the ink (KAN-152).
    var knife=false
    private var touch:UITouch?
    private var active:VectorInkStroke?
    private var activePath=CGMutablePath()
    private var artworkValid=true
    private var erasePath:[LassoPoint]=[]
    private var strokeStartArtwork:VectorInkArtwork?
    private let committed=CALayer()
    /// Finished sections of the stroke being written, so a long stroke is not redrawn whole each frame.
    private let sections=CALayer()
    /// The stroke being written: its sections, the live path and the prediction.
    private let live=CALayer()
    /// The live stroke's whole outline in its lightest tone, under the darker parts in `tones`.
    private let liveBase=CALayer()
    /// The darker parts of a stroke that shades (KAN-147), one per tone, lightest first. Each has
    /// its finished sections and the part still being written, as the outline has.
    private struct LiveTone {
        var level:Int
        let layer=CALayer()
        let preview=CAShapeLayer()
        var path=CGMutablePath()
    }
    private var tones:[LiveTone]=[]
    private var flow=InkFlow()
    /// The lightest tone the live stroke has reached.
    private var lightest=0
    /// How ink is shown: settings, Calm mode and Increase Contrast can change it while a page is open.
    var look=InkLook.current {
        didSet {
            guard look != drawnLook, !writing else {return}
            // Time alone changes only the ink that is still drying, and only its color.
            if let drawnLook, look.settings == drawnLook.settings {dryFurther()} else {rebuild()}
        }
    }
    /// The look the finished strokes were last drawn with.
    private var drawnLook:InkLook?
    private var dryingTimer:Timer?
    /// The stroke being written, in the color it goes on in.
    private var liveColor:[Double]=[0,0,0,1]
    /// Grain the live stroke shows through when writing with the pencil.
    private let liveGrain=CALayer()
    /// Pencil strokes, one grain layer per colour masked by its strokes.
    private let pencils=CALayer()
    private var pencilGroups:[String:CALayer]=[:]
    /// A dip pen's ink, shared by every page: it runs down as you write and fills on a pause.
    private static var dipInk=1.0
    private static var dipLifted=0.0
    private let preview=CAShapeLayer()
    /// Where the Pencil is about to be, drawn ahead of the ink and replaced every frame.
    private let predicted=CAShapeLayer()
    private var stabilizer=InkStabilizer()
    private var strokeZoom = 1.0
    // Freeze the response for one stroke, including predictions and late pressure corrections.
    private var speedScale = 1.0
    private var strokeGamma = 1.0
    private var naturalFlow = false
    private var consumesDipInk = false
    private var dipWidthScale = 1.0
    /// The speed each sample was written at, to work its width out again when pressure is corrected.
    private var speeds:[Double]=[]
    /// How far the nib had travelled at each sample, for pens whose line tapers in as it lands.
    private var travels:[Double]=[]
    /// Samples whose pressure the Pencil will correct, by the touch's update index.
    private var estimates:[NSNumber:Int]=[:]
    private var sectionStart=0
    private var pooled=1.0
    private var barrel: BarrelSession?
    private var rotation = NibRoll()
    private var rollHistory: [(before: NibRoll, raw: Double?)] = []

    private func rollReading(_ touch: UITouch) -> Double? {
        if #available(iOS 17.5, *) { return Double(touch.rollAngle) }
        return nil
    }

    /// One Pencil reading. Real touches and verification scripts (KAN-99) both arrive as these,
    /// so a script writes through exactly the code a Pencil does.
    struct PenInput {
        var location: CGPoint
        /// 0 to 1.
        var force: Double
        var altitude: Double
        var azimuth: Double
        var roll: Double?
        var timestamp: TimeInterval
        /// Readings the Pencil will correct shortly, and the key it will correct them under.
        var pending: UITouch.Properties = []
        var updateIndex: NSNumber?
    }
    private func input(_ t: UITouch) -> PenInput {
        PenInput(location: t.preciseLocation(in: self), force: force(t), altitude: Double(t.altitudeAngle),
                 azimuth: Double(t.azimuthAngle(in: self)), roll: rollReading(t), timestamp: t.timestamp,
                 pending: t.estimatedPropertiesExpectingUpdates, updateIndex: t.estimationUpdateIndex)
    }
    /// A stroke is under way: from a real Pencil, or from a verification script.
    private var scripted = false
    private var writing: Bool { touch != nil || scripted }

    private func publishRotation() {
        barrel?.contactTurn = rotation.turn
        if active?.brushProfile?.nib?.relativeRoll != true { barrel?.origin = rotation.origin }
    }
    /// Hold to straighten: the timer, where the nib came to rest, and the stroke as written.
    private var predictsStroke = true
    private var detectsHold = true
    private var holdTimer:Timer?
    private var restingAt:CGPoint?
    private var straightSource:[VectorInkSample]?
    /// The eraser removes whole strokes rather than the part it touches (E21).
    static var eraseWhole:Bool {UserDefaults.standard.bool(forKey:"grimoire.eraser.whole")}
    static var holdToStraighten:Bool {UserDefaults.standard.object(forKey:"grimoire.ink.holdToStraighten") as? Bool ?? true}
    /// Companion pad holds (E20): every stroke is a straight line from where the nib landed, or
    /// the Pencil moves the page and leaves no ink, while a finger holds the button.
    static var drawStraight=false
    static var pencilMovesPage=false
    /// Samples per section before it is set aside as finished.
    private static let sectionLength=96

    override init(frame:CGRect){
        super.init(frame:frame);isOpaque=false;backgroundColor = .clear;isMultipleTouchEnabled=true
        layer.addSublayer(committed);layer.addSublayer(pencils);layer.addSublayer(live);layer.addSublayer(liveGrain)
        live.addSublayer(liveBase);liveBase.addSublayer(sections);liveBase.addSublayer(preview);liveBase.addSublayer(predicted)
        liveGrain.isHidden=true
        preview.fillRule = .nonZero;predicted.fillRule = .nonZero
        NotificationCenter.default.addObserver(self,selector:#selector(lookChanged),name:UIAccessibility.darkerSystemColorsStatusDidChangeNotification,object:nil)
    }
    @objc private func lookChanged(){refreshLook()}
    /// The look of this moment, on the same paper.
    private func refreshLook(){look=InkLook.current.on(look.paper)}
    required init?(coder:NSCoder){fatalError()}
    override func layoutSubviews(){
        super.layoutSubviews()
        for l in [committed,pencils,live,liveGrain,liveBase,sections,preview,predicted]{l.frame=bounds}
        for g in pencilGroups.values {g.frame=bounds;g.mask?.frame=bounds;for m in g.mask?.sublayers ?? [] {m.frame=bounds}}
    }
    func restore(_ data:Data?){guard let decoded=try? VectorInkArtwork.decode(data) else{artworkValid=false;artwork=VectorInkArtwork();rebuild();return};artworkValid=true;artwork=decoded;rebuild()}
    private func shape(_ s:VectorInkStroke)->CAShapeLayer {
        var parts=s.tones(look)
        let whole=parts.removeFirst()
        let l=filled(whole.path,whole.color)
        l.name=s.id.uuidString
        l.setValue(whole.level,forKey:Self.toneKey)
        l.setValue(whole.isRim,forKey:Self.rimKey)
        for part in parts {
            let layer=filled(part.path,part.color)
            layer.setValue(part.level,forKey:Self.toneKey)
            l.addSublayer(layer)
        }
        return l
    }
    private static let toneKey="grimoireTone",rimKey="grimoireRim"
    /// The layer that fills a finished stroke's own line. On soft paper the rim lies below it.
    private func lineLayer(of drawn:CAShapeLayer)->CAShapeLayer {
        guard drawn.value(forKey:Self.rimKey) as? Bool == true, let line=drawn.sublayers?.first as? CAShapeLayer else {return drawn}
        return line
    }
    /// Gives a finished stroke the color its ink has now, keeping its paths.
    private func recolor(_ drawn:CALayer,_ s:VectorInkStroke){
        let ink=look.ink(s)
        for case let part as CAShapeLayer in [drawn]+(drawn.sublayers ?? []) {
            let level=part.value(forKey:Self.toneKey) as? Int
            let rgb=level.flatMap {tone in s.shade?.color(ink,tone)} ?? ink
            part.fillColor=VectorInkStroke.color(rgb,opacity:Double(part.fillColor?.alpha ?? 1))
        }
    }
    private func filled(_ path:CGPath?,_ color:CGColor)->CAShapeLayer {let l=CAShapeLayer();l.frame=bounds;l.path=path;l.fillColor=color;l.fillRule = .nonZero;return l}
    private static func isPencil(_ s:VectorInkStroke)->Bool {s.brushProfile?.pen == .pencil}
    /// Puts a finished stroke where it draws: pencil strokes mask their colour's grain.
    @discardableResult private func place(_ s: VectorInkStroke) -> CAShapeLayer {
        let layer = shape(s)
        guard Self.isPencil(s) else { committed.addSublayer(layer); return layer }
        let key=s.rgba.prefix(3).map{String(Int(($0*255).rounded()))}.joined(separator:",")
        let group:CALayer
        if let existing=pencilGroups[key] {
            group=existing
        } else {
            group=CALayer();group.frame=bounds;group.backgroundColor=PencilGrain.color(s.rgba)
            let m=CALayer();m.frame=bounds;group.mask=m
            pencils.addSublayer(group);pencilGroups[key]=group
        }
        layer.fillColor = UIColor(white: 0, alpha: CGFloat(s.rgba[3])).cgColor
        group.mask?.addSublayer(layer)
        return layer
    }
    /// Every finished stroke's layer, wherever it draws.
    private var strokeLayers:[CALayer] {(committed.sublayers ?? [])+pencilGroups.values.flatMap{$0.mask?.sublayers ?? []}}
    private func rebuild(){
        CATransaction.begin();CATransaction.setDisableActions(true)
        committed.sublayers=nil;pencils.sublayers=nil;pencilGroups=[:];drawnLook=look
        for s in artwork.strokes {place(s)}
        CATransaction.commit()
        watchDrying()
    }
    /// Colors the strokes that are still drying, or just finished drying, as they are now. Only the
    /// colors change, so a full page costs little.
    private func dryFurther(){
        guard let before=drawnLook else {return}
        drawnLook=look
        let wet=artwork.strokes.filter {before.isWet($0) || look.isWet($0)}
        if !wet.isEmpty {
            let layers=Dictionary((committed.sublayers ?? []).compactMap {layer in layer.name.map {($0,layer)}},uniquingKeysWith:{first,_ in first})
            CATransaction.begin();CATransaction.setDisableActions(true)
            for s in wet {
                if let drawn=layers[s.id.uuidString] {recolor(drawn,s)}
            }
            CATransaction.commit()
        }
        watchDrying()
    }
    /// Looks again when the next shade is due, while any ink here is still drying.
    private func watchDrying(){
        dryingTimer?.invalidate();dryingTimer=nil
        guard window != nil, let pace=look.drying, artwork.strokes.contains(where:look.isWet) else {return}
        let timer=Timer(timeInterval:max(5,pace.step),repeats:false) {[weak self] _ in
            MainActor.assumeIsolated {
                guard let self else {return}
                self.dryingTimer=nil
                self.refreshLook()
                // Under a moving nib, or a moment too early, nothing was redrawn: look again later.
                if self.dryingTimer == nil {self.watchDrying()}
            }
        }
        timer.tolerance=pace.step/4
        RunLoop.main.add(timer,forMode:.common)
        dryingTimer=timer
    }
    override func didMoveToWindow(){
        super.didMoveToWindow()
        if window == nil {dryingTimer?.invalidate();dryingTimer=nil} else {refreshLook();watchDrying()}
    }

    private func force(_ t:UITouch)->Double {Double(max(0,min(1,t.maximumPossibleForce>0 ? t.force/t.maximumPossibleForce:1)))}
    private func width(pressure:Double,speed:Double,altitude:Double = .pi/2)->Double {
        let gamma = strokeGamma
        if let pen=brushProfile?.pen {
            // Real pens follow Settings › Pressure too, so a light hand still reaches a full swell.
            let felt=PenPressure.felt(pressure,gamma:gamma,curve:strokeCurve)
            let velocity = speed * speedScale
            let flow = naturalFlow ? PenFeel.deposition(pen, pressure: felt, speed: velocity) : 1
            return PenFeel.radius(pen, diameter: diameter, pressure: felt, speed: velocity,
                                  altitude: altitude) * dipWidthScale * flow
        }
        return brushProfile?.radius(diameter:diameter,pressure:pressure,globalGamma:gamma) ?? PenFeel.plainRadius(diameter:diameter,pressure:pressure,gamma:gamma)
    }
    /// A sample from a touch, smoothed by `filter`; predicted touches use a copy so the real filter is untouched.
    private func sample(_ t:PenInput,filter:inout InkStabilizer,rotation:inout NibRoll,smooth:Bool=true)->(VectorInkSample,Double) {
        let p=t.location
        var x=Double(p.x),y=Double(p.y),pressure=t.force
        if smooth {let out=filter.filter(x:x,y:y,pressure:pressure,time:t.timestamp);x=out.x;y=out.y;pressure=out.pressure}
        let speed=filter.speed
        var roll = t.roll
        if active?.brushProfile?.nib?.followsRoll == true {
            roll = rotation.resolve(roll, altitude: t.altitude, at: t.timestamp)
        }
        let s=VectorInkSample(x:x,y:y,radius:width(pressure:pressure,speed:speed,altitude:t.altitude),pressure:max(0,min(1,pressure)),altitude:t.altitude,azimuth:t.azimuth,time:t.timestamp,roll:roll)
        return (s,speed)
    }
    /// The outline between two samples, added to `path`.
    private func addFragment(_ previous:VectorInkSample?,_ s:VectorInkSample,to path:CGMutablePath){
        if let nib=active?.brushProfile?.nib {nib.polygons(previous.map{[$0,s]} ?? [s]){q in path.addLines(between:q.map(\.cg));path.closeSubpath()};return}
        if let previous {
            VectorInkStroke.quads([previous, s]) { points in
                path.addLines(between: points.map(\.cg))
                path.closeSubpath()
            }
        }
        path.move(to:CGPoint(x:s.x+s.radius,y:s.y));path.addArc(center:CGPoint(x:s.x,y:s.y),radius:CGFloat(s.radius),startAngle:0,endAngle:2 * .pi,clockwise:false);path.closeSubpath()
    }
    private func append(_ t:PenInput,smooth:Bool=true){
        if erasing {let p=t.location;erasePath.append(LassoPoint(x:Double(p.x),y:Double(p.y)));eraseLive();return}
        guard active != nil else{return}
        let before = rotation
        let (sampled,speed)=sample(t,filter:&stabilizer,rotation:&rotation,smooth:smooth)
        var s=sampled
        guard s.valid else{return}
        if let last = active?.samples.last, hypot(s.x-last.x, s.y-last.y) < 0.015,
           abs(s.radius-last.radius) < 0.01, barrel == nil || abs((s.roll ?? 0) - (last.roll ?? 0)) < 0.001 {
            rotation = before
            return
        }
        guard (active?.samples.count ?? 0)<200000 else{return}
        if Self.drawStraight, straightSource==nil, let landed=active?.samples, !landed.isEmpty {straightSource=landed}
        // A straightened line follows the nib to its new end.
        if let source=straightSource {
            active?.samples=InkStraightener.line(source,to:s)
            speeds=Array(repeating:speed,count:active?.samples.count ?? 0)
            travels=Array(repeating:.infinity,count:active?.samples.count ?? 0)
            estimates=[:]
            rebuildPreview()
            return
        }
        // Ink pools where the nib rested before it moved.
        if active?.samples.count == 1, let pen=brushProfile?.pen, let first=active?.samples.first {
            let factor=PenFeel.pooling(pen,dwell:s.time-first.time)
            if factor>1 {pooled=factor;active?.samples[0].radius*=factor;rebuildPreview()}
        }
        var previous=active?.samples.last
        // The line tapers in as it lands for some pens, and its width never jumps with the
        // Pencil's force jitter.
        let travelled=(travels.last ?? 0)+(previous.map{hypot(s.x-$0.x,s.y-$0.y)} ?? 0)
        s.radius=PenFeel.steadyRadius(s.radius*PenFeel.landingFactor(brushProfile?.pen,diameter:diameter,travelled:travelled,natural:stabilizer.natural),after:previous,at:s.x,s.y)
        if active?.shade != nil {
            s.flow=InkShading.rounded(flow.next(x:s.x,y:s.y,time:s.time,zoom:strokeZoom))
            // The first touch says nothing about speed; it takes the tone the stroke sets out in.
            if speeds.count==1 {active?.samples[0].flow=s.flow;previous?.flow=s.flow}
        }
        active?.samples.append(s);speeds.append(speed);travels.append(travelled)
        if barrel != nil {
            rollHistory.append((before, t.roll))
            publishRotation()
        }
        let pending = t.pending
        if pending.contains(.force) || (barrel != nil && !pending.isEmpty), let key = t.updateIndex {
            estimates[key] = speeds.count - 1
        }
        addLive(previous,s,starts:speeds.count-2==sectionStart)
        if speeds.count-sectionStart>=Self.sectionLength {setSectionAside()}
    }
    /// Adds the part between two samples to the live outline and to each tone it reaches.
    /// `starts` marks a section's first part, whose first sample the section before rounds.
    private func addLive(_ previous:VectorInkSample?,_ s:VectorInkSample,starts:Bool){
        addFragment(previous,s,to:activePath)
        guard !tones.isEmpty, let stroke=active, let shade=stroke.shade else {return}
        guard let previous else {return}
        lightest=min(lightest,shade.level(previous.flow ?? 1),shade.level(s.flow ?? 1))
        let joins=starts && sectionStart>0 ? [] : [0]
        for tone in tones {tone.path.addPath(stroke.darkerPath([previous,s],to:tone.level,joins:joins))}
    }
    private func clearLivePaths(){
        activePath=CGMutablePath()
        for i in tones.indices {tones[i].path=CGMutablePath()}
    }
    /// Layers for the tones a stroke can reach; none for flat ink.
    private func prepareTones(_ stroke:VectorInkStroke?){
        CATransaction.begin();CATransaction.setDisableActions(true)
        for tone in tones {tone.layer.removeFromSuperlayer()}
        tones=[];liveBase.opacity=1
        if look.shades, let stroke, stroke.shades, let shade=stroke.shade {
            lightest=shade.darkest
            for level in 1...shade.darkest {
                let tone=LiveTone(level:level)
                tone.layer.frame=bounds;tone.preview.frame=bounds;tone.preview.fillRule = .nonZero
                tone.layer.addSublayer(tone.preview)
                live.addSublayer(tone.layer)
                tones.append(tone)
            }
        }
        CATransaction.commit()
    }
    /// Shows the live tones exactly as the finished stroke will: the outline in the lightest tone
    /// reached, and only the darker ones over it. `ahead` is the predicted part.
    private func refreshTones(_ stroke:VectorInkStroke,ahead:[VectorInkSample]){
        guard !tones.isEmpty, let shade=stroke.shade, let tip=stroke.samples.last else {return}
        let base=VectorInkStroke.color(shade.color(liveColor,lightest),opacity:1)
        preview.fillColor=base;predicted.fillColor=base
        let density=Float(shade.density(lightest))
        if liveBase.opacity != density {
            liveBase.opacity=density
            for case let section as CAShapeLayer in sections.sublayers ?? [] {section.fillColor=base}
        }
        for tone in tones {
            tone.layer.isHidden=tone.level<=lightest
            guard tone.level>lightest else {tone.preview.path=nil;continue}
            // Parts filled solid, then faded as one, so a broad nib's sections do not show where they meet.
            tone.layer.allowsGroupOpacity=stroke.brushProfile?.nib != nil && (tone.layer.sublayers?.count ?? 0)>1
            tone.layer.opacity=Float(shade.overlay(tone.level))
            let path=CGMutablePath()
            path.addPath(tone.path)
            path.addPath(stroke.darkerPath([tip]+ahead,to:tone.level,joins:stroke.brushProfile?.nib == nil ? Array(0...ahead.count) : []))
            tone.preview.path=path;tone.preview.fillColor=toneInk(stroke,tone.level)
        }
    }
    /// Moves the written part of the live path into a finished section.
    private func setSectionAside(){
        guard let a=active else{return}
        // A finished section is drawn as the stroke will be once lifted: smooth curves through
        // its samples rather than straight pieces, so nothing jumps when the nib leaves.
        let fitted: CGPath?
        var darker: [CGPath] = []
        if !keepLiveOutline && a.samples.count - sectionStart > 2 {
            let part = VectorInkStroke(samples: Array(a.samples[sectionStart...]), rgba: a.rgba, curveFit: true, brushProfile: a.brushProfile, shade: a.shade)
            fitted = part.outline
            if !tones.isEmpty {
                let points = part.renderedSamples
                // The next section starts on this one's last sample, so only one of them rounds it.
                let joins = a.brushProfile?.nib == nil ? VectorInkStroke.joinDiscs(points).filter { $0 < points.count - 1 && ($0 > 0 || sectionStart == 0) } : []
                darker = tones.map { part.darkerPath(points, to: $0.level, joins: joins) }
            }
        } else {
            fitted = activePath.copy()
            darker = tones.map { $0.path }
        }
        CATransaction.begin();CATransaction.setDisableActions(true)
        sections.addSublayer(filled(fitted,tones.isEmpty ? liveInk(a) : toneInk(a,lightest)))
        for (tone,path) in zip(tones,darker) {tone.layer.insertSublayer(filled(path,toneInk(a,tone.level)),below:tone.preview)}
        CATransaction.commit()
        clearLivePaths();sectionStart=speeds.count-1
    }
    /// The live stroke's parts are filled solid and the whole live layer carries the ink's
    /// opacity, so where parts meet, and under the prediction, see-through ink does not
    /// darken in spots.
    private func liveInk(_ a:VectorInkStroke)->CGColor {VectorInkStroke.color(liveColor,opacity:1)}
    private func toneInk(_ a:VectorInkStroke,_ level:Int)->CGColor {VectorInkStroke.color(a.shade?.color(liveColor,level) ?? liveColor,opacity:1)}
    /// A correction at the shared endpoint also affects the preceding section.
    private func rebuildPreview(firstChanged: Int = 0) {
        guard let stroke = active else { return }
        clearLivePaths()
        if sectionStart > 0, firstChanged > sectionStart, sectionStart < stroke.samples.count {
            var previous = stroke.samples[sectionStart]
            for (index, sample) in stroke.samples.dropFirst(sectionStart + 1).enumerated() {
                addLive(previous, sample, starts: index == 0)
                previous = sample
            }
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sections.sublayers = nil
        for tone in tones { tone.layer.sublayers = [tone.preview] }
        CATransaction.commit()
        sectionStart = 0
        if let shade = stroke.shade { lightest = shade.darkest }
        var previous: VectorInkSample?
        for (index, sample) in stroke.samples.enumerated() {
            addLive(previous, sample, starts: index == 1)
            previous = sample
        }
    }
    /// Erase as the Pencil moves rather than on lift: each new segment is applied at once,
    /// and only the strokes it changed are redrawn.
    private func eraseLive(){
        let recent=Array(erasePath.suffix(2))
        guard !recent.isEmpty else{return}
        let radius=max(0.1,diameter/2)
        let hit=knife ? artwork.scrape(path:recent,radius:radius,whole:Self.eraseWhole) : artwork.erase(path:recent,radius:radius,whole:Self.eraseWhole)
        guard !hit.isEmpty else{return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        var kept=Set<UUID>()
        for l in strokeLayers { if let id=l.name.flatMap(UUID.init(uuidString:)), !hit.contains(id) { kept.insert(id) } else { l.removeFromSuperlayer() } }
        for s in artwork.strokes where !kept.contains(s.id) { place(s) }
        CATransaction.commit()
    }
    private func refreshPreview(predictions:[PenInput]=[]){
        guard let a=active else{return}
        let ahead=CGMutablePath()
        var aheadSamples:[VectorInkSample]=[]
        if !predictions.isEmpty {
            var probe=stabilizer
            var previous=a.samples.last
            var predictedRotation = rotation
            var distance = travels.last ?? 0
            for t in predictions {
                var (s, _) = sample(t, filter: &probe, rotation: &predictedRotation)
                guard s.valid else { continue }
                if probe.natural, let last = previous {
                    distance += hypot(s.x - last.x, s.y - last.y)
                    let factor = PenFeel.landingFactor(brushProfile?.pen, diameter: diameter,
                                                       travelled: distance, natural: true)
                    s.radius = PenFeel.steadyRadius(s.radius * factor, after: last, at: s.x, s.y)
                }
                addFragment(previous, s, to: ahead)
                // The part not yet written keeps the tone the nib has now.
                if !tones.isEmpty { s.flow = a.samples.last?.flow; aheadSamples.append(s) }
                previous = s
            }
        }
        CATransaction.begin();CATransaction.setDisableActions(true)
        preview.path=activePath.copy();preview.fillColor=liveInk(a)
        predicted.path=predictions.isEmpty ? nil : ahead;predicted.fillColor=liveInk(a)
        refreshTones(a,ahead:aheadSamples)
        CATransaction.commit()
    }
    override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent?){
        guard artworkValid,!writing,!Self.pencilMovesPage,let t=touches.first(where:{$0.type == .pencil}) else{return}
        touch=t
        beginStroke(input(t))
    }
    private func beginStroke(_ t:PenInput){
        erasePath=[];activePath=CGMutablePath();strokeStartArtwork=erasing ? artwork:nil
        watchForLoopHold(t)
        let zoom = screenZoom
        strokeZoom = zoom
        predictsStroke = UserDefaults.standard.object(forKey: "grimoire.predictivePreview") as? Bool ?? true
        detectsHold = Self.holdToStraighten
        let corners = UserDefaults.standard.bool(forKey: "grimoire.ink.corners")
        if corners && (brushProfile == nil || brushProfile?.pen != nil) {
            stabilizer = .writing(steadiness: Self.steadiness, zoom: zoom,
                                  pressureSensitive: brushProfile?.pressureEnabled ?? true)
        } else {
            stabilizer = InkStabilizer(minimumCutoff: Self.steadinessCutoff, speedResponse: 0.075 * zoom)
        }
        if brushProfile == nil || brushProfile?.pen != nil {
            let gain = UserDefaults.standard.object(forKey: "grimoire.ink.speedGain") as? Double ?? 1
            stabilizer.speedResponse *= min(1.5, max(0.5, gain))
        }
        stabilizer.natural = (brushProfile == nil || brushProfile?.pen != nil)
            && UserDefaults.standard.bool(forKey: "grimoire.ink.natural")
        speedScale = stabilizer.natural ? zoom : 1
        stabilizer.zoom = zoom
        stabilizer.pressureByDistance = PenPressure.smoothsByDistance(natural: UserDefaults.standard.bool(forKey: "grimoire.ink.natural"))
        strokeCurve = brushProfile?.pen.flatMap { PenPressure.curve(for: $0) }
        strokeGamma = UserDefaults.standard.object(forKey: "grimoire.pressureGamma") as? Double ?? 1
        naturalFlow = stabilizer.natural
        consumesDipInk = !erasing && brushProfile?.pen == .dip && testSession == nil && Self.dipRunsDry
        dipWidthScale = 1
        speeds=[];travels=[];estimates=[:];sectionStart=0;pooled=1
        if !erasing, let nib = brushProfile?.nib, nib.followsRoll == true {
            barrel = testSession ?? BarrelSession.session(in: window)
            rotation = NibRoll(origin: nib.relativeRoll == true ? nil : barrel?.origin)
        }
        holdTimer?.invalidate();holdTimer=nil;restingAt=nil;straightSource=nil
        WritingSound.shared.use(erasing ? nil:brushProfile?.pen)
        if !erasing {
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=1;color.getRed(&r,green:&g,blue:&b,alpha:&a)
            var alpha=Double(a)*opacity
            if consumesDipInk {
                Self.dipInk=PenFeel.inkAtStart(left:Self.dipInk,pause:t.timestamp-Self.dipLifted)
                dipWidthScale = PenFeel.dipWidth(load: Self.dipInk)
                alpha*=PenFeel.dipOpacity(load:Self.dipInk)
            }
            let continuous = UserDefaults.standard.bool(forKey: "grimoire.parallel.continuous")
            let chosen = continuous ? PenFeel.continuousParallel(brushProfile, diameter: diameter) : brushProfile
            let profile = PenFeel.visibleHairline(chosen, diameter: diameter, zoom: zoom)
            keepLiveOutline = profile?.nib?.sweepVersion != nil || (corners && profile?.pen == .parallel)
            active=VectorInkStroke(samples:[],rgba:[Double(r),Double(g),Double(b),alpha].map{max(0,min(1,$0))},brushProfile:profile,written:VectorInkStroke.stamp())
            // Imported tips and highlighters have a profile but no pen, and stay flat.
            if brushProfile == nil || brushProfile?.pen != nil {
                active?.shade=StrokeShade(strength:InkShading.strength(for:brushProfile?.pen),width:diameter)
            }
            liveColor=active.map(look.ink) ?? [0,0,0,1]
            flow=InkFlow(width:diameter,zoom:zoom)
            prepareTones(active)
            CATransaction.begin();CATransaction.setDisableActions(true);live.opacity=Float(active?.rgba[3] ?? 1);CATransaction.commit()
            showGrain(brushProfile?.pen == .pencil ? active?.rgba : nil)
        }
        append(t);refreshPreview()
    }
    override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent?){
        guard let t=touch,touches.contains(t) else{return}
        moveStroke((event?.coalescedTouches(for:t) ?? [t]).map(input), last: input(t),
                   predicted: (event?.predictedTouches(for:t) ?? []).map(input))
    }
    private func moveStroke(_ readings:[PenInput], last t:PenInput, predicted:[PenInput]){
        let started = !erasing && testSession == nil && FrameMonitor.shared.recording ? CACurrentMediaTime() : nil
        for s in readings{append(s)}
        refreshPreview(predictions:erasing || straightSource != nil || !predictsStroke ? []:predicted)
        watchForHold(t.location)
        if let hold = loopHold {
            let p = t.location
            if !CircleSelect.resting(from: hold.start, to: LassoPoint(x: Double(p.x), y: Double(p.y))) { endLoopHold() }
        }
        if let started { FrameMonitor.shared.noteMove(since: started) }
    }
    /// Restarts the hold timer whenever the nib moves beyond a small resting circle.
    private func watchForHold(_ p:CGPoint){
        guard detectsHold, !erasing, active != nil, straightSource == nil else{return}
        if let rest=restingAt, hypot(p.x-rest.x,p.y-rest.y)<=InkStraightener.restRadius {return}
        restingAt=p
        if let timer = holdTimer, timer.isValid {
            timer.fireDate = Date(timeIntervalSinceNow: InkStraightener.hold)
            return
        }
        let timer=Timer(timeInterval:InkStraightener.hold,repeats:false){[weak self] _ in
            MainActor.assumeIsolated { self?.straightenIfLine() }
        }
        RunLoop.main.add(timer,forMode:.common)
        holdTimer=timer
    }
    private func straightenIfLine(){
        guard writing, straightSource == nil, let samples=active?.samples, InkStraightener.isLine(samples) else{return}
        straightSource=samples
        active?.samples=InkStraightener.line(samples)
        speeds=Array(repeating:0,count:active?.samples.count ?? 0)
        travels=Array(repeating:.infinity,count:active?.samples.count ?? 0)
        estimates=[:]
        rebuildPreview();refreshPreview()
        if #available(iOS 17.5,*), let last=active?.samples.last {
            UICanvasFeedbackGenerator(view:self).alignmentOccurred(at:CGPoint(x:last.x,y:last.y))
        } else {
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }
    /// Settings › Drawing › Steadiness, 0 to 1: how much the line is steadied while the nib
    /// moves slowly. 0.6 is the old fixed amount.
    static var steadiness:Double {max(0,min(1,UserDefaults.standard.object(forKey:"grimoire.ink.steadiness") as? Double ?? 0.6))}
    /// The smoothing filter's slowest cutoff: 6 Hz barely steadies, 1 Hz steadies a lot.
    static var steadinessCutoff:Double {6-5*steadiness}
    /// How many screen points one page point covers here. Smoothing follows the hand's speed
    /// on the glass, so a page shown small (beside a book) or zoomed in feels the same.
    private var screenZoom:Double {
        guard let window else {return 1}
        let a=convert(CGPoint.zero,to:window),b=convert(CGPoint(x:1,y:0),to:window)
        let zoom=Double(hypot(b.x-a.x,b.y-a.y))
        return zoom.isFinite && zoom>0.01 ? zoom : 1
    }
    /// Whether a dip pen runs dry as it writes (Settings › Drawing).
    static var dipRunsDry:Bool {UserDefaults.standard.object(forKey:"grimoire.dip.runsDry") as? Bool ?? true}

    /// The live stroke shows through graphite grain for the pencil, or draws plainly.
    private func showGrain(_ rgba:[Double]?){
        CATransaction.begin();CATransaction.setDisableActions(true)
        if let rgba {
            live.removeFromSuperlayer();liveGrain.backgroundColor=PencilGrain.color(rgba);liveGrain.mask=live;liveGrain.isHidden=false
        } else if liveGrain.mask != nil {
            liveGrain.mask=nil;liveGrain.isHidden=true;layer.insertSublayer(live,below:liveGrain)
        }
        CATransaction.commit()
    }
    /// The Pencil reports its true pressure a moment after a touch; the start of a stroke is
    /// drawn again with it, so strokes do not begin with a blob or a thin hook.
    override func touchesEstimatedPropertiesUpdated(_ touches:Set<UITouch>){
        guard active != nil else{return}
        var firstChanged: Int?
        var replayFrom: Int?
        for t in touches {
            guard let key=t.estimationUpdateIndex, let index=estimates[key], index<speeds.count, let count=active?.samples.count, index<count else{continue}
            if index < rollHistory.count, let reading = rollReading(t), reading != rollHistory[index].raw {
                rollHistory[index].raw = reading
                replayFrom = min(replayFrom ?? index, index)
            }
            let pressure=force(t)
            var radius=width(pressure:pressure,speed:speeds[index],altitude:active?.samples[index].altitude ?? .pi/2)
            if index==0 {radius*=pooled}
            if index<travels.count {radius*=PenFeel.landingFactor(brushProfile?.pen,diameter:diameter,travelled:travels[index],natural:stabilizer.natural)}
            if index>0, let samples=active?.samples {radius=PenFeel.steadyRadius(radius,after:samples[index-1],at:samples[index].x,samples[index].y)}
            active?.samples[index].pressure=pressure;active?.samples[index].radius=radius
            if t.estimatedPropertiesExpectingUpdates.isEmpty {estimates[key]=nil}
            firstChanged = min(firstChanged ?? index, index)
        }
        // A corrected pen-down angle changes all following turns in relative mode.
        if let start = replayFrom, rollHistory.count == active?.samples.count {
            rotation = rollHistory[start].before
            for i in start..<rollHistory.count {
                guard let sample = active?.samples[i] else { break }
                rollHistory[i].before = rotation
                active?.samples[i].roll = rotation.resolve(rollHistory[i].raw, altitude: sample.altitude, at: sample.time)
            }
            publishRotation()
        }
        if let firstChanged {
            rebuildPreview(firstChanged: firstChanged)
            refreshPreview()
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        endStroke((event?.coalescedTouches(for: touch) ?? [touch]).map(input), last: input(touch))
    }
    private func endStroke(_ readings: [PenInput], last touch: PenInput) {
        let liftStarted = CACurrentMediaTime()
        for sample in readings {
            append(sample)
        }
        // The line ends where the nib left the paper, not where the smoothing had reached.
        append(touch, smooth: false)

        // Only erasing needs the original artwork. Retaining it here for a pen
        // stroke forces a copy of the entire strokes array at append time.
        var modified = strokeStartArtwork.map { $0 != artwork } ?? false
        strokeStartArtwork = nil
        var wet: (stroke: VectorInkStroke, path: CGPath)?
        var soaking: CAShapeLayer?
        var carried: [VectorInkStroke] = []
        // Replace the live path and insert the finished path in the same frame.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if erasing {
            // Already erased and redrawn while moving; the last segment was applied in append.
        } else if var stroke = active, stroke.valid {
            if let pen = stroke.brushProfile?.pen {
                if straightSource == nil {
                    stroke.samples = PenFeel.taperEnd(stroke.samples, kind: pen, natural: stabilizer.natural,
                                                      zoom: strokeZoom)
                }
                if pen == .dip && consumesDipInk {
                    Self.dipInk = PenFeel.inkLeft(Self.dipInk, after: stroke.samples)
                    Self.dipLifted = touch.timestamp
                }
            }
            // Keep the exact live sweep, including sharp joins, on continuous Parallel strokes.
            if !keepLiveOutline {
                stroke.samples = PenFeel.simplify(stroke.samples)
                stroke.curveFit = true
            }
            modified = true
            if let pageBreak, let split = PageBreak.split(stroke, height: Double(bounds.height),
                                                          gap: pageBreak.gap, scale: pageBreak.scale) {
                // Written on past the foot of the page: keep this page's part, send on the rest.
                for piece in split.here { artwork.strokes.append(piece); place(piece) }
                carried = split.next
            } else {
                artwork.strokes.append(stroke)
                noteLoop(stroke, lifted: touch.timestamp)
                let layer = place(stroke)
                if !Self.isPencil(stroke), let path = lineLayer(of: layer).path { wet = (stroke, path); soaking = layer }
            }
        }
        clear()
        CATransaction.commit()
        if let wet {
            if let soaking { soak(soaking) }
            settle(wet.stroke, path: wet.path)
            if dryingTimer == nil, look.isWet(wet.stroke) { watchDrying() }
        }

        guard testSession == nil else { return }
        let saveStarted = CACurrentMediaTime()
        if modified, let data = encodedArtwork() {
            changed?(data)
        }
        // After this page is saved, so both parts are one undo step.
        if !carried.isEmpty { pageBreak?.carry(carried) }
        // Settings › About › Smoothness check reports how long lifting the Pencil takes.
        let finished = CACurrentMediaTime()
        FrameMonitor.shared.notePenLift(total: (finished - liftStarted) * 1_000, saving: (finished - saveStarted) * 1_000)
    }
    /// Each stroke's saved form, kept so that lifting the Pencil encodes only the new stroke,
    /// not every stroke on the page again.
    private var encodedStrokes=VectorInkArtwork.EncodedStrokes()
    private func encodedArtwork()->Data? {artwork.encoded(reusing:&encodedStrokes)}
    /// On soft paper the finished line's ink creeps into the fibers just after the pen has left it.
    /// The line gives up what the rim takes, so its own shade holds still.
    private func soak(_ stroke: CAShapeLayer) {
        let line = lineLayer(of: stroke)
        guard line !== stroke, let rim = stroke.fillColor, let ink = line.fillColor,
              UserDefaults.standard.object(forKey: "grimoire.ink.drying") as? Bool ?? true, !UIAccessibility.isReduceMotionEnabled else { return }
        func fade(_ layer: CAShapeLayer, from: CGColor?) {
            let change = CABasicAnimation(keyPath: "fillColor")
            change.fromValue = from
            change.duration = 0.7
            change.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(change, forKey: "soaking")
        }
        fade(stroke, from: rim.copy(alpha: 0))
        fade(line, from: ink.copy(alpha: 1 - (1 - ink.alpha) * (1 - rim.alpha)))
    }
    /// Fresh ink looks a little darker and fuller, as wet ink does, then settles as it dries.
    private func settle(_ stroke: VectorInkStroke, path: CGPath) {
        // Iron gall that is still pale darkens by itself; a dark flash first would be wrong.
        guard UserDefaults.standard.object(forKey: "grimoire.ink.drying") as? Bool ?? true,
              !UIAccessibility.isReduceMotionEnabled, !look.isWet(stroke),
              stroke.rgba.count >= 4, stroke.rgba[3] > 0.6 else { return }
        let ink = stroke.rgba.map { CGFloat($0) }
        let darker = UIColor(red: ink[0] * 0.72, green: ink[1] * 0.72, blue: ink[2] * 0.72, alpha: 1).cgColor
        let wet = CAShapeLayer()
        wet.frame = bounds
        wet.path = path
        // Fill only: an outline would sit past the stroke's edge and read as a dark halo.
        wet.fillColor = darker
        wet.opacity = 0
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        let steps = 8
        fade.values = (0...steps).map { InkDrying.wetness(after: InkDrying.duration * Double($0) / Double(steps)) * 0.6 }
        fade.keyTimes = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
        fade.duration = InkDrying.duration
        // Adding or removing a sublayer otherwise cross-fades `committed`, so the stroke placed
        // a moment ago fades in from nothing and flashes pale as the Pencil lifts.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock {
            CATransaction.begin();CATransaction.setDisableActions(true);wet.removeFromSuperlayer();CATransaction.commit()
        }
        committed.addSublayer(wet)
        wet.add(fade, forKey: "drying")
        CATransaction.commit()
    }
    override func touchesCancelled(_ touches:Set<UITouch>,with event:UIEvent?){if let t=touch,touches.contains(t){if let start=strokeStartArtwork,start != artwork{artwork=start;rebuild()};strokeStartArtwork=nil;clear()}}
    /// A finished stroke that could be a loop waits briefly for the press that selects with it.
    private func noteLoop(_ stroke: VectorInkStroke, lifted: TimeInterval) {
        loopCandidate = nil
        guard circleSelected != nil, allowsCircleSelect?() == true, testSession == nil, straightSource == nil, CircleSelect.enabled else { return }
        let points = stroke.samples.map { LassoPoint(x: $0.x, y: $0.y) }
        guard CircleSelect.isLoop(points, pen: stroke.brushProfile?.pen), let region = CircleSelect.region(points) else { return }
        loopCandidate = CircleSelect.Candidate(strokeID: stroke.id, region: region, lifted: lifted)
    }
    /// A press inside a fresh loop shows it dashed; held still for half a second, it selects.
    private func watchForLoopHold(_ t: PenInput) {
        guard let candidate = loopCandidate else { return }
        loopCandidate = nil
        let p = t.location
        let point = LassoPoint(x: Double(p.x), y: Double(p.y))
        guard !erasing, candidate.accepts(point, at: t.timestamp) else { return }
        let outline = CGMutablePath()
        outline.addLines(between: candidate.region.points.map { CGPoint(x: $0.x, y: $0.y) })
        outline.closeSubpath()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        loopHint.frame = bounds; loopHint.path = outline; loopHint.isHidden = false
        CATransaction.commit()
        let timer = Timer(timeInterval: CircleSelect.hold, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.selectWithLoop() }
        }
        RunLoop.main.add(timer, forMode: .common)
        loopHold = (candidate, point, timer)
    }
    private func endLoopHold() {
        loopHold?.timer.invalidate(); loopHold = nil
        CATransaction.begin(); CATransaction.setDisableActions(true)
        loopHint.path = nil; loopHint.isHidden = true
        CATransaction.commit()
    }
    private func selectWithLoop() {
        guard let hold = loopHold, writing else { endLoopHold(); return }
        // The press is not ink: drop it, and take the loop off the page at once.
        CATransaction.begin(); CATransaction.setDisableActions(true)
        clear()
        CATransaction.commit()
        artwork.strokes.removeAll { $0.id == hold.candidate.strokeID }
        rebuild()
        if #available(iOS 17.5, *) {
            UICanvasFeedbackGenerator(view: self).alignmentOccurred(at: CGPoint(x: hold.start.x, y: hold.start.y))
        } else {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        circleSelected?(hold.candidate.strokeID, hold.candidate.region)
    }
    private func clear(){
        endLoopHold()
        barrel?.contactTurn = nil
        barrel = nil
        rotation = NibRoll()
        rollHistory.removeAll()
        holdTimer?.invalidate();holdTimer=nil;restingAt=nil;straightSource=nil;touch=nil;scripted=false;active=nil;activePath=CGMutablePath();erasePath=[];speeds=[];travels=[];estimates=[:];sectionStart=0;CATransaction.begin();CATransaction.setDisableActions(true);preview.path=nil;predicted.path=nil;sections.sublayers=nil;prepareTones(nil);CATransaction.commit()}
    // MARK: Verification scripts (KAN-99)

    /// Puts `artwork` on the page, and saves it when `save` is set.
    func replaceArtwork(_ replacement: VectorInkArtwork, save: Bool) {
        guard !writing else { return }
        artwork = replacement
        rebuild()
        if save, let data = encodedArtwork() { changed?(data) }
    }

    private var player: CADisplayLink?
    private var script: PenScript?
    private var scriptStart: CFTimeInterval = 0
    private var scriptStroke = 0, scriptPoint = 0
    private var scriptPrepare: ((PenScript.Stroke) -> Void)?
    private var scriptLifted: ((Int) -> Void)?
    private var scriptFinished: (() -> Void)?
    var playingScript: Bool { player != nil }

    /// Writes `script` through the real Pencil path, at the script's own pace. `prepare` sets the
    /// pen for each stroke; `lifted` runs right after each stroke lifts, with its index.
    func play(_ script: PenScript, prepare: @escaping (PenScript.Stroke) -> Void,
              lifted: @escaping (Int) -> Void, finished: @escaping () -> Void) {
        guard player == nil, !writing else { return }
        self.script = script
        scriptStroke = 0; scriptPoint = 0
        scriptPrepare = prepare; scriptLifted = lifted; scriptFinished = finished
        scriptStart = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(advanceScript))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        player = link
    }

    private func reading(_ p: PenScript.Point) -> PenInput {
        PenInput(location: CGPoint(x: p.x, y: p.y), force: p.pressure, altitude: p.altitude,
                 azimuth: p.azimuth, roll: nil, timestamp: scriptStart + p.time)
    }

    @objc private func advanceScript() {
        guard let script else { stopScript(); return }
        let now = CACurrentMediaTime() - scriptStart
        while scriptStroke < script.strokes.count {
            let stroke = script.strokes[scriptStroke]
            if stroke.points.count < 2 { scriptStroke += 1; scriptPoint = 0; continue }
            if scriptPoint == 0 {
                guard stroke.points[0].time <= now, !writing else { return }
                scriptPrepare?(stroke)
                scripted = true
                beginStroke(reading(stroke.points[0]))
                scriptPoint = 1
            }
            // Everything due by now arrives as one frame's coalesced readings, as UIKit sends them.
            var due: [PenInput] = []
            while scriptPoint < stroke.points.count - 1, stroke.points[scriptPoint].time <= now {
                due.append(reading(stroke.points[scriptPoint])); scriptPoint += 1
            }
            if let last = due.last, scripted { moveStroke(due, last: last, predicted: []) }
            let end = stroke.points[stroke.points.count - 1]
            guard end.time <= now else { return }
            if scripted { endStroke([], last: reading(end)) }
            scripted = false
            let index = scriptStroke
            scriptStroke += 1; scriptPoint = 0
            scriptLifted?(index)
            return
        }
        let done = scriptFinished
        stopScript()
        done?()
    }

    private func stopScript() {
        player?.invalidate(); player = nil
        script = nil; scriptPrepare = nil; scriptLifted = nil; scriptFinished = nil
        if scripted { clear() }
    }

    /// Draws finished ink for exports, thumbnails and replay. Pencil strokes show through the
    /// same graphite grain as on screen (KAN-80), anchored to the page, so crossing strokes share it.
    static func draw(_ a:VectorInkArtwork,in c:CGContext){
        let look = InkLook.current
        for s in a.strokes {
            if look.isWet(s) { InkLook.drewWetInk = true }
            guard isPencil(s), s.rgba.count >= 4 else {
                for part in s.tones(look) {
                    c.addPath(part.path)
                    c.setFillColor(part.color)
                    c.fillPath()
                }
                continue
            }
            c.addPath(s.outline)
            c.saveGState()
            c.clip()
            c.setAlpha(CGFloat(s.rgba[3]))
            c.setFillColor(PencilGrain.color(s.rgba))
            c.fill(c.boundingBoxOfClipPath)
            c.restoreGState()
        }
    }
}

// Studio's vector mode uses the same live vector renderer as the notebook.
import SwiftUI
struct VectorBrushTestSurface: UIViewRepresentable {
    let profile: VectorBrushProfile
    let reset: Int
    var inkColor: UIColor = .black

    func makeUIView(context: Context) -> VectorInkView {
        let view = VectorInkView(frame: .zero)
        view.testSession = BarrelSession()
        return view
    }

    func updateUIView(_ view: VectorInkView, context: Context) {
        view.brushProfile = profile
        view.diameter = profile.size
        view.opacity = profile.opacity
        view.color = inkColor
        view.backgroundColor = InkPreviewAppearance.paper(for: inkColor, opacity: profile.opacity,
                                                          darkMode: context.environment.colorScheme == .dark)
        if view.previewReset != reset {
            view.previewReset = reset
            view.testSession = BarrelSession()
            view.restore(nil)
        }
    }
}
