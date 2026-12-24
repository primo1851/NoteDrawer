import UIKit
import UIKit.UIGestureRecognizerSubclass
import PencilKit
import MetalKit
import CoreImage

struct CanvasObjectFocus: Equatable {
    let request = UUID()
    let pageID: UUID
    let layerID: UUID
    let bounds: VectorBounds?
}

// A passive Pencil observer: never claims or cancels the drawing touch.
private final class PencilContactObserver: UIGestureRecognizer {
    var contact: ((CGPoint?) -> Void)?
    var ended: ((CGPoint) -> Void)?
    /// Speed in points per second and pressure 0...1, while the Pencil moves on the glass.
    var motion: ((Double, Double) -> Void)?
    /// The whole Pencil path, delivered when it lifts, while `collecting` is on.
    var collecting = false
    var finishedPath: (([CGPoint]) -> Void)?
    /// Where the Pencil left the glass, for endless pages.
    var lifted: ((CGPoint) -> Void)?
    private var path: [CGPoint] = []
    private var lastMotion: (point: CGPoint, time: TimeInterval)?
    private(set) var pencil: UITouch?
    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard pencil == nil, let t = touches.first(where: { $0.type == .pencil }), let view else { return }
        pencil = t; contact?(t.preciseLocation(in: view))
        path = collecting ? [t.preciseLocation(in: view)] : []
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = pencil, touches.contains(t), let view else { return }
        contact?(t.preciseLocation(in: view))
        if collecting, path.count < 20_000 {
            let samples = event.coalescedTouches(for: t) ?? [t]
            path.append(contentsOf: samples.map { $0.preciseLocation(in: view) })
        }
        if let motion {
            let point = t.preciseLocation(in: view)
            if let last = lastMotion, t.timestamp > last.time {
                let speed = Double(hypot(point.x - last.point.x, point.y - last.point.y)) / (t.timestamp - last.time)
                motion(speed, t.maximumPossibleForce > 0 ? Double(t.force / t.maximumPossibleForce) : 0.5)
            }
            lastMotion = (point, t.timestamp)
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let t = pencil, touches.contains(t), let view {
            ended?(t.preciseLocation(in: view))
            lifted?(t.preciseLocation(in: view))
            if collecting, !path.isEmpty { path.append(t.preciseLocation(in: view)); finishedPath?(path) }
        }
        finish(touches)
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(touches) }
    private func finish(_ touches: Set<UITouch>) {
        guard let t = pencil, touches.contains(t) else { return }
        pencil = nil; lastMotion = nil; path = []; contact?(nil); state = .failed
    }
    override func reset() { super.reset(); lastMotion = nil; if pencil != nil { pencil = nil; contact?(nil) } }
}
struct ReadingPosition {
    let pageID: UUID
    let center: CGPoint
    let scale: CGFloat
    let angle: CGFloat
}

/// Hover and contact share the same grip within one window. Only real
/// Pencil readings can establish it. Entries expire with their windows.
@MainActor final class BarrelSession {
    private static let windows = NSMapTable<UIWindow, BarrelSession>.weakToStrongObjects()
    var origin: Double?
    var contactTurn: Double?

    static func session(in window: UIWindow?) -> BarrelSession {
        guard let window else { return BarrelSession() }
        if let existing = windows.object(forKey: window) { return existing }
        let created = BarrelSession()
        windows.setObject(created, forKey: window)
        return created
    }

    static func reset(in window: UIWindow?) {
        if let window { windows.removeObject(forKey: window) }
    }

    func hover(_ reading: Double?, relative: Bool) -> Double {
        if let contactTurn { return contactTurn }
        guard !relative, let reading, reading.isFinite else { return 0 }
        if origin == nil { origin = reading }
        return NibRoll.delta(reading - (origin ?? reading))
    }
}

@MainActor final class ReadingPositionBridge {
    weak var surface: DynamicSurface?
    var pending: ReadingPosition?
    /// Called shortly after the viewport stops changing, so the passage can be saved (GRI-601).
    var settled: (() -> Void)?
}

/// A page viewport worth remembering across launches. Whole-page fit is not stored, so a
/// fitted page keeps its own resize behavior when it reopens.
enum ViewportMemory {
    case unavailable
    case fitted
    case custom(ReadingPosition)
}

/// The page sheet. It clips its artwork, so its shadow is drawn by a sibling view that
/// follows every change of position, size and transform (zoom, pan and rotation).
final class PaperSheetView: UIView {
    let shadow = UIView()
    /// Lies on top of the sheet and follows it, for the ribbon and other things on the paper.
    let decorations = PageDecorationView()
    override var center: CGPoint { didSet { shadow.center = center; decorations.center = center } }
    override var bounds: CGRect { didSet { syncShadow() } }
    override var transform: CGAffineTransform { didSet { shadow.transform = transform; decorations.transform = transform } }
    override var isHidden: Bool { didSet { shadow.isHidden = isHidden; decorations.isHidden = isHidden } }

    func configureShadow() {
        shadow.isUserInteractionEnabled = false
        shadow.backgroundColor = .clear
        shadow.layer.shadowColor = UIColor.black.cgColor
        shadow.layer.shadowOpacity = 0.16
        shadow.layer.shadowRadius = 10
        shadow.layer.shadowOffset = CGSize(width: 0, height: 3)
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.black.withAlphaComponent(0.08).cgColor
        syncShadow()
    }

    private func syncShadow() {
        shadow.bounds = bounds
        shadow.center = center
        shadow.transform = transform
        decorations.bounds = bounds
        decorations.center = center
        decorations.transform = transform
        shadow.layer.shadowPath = UIBezierPath(rect: bounds).cgPath
    }
}

enum PencilHoldGesture: Equatable { case dial(Int), flick(Int), ended }

final class DynamicSurface: UIView, PKCanvasViewDelegate, UIGestureRecognizerDelegate, UIPencilInteractionDelegate {
    weak var readingPosition: ReadingPositionBridge?
    var pageMenu: (() -> Void)?
    func captureReadingPosition(for id: UUID) -> ReadingPosition? {
        guard writingWindow == nil, pageID == id, bounds.width > 0 else { return nil }
        let center = paper.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: self)
        return ReadingPosition(pageID: id, center: center, scale: scale, angle: angle)
    }
    func persistentViewport(for id: UUID) -> ViewportMemory {
        guard let position = captureReadingPosition(for: id) else { return .unavailable }
        return !hasCustomViewport && fittedLine == nil ? .fitted : .custom(position)
    }

    private var settleWork: DispatchWorkItem?
    private func viewportDidSettle() {
        settleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.readingPosition?.settled?() }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func restoreReadingPosition() {
        guard writingWindow == nil, let position = readingPosition?.pending, pageID == position.pageID, bounds.width > 0,
              bounds.height > 0, lastBounds == bounds else { return }
        readingPosition?.pending = nil
        scale = position.scale
        angle = position.angle
        fittedLine = nil
        hasCustomViewport = true
        apply()
        centerPagePoint(position.center)
        refreshPreviewResolution()
    }

    /// A point in window coordinates as a point on the page, or nil when it is off the page.
    func pagePoint(fromWindow point: CGPoint) -> CGPoint? {
        guard window != nil, paper.bounds.width > 0 else { return nil }
        let onPaper = paper.convert(point, from: nil)
        return paper.bounds.contains(onPaper) ? onPaper : nil
    }

    private func centerPagePoint(_ point: CGPoint) {
        let location = paper.convert(point, to: self)
        paper.center.x += bounds.midX - location.x
        paper.center.y += bounds.midY - location.y
    }
    private var revealedObject: UUID?
    private var pendingObjectFocus: CanvasObjectFocus?
    func revealObject(_ focus: CanvasObjectFocus?) {
        pendingObjectFocus = focus
        guard let focus, focus.request != revealedObject, focus.pageID == pageID, bounds.width > 0,
              bounds.height > 0, let view = views[focus.layerID] else { return }
        fittedLine = nil
        hasCustomViewport = true
        revealedObject = focus.request
        let center: CGPoint
        if let object = focus.bounds {
            center = CGPoint(x: (object.minX + object.maxX) / 2, y: (object.minY + object.maxY) / 2)
            let size = max(24, max(object.maxX - object.minX, object.maxY - object.minY))
            let unit = view.convert(CGPoint(x: 1, y: 0), to: paper)
            let origin = view.convert(CGPoint.zero, to: paper)
            let extent = CGFloat(size) * max(0.01, hypot(unit.x - origin.x, unit.y - origin.y))
            scale = min(8, max(0.08, 0.6 * min(bounds.width, bounds.height) / extent))
            apply()
        } else {
            center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        }
        centerPagePoint(view.convert(center, to: paper))
        refreshPreviewResolution()
    }
    var exitPageOnly: (() -> Void)? {
        didSet { pageOnlyHold.isEnabled = exitPageOnly != nil }
    }
    private lazy var pageOnlyHold = UILongPressGestureRecognizer(target: self, action: #selector(pageOnlyHeld(_:)))
    @objc private func pageOnlyHeld(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began { pageMenu?() }
    }
    override func accessibilityPerformEscape() -> Bool {
        guard let exitPageOnly else { return super.accessibilityPerformEscape() }
        exitPageOnly()
        return true
    }
    private var tapAction:()->Void = {}
    private var undoAction:()->Void = {}
    private var redoAction:()->Void = {}
    private var pickAction:(CGPoint)->Void = {_ in}
    private var hoverSize:CGFloat=24
    private let hoverRing=CAShapeLayer()
    var onWritingContact: ((Bool) -> Void)?
    private var pencilContact=false
    private var showContactCursor=true
    private lazy var contactObserver=PencilContactObserver(target:nil,action:nil)
    private lazy var hoverGesture=UIHoverGestureRecognizer(target:self,action:#selector(hovered(_:)))
    private lazy var undoGesture=UITapGestureRecognizer(target:self,action:#selector(undoTapped))
    private lazy var redoGesture=UITapGestureRecognizer(target:self,action:#selector(redoTapped))
    private lazy var pickGesture=UITapGestureRecognizer(target:self,action:#selector(pickTapped(_:)))
    // Notebook feel: palm rest, one-finger page moves and turns, page curl and ribbon.
    var palmGuard = true
    var fingerMovesPage = true
    var neighborPages: (previous: DomainPage?, next: DomainPage?) = (nil, nil)
    var onTurnPage: ((Int) -> Void)?
    var onRibbon: ((RibbonView.Action) -> Void)?
    var onAttachment: ((AttachmentAction) -> Void)?
    private let attachmentsView = PageAttachmentsView(frame: .zero)
    // Tap areas (KAN-163): a finger follows or ticks one, Apple Pencil only with the Select tool.
    private let tapAreasView = TapAreasView(frame: .zero)
    private var onTapArea: ((PageTapArea) -> Void)?
    private lazy var areaTap = UITapGestureRecognizer(target: self, action: #selector(areaTapped(_:)))
    private lazy var areaPencilTap = UITapGestureRecognizer(target: self, action: #selector(areaTapped(_:)))
    /// Every page of the notebook, for riffling along the edge; empty turns riffling off.
    var riffleList: [DomainPage] = []
    var onRiffle: ((Int) -> Void)?
    /// Erasing also lifts highlighter marks from every highlighter layer on the page:
    /// page id, eraser path in page points, eraser radius.
    var onEraseHighlights: ((UUID, [LassoPoint], Double) -> Void)?
    /// Circle and hold to select (KAN-22): page, layer, the loop's stroke and its selection.
    var onCircleSelect: ((UUID, UUID, UUID, LassoRegion) -> Void)?
    /// Page id and the page-space height where Apple Pencil lifted, for endless pages.
    var onPencilLift: ((UUID, Double) -> Void)? {
        didSet {
            guard let onPencilLift else { contactObserver.lifted = nil; return }
            contactObserver.lifted = { [weak self] point in
                guard let self, let id = self.pageID else { return }
                let y = Double(self.paper.convert(point, from: self).y)
                // Growing rebuilds the layer views, so wait until every layer has saved its
                // stroke, and never while the Pencil is down again.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self, self.pageID == id, self.contactObserver.pencil == nil else { return }
                    onPencilLift(id, y)
                }
            }
        }
    }
    private var riffleOverlay: RiffleOverlay?
    private var riffleIndex: Int?
    private var riffleRender = 0
    private let stackEdges = PageStackEdges()
    private enum FingerMode { case none, curl, move, flick, riffle }
    private var fingerMode = FingerMode.none
    private let ribbon = RibbonView(frame: .zero)
    private var lastPencilActivity: TimeInterval = -.infinity
    private lazy var fingerPan = UIPanGestureRecognizer(target: self, action: #selector(fingerPanned(_:)))
    private var panOrigin: CGPoint?
    private var curl: PageCurlView?
    private var curlNeighbor: DomainPage?
    private var curlDirection = 0
    private var curlGrab = CGPoint.zero
    private var curlLink: CADisplayLink?
    private var curlFrom = PageCurl.Point(x: 0, y: 0)
    private var curlTo = PageCurl.Point(x: 0, y: 0)
    private var curlStarted: CFTimeInterval = 0
    private var curlDuration: CFTimeInterval = 0.3
    private var curlCompletes = false
    private var prefetchScheduled = false
    // Touch and hold with one finger to pick up a colour, with a loupe (Procreate-style).
    var holdToPick = true
    var currentInk: UIColor = .black
    var onHoldPickedColor: ((UIColor) -> Void)? = nil
    private lazy var colorHold = UILongPressGestureRecognizer(target: self, action: #selector(colorHeld(_:)))
    private let loupe = ColorLoupeView()
    private var pickSnapshot: CGImage?
    private var loupeColor: UIColor?
    private func snapshotPaper() -> CGImage? {
        guard paper.bounds.width > 0, paper.bounds.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let ringWasHidden = hoverRing.isHidden, tipWasHidden = hoverTip.isHidden
        hoverRing.isHidden = true
        hoverTip.isHidden = true
        let image = UIGraphicsImageRenderer(bounds: paper.bounds, format: format).image { _ in
            _ = paper.drawHierarchy(in: paper.bounds, afterScreenUpdates: false)
        }
        hoverRing.isHidden = ringWasHidden
        hoverTip.isHidden = tipWasHidden
        return image.cgImage
    }
    @objc private func colorHeld(_ g: UILongPressGestureRecognizer) {
        switch g.state {
        case .began:
            pickSnapshot = snapshotPaper()
            loupeColor = nil
            updateLoupe(g)
            if loupeColor != nil { Haptics.selection() }
        case .changed:
            updateLoupe(g)
        case .ended:
            loupe.hide()
            if let color = loupeColor {
                onHoldPickedColor?(color)
                Haptics.success()
            }
            pickSnapshot = nil
            loupeColor = nil
        default:
            loupe.hide()
            pickSnapshot = nil
            loupeColor = nil
        }
    }
    private func updateLoupe(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: paper)
        guard let image = pickSnapshot, paper.bounds.contains(p) else { loupe.hide(); loupeColor = nil; return }
        let fraction = CGPoint(x: p.x / paper.bounds.width, y: p.y / paper.bounds.height)
        guard let color = ColorSampler.color(in: image, at: fraction) else { return }
        loupeColor = color
        if loupe.superview !== self { addSubview(loupe) }
        bringSubviewToFront(loupe)
        loupe.show(sampled: color, current: currentInk, at: g.location(in: self), in: bounds)
    }
    func configureInteractions(hover:Bool,shortcuts:Bool,picking:Bool,size:Double,transforming:Bool,undo:@escaping()->Void,redo:@escaping()->Void,pick:@escaping(CGPoint)->Void){
        hoverSize=CGFloat(size);undoAction=undo;redoAction=redo;pickAction=pick
        let enabled=hover && !transforming && !picking
        showContactCursor=enabled
        if !hoverGesture.isEnabled {hoverGesture.isEnabled=true} // Keep hover location even when cursor outline is disabled.
        if !contactObserver.isEnabled {contactObserver.isEnabled=true}
        if !enabled {hideCursor()}
        undoGesture.isEnabled=shortcuts && !transforming && !picking;redoGesture.isEnabled=undoGesture.isEnabled
        pickGesture.isEnabled=picking
        colorHold.isEnabled = holdToPick && !picking && !transforming && onHoldPickedColor != nil
        if picking {for v in views.values{v.isUserInteractionEnabled=false}}
    }
    @objc private func undoTapped(){undoAction();Haptics.tap()}
    @objc private func redoTapped(){redoAction();Haptics.tap()}
    @objc private func pickTapped(_ recognizer:UITapGestureRecognizer){let p=recognizer.location(in:paper);guard paper.bounds.contains(p),paper.bounds.width>0,paper.bounds.height>0 else{return};pickAction(CGPoint(x:p.x/paper.bounds.width,y:p.y/paper.bounds.height))}
    private func hideCursor(){CATransaction.begin();CATransaction.setDisableActions(true);hoverRing.isHidden=true;hoverTip.isHidden=true;CATransaction.commit()}
    private var showsNibDirection = true
    private var tipOffset: CGFloat = 0
    private var tipUsesAzimuth = false
    /// Hover shows the brush's own tip, filled with the ink and turned as the nib will be,
    /// for brushes with a shaped tip and for flat-nib vector ink.
    private let hoverTip = CALayer()
    private let hoverTipMask = CALayer()
    private var hoverTipShape: Data?
    private var hoverNib: VectorNib?
    private var hoverInk = UIColor.black
    private var hoverUsesRoll = false
    private static let tipContext = CIContext()
    private static func tipMask(_ data: Data, invert: Bool) -> CGImage? {
        guard var image = CIImage(data: data) else { return nil }
        if invert { image = image.applyingFilter("CIColorInvert") }
        image = image.applyingFilter("CIMaskToAlpha")
        return tipContext.createCGImage(image, from: image.extent)
    }
    private func configureHoverTip(page p: DomainPage, diameter: Double, selected: UUID?, brush: NativeBrush?, ink: UIColor, erasing: Bool) {
        hoverInk = ink
        hoverUsesRoll = brush?.settings.followsRoll == true
        let layer = LayerTree.find(p.layers, selected)
        let profile = layer?.kind == .vectorInk && !erasing ? layer?.vectorBrushProfile : nil
        let nib = UserDefaults.standard.bool(forKey: "grimoire.parallel.continuous")
            ? PenFeel.continuousParallel(profile, diameter: diameter)?.nib : profile?.nib
        hoverNib = nib
        if let nib { tipOffset = CGFloat(nib.angle); tipUsesAzimuth = nib.followsAzimuth }
        let shape = erasing || nib != nil ? nil : brush?.shape
        if shape != hoverTipShape {
            hoverTipShape = shape
            hoverTipMask.contents = shape.flatMap { Self.tipMask($0, invert: brush?.settings.invert == true) }
        }
    }

    /// iPadOS's hover height, 0 touching to 1 at the edge of hover; the cursor sharpens as it nears.
    private var hoverHeight: CGFloat = 0
    private func drawCursor(at p: CGPoint, roll: CGFloat?, azimuth: CGFloat) {
        guard paper.bounds.contains(p) else {hideCursor();return}
        let diameter=max(2/max(scale,0.08),hoverSize)
        CATransaction.begin();CATransaction.setDisableActions(true)
        let depth = Float(HoverDepth.opacity(height: Double(hoverHeight)))
        hoverRing.opacity = depth
        hoverTip.opacity = depth
        if showsNibDirection, hoverNib != nil || (hoverTipShape != nil && hoverTipMask.contents != nil) {
            // A flat nib that follows the barrel turns here as it will on the page.
            let nibRoll: CGFloat = hoverNib?.followsRoll == true
                ? CGFloat(BarrelSession.session(in: window).hover(roll.map { Double($0) }, relative: hoverNib?.relativeRoll == true)) : 0
            let turn = tipOffset + (tipUsesAzimuth ? azimuth : 0) + (hoverNib == nil && hoverUsesRoll ? roll ?? 0 : nibRoll)
            let thickness = hoverNib.map { max(1.5 / max(scale, 0.08), diameter * CGFloat($0.thickness)) } ?? diameter
            hoverTip.mask = hoverNib == nil ? hoverTipMask : nil
            hoverTip.setAffineTransform(.identity)
            hoverTip.bounds = CGRect(x: 0, y: 0, width: diameter, height: thickness)
            hoverTipMask.frame = hoverTip.bounds
            hoverTip.position = p
            hoverTip.setAffineTransform(CGAffineTransform(rotationAngle: turn))
            hoverTip.backgroundColor = hoverInk.withAlphaComponent(0.6).cgColor
            hoverTip.isHidden = false
            hoverRing.isHidden = true
            CATransaction.commit()
            return
        }
        hoverTip.isHidden = true
        let outline = UIBezierPath(ovalIn: CGRect(x: p.x - diameter/2, y: p.y - diameter/2,
                                                  width: diameter, height: diameter))
        if showsNibDirection, let roll {
            // An asymmetric pointer stays readable even for hairline pen sizes.
            let length = max(diameter / 2, 6 / max(scale, 0.08))
            let pointer = UIBezierPath()
            pointer.move(to: .zero)
            pointer.addLine(to: CGPoint(x: length, y: 0))
            pointer.addLine(to: CGPoint(x: length * 0.68, y: -length * 0.25))
            pointer.apply(CGAffineTransform(translationX: p.x, y: p.y)
                .rotated(by: roll + tipOffset + (tipUsesAzimuth ? azimuth : 0)))
            outline.append(pointer)
        }
        hoverRing.frame = paper.bounds
        hoverRing.path = outline.cgPath
        hoverRing.lineWidth = 1.2 / max(scale, 0.08)
        hoverRing.isHidden = false
        CATransaction.commit()
    }
    private func contactChanged(_ point:CGPoint?){
        if point == nil { WritingSound.shared.lifted() }
        lastPencilActivity = ProcessInfo.processInfo.systemUptime
        if pencilContact != (point != nil) {
            pencilContact = point != nil
            onWritingContact?(pencilContact)
        }
        if point != nil {latestHover=nil;hoverHeight=0;endGuidePeek();endHoverGestures();tapAreasView.outline(at:nil,scale:scale)}
        PencilPreviewActivity.contact(point != nil)
        if effectsPage != nil {refreshEffectsPreview()}
        guard showContactCursor,let point else{hideCursor();return}
        let touch = contactObserver.pencil
        var roll: CGFloat?
        if #available(iOS 17.5, *) { roll = touch?.rollAngle }
        drawCursor(at: paper.convert(point, from: self), roll: roll,
                   azimuth: touch?.azimuthAngle(in: paper) ?? 0)
    }
    @objc private func hovered(_ recognizer:UIHoverGestureRecognizer){
        // Hover termination can arrive just after contact starts. Never let
        // that event hide or reposition the contact cursor.
        guard !pencilContact else{return}
        guard recognizer.state == .began || recognizer.state == .changed else{latestHover=nil;hideCursor();endGuidePeek();endHoverGestures();tapAreasView.outline(at:nil,scale:scale);return}
        lastPencilActivity = ProcessInfo.processInfo.systemUptime
        latestHover=recognizer.location(in:self)
        hoverHeight = recognizer.zOffset
        tapAreasView.outline(at: recognizer.location(in: paper), scale: scale)
        peekGuides(altitude: recognizer.altitudeAngle)
        hoverGestures(at: recognizer.location(in: self), height: recognizer.zOffset)
        if showContactCursor {
            var roll: CGFloat?
            if #available(iOS 17.5, *) { roll = recognizer.rollAngle }
            drawCursor(at: recognizer.location(in: paper), roll: roll,
                       azimuth: recognizer.azimuthAngle(in: paper))
        }
    }
    private var squeezeAction:(CGPoint?)->Void = {_ in}
    private var latestHover:CGPoint?
    private var squeezeHover:CGPoint?
    private var transformAction:(UUID,LayerTransform)->Void = {_,_ in}
    private var transformID:UUID?
    private var transformValue=LayerTransform()
    private let lassoOutline=CAShapeLayer()
    private var lassoRotationSnap: Double?
    /// Command mode (E7): one Pencil stroke over the page is read as a symbol, not drawn as ink.
    private var commandView: CommandStrokeView?
    func configureCommand(_ on: Bool, tint: UIColor, onStroke: @escaping ([SigilPoint]) -> Void, onCancel: @escaping () -> Void) {
        guard on else { commandView?.removeFromSuperview(); commandView = nil; return }
        let view = commandView ?? CommandStrokeView(frame: bounds)
        if commandView == nil {
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(view)
            commandView = view
            hideCursor()
        }
        view.frame = bounds
        view.tint = tint
        bringSubviewToFront(view)
        // Points as fractions of the page, so the workspace can place what a symbol adds.
        view.onStroke = { [weak self, weak view] points in
            guard let self, let view, self.paper.bounds.width > 0, self.paper.bounds.height > 0 else { return }
            let size = self.paper.bounds.size
            onStroke(points.map { p in
                let q = self.paper.convert(p, from: view)
                return SigilPoint(Double(q.x / size.width), Double(q.y / size.height))
            })
        }
        view.onCancel = onCancel
    }
    private lazy var lassoGesture=UIPanGestureRecognizer(target:self,action:#selector(handleLasso(_:)))
    private var lassoLayer:UUID?
    private var lassoRegion:LassoRegion?
    /// Triangle and polar paper, built once per style, spacing and page size (E10).
    private struct GridPaperKey: Equatable { var style: String; var spacing, width, height: Double }
    private var guidesStyle: GridPaperKey?
    private var guidesGrid: UIBezierPath?
    private var lassoTransform=LassoTransform()
    private var lassoPoints:[LassoPoint]=[]
    private var lassoStart=LassoTransform()
    private var lassoMoving=false
    private var lassoSelect:(LassoRegion?)->Void = {_ in}
    private var lassoMove:(LassoTransform)->Void = {_ in}
    /// Corner handle to resize and top handle to rotate a selection, with Pencil or a finger.
    private enum SelectionHandle { case scale, rotate }
    private let lassoHandles = CAShapeLayer()
    private lazy var handleGesture = UIPanGestureRecognizer(target: self, action: #selector(dragHandle(_:)))
    private var handleDrag: (handle: SelectionHandle, start: CGPoint)?
    private var movingLayer=false
    private var dragStart=LayerTransform()
    private lazy var moveGesture=UIPanGestureRecognizer(target:self,action:#selector(moveLayer(_:)))
    private let paper = PaperSheetView()
    private let rulingBaseline = CAShapeLayer()
    private let rulingDetails = CAShapeLayer()
    private var previousRuling: CalligraphyRuling?
    private var rulingSize = CGSize.zero

    /// Holding the Pencil flat over the page shows the guides while it stays flat (E7).
    var flatPencilGuides = false { didSet { if !flatPencilGuides { endGuidePeek() } } }
    private var flatGuides = FlatPencilGuides()
    private var peekingGuides = false
    private var pageRuling: CalligraphyRuling?
    private func peekGuides(altitude: CGFloat) {
        guard flatPencilGuides else { return }
        let shown = flatGuides.update(altitude: Double(altitude), time: CACurrentMediaTime())
        guard shown != peekingGuides else { return }
        peekingGuides = shown
        if shown { pencilSnapFeedback(at: latestHover ?? CGPoint(x: bounds.midX, y: bounds.midY)) }
        updateRuling(pageRuling)
    }
    private func endGuidePeek() {
        flatGuides.end()
        guard peekingGuides else { return }
        peekingGuides = false
        updateRuling(pageRuling)
    }
    /// A tick felt in Apple Pencil Pro, or on the iPad with other Pencils.
    func pencilSnapFeedback(at point: CGPoint) {
        guard Haptics.enabled else { return }
        if #available(iOS 17.5, *) { UICanvasFeedbackGenerator(view: self).alignmentOccurred(at: point) }
        else { UISelectionFeedbackGenerator().selectionChanged() }
    }

    // MARK: Hover previews and air gestures (E7)

    /// Held high, a quick sideways sweep turns the page and a small loop opens quick actions.
    var airGestures = false { didSet { if !airGestures { air.reset() } } }
    /// The gesture and where it happened, in window coordinates.
    var onAirGesture: ((AirGesture, CGPoint) -> Void)?
    /// Hovering still asks what is under the tip: page fraction and window point, or nil to hide.
    var onHoverPreview: ((SigilPoint?, CGPoint?) -> Void)?
    private var dwell = HoverDwell()
    private var air = AirGestureDetector()

    private func hoverGestures(at point: CGPoint, height: CGFloat) {
        let time = CACurrentMediaTime()
        if airGestures, let gesture = air.update(x: Double(point.x), y: Double(point.y), height: Double(height), time: time) {
            var at = point
            if case .circle(let x, let y) = gesture { at = CGPoint(x: x, y: y) }
            showDwell(dwell.end())
            pencilSnapFeedback(at: at)
            if let window { onAirGesture?(gesture, convert(at, to: window)) }
            return
        }
        if onHoverPreview != nil { showDwell(dwell.update(x: Double(point.x), y: Double(point.y), time: time)) }
    }

    private func endHoverGestures() {
        air.reset()
        showDwell(dwell.end())
    }

    private func showDwell(_ change: HoverDwell.Change) {
        switch change {
        case .none: break
        case .hide: onHoverPreview?(nil, nil)
        case .show(let x, let y):
            let point = CGPoint(x: x, y: y)
            guard let window, paper.bounds.width > 0, paper.bounds.height > 0 else { return }
            let q = paper.convert(point, from: self)
            guard paper.bounds.contains(q) else { return }
            onHoverPreview?(SigilPoint(Double(q.x / paper.bounds.width), Double(q.y / paper.bounds.height)), convert(point, to: window))
        }
    }

    private func updateRuling(_ stored: CalligraphyRuling?) {
        pageRuling = stored
        var ruling = stored
        if peekingGuides { var shown = stored.flatMap { $0.valid ? $0 : nil } ?? CalligraphyRuling(); shown.visible = true; ruling = shown }
        guard ruling != previousRuling || paper.bounds.size != rulingSize else { return }
        previousRuling = ruling
        rulingSize = paper.bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let ruling, ruling.visible, ruling.valid else {
            rulingBaseline.path = nil
            rulingDetails.path = nil
            return
        }
        let paths = ruling.paths(in: rulingSize)
        rulingBaseline.path = paths.baseline
        rulingDetails.path = paths.light
        rulingBaseline.opacity = Float(ruling.opacity)
        rulingDetails.opacity = Float(ruling.opacity * 0.55)
    }

    private var shownFinish: PaperFinish?
    private var shownGrain: GrainStrength?
    private let guides = CAShapeLayer()
    private let pdfPaper = UIImageView()
    private let customPaper=UIImageView()
    private let tracing=UIImageView()
    var wideGamut=false
    var liveMasks = false
    var shapedEraser=false
    private var liveCompositor:LivePageCompositor?
    private let effectsPreview=UIImageView()
    private let effectsWarning=UILabel()
    private var effectsPage:DomainPage?
    private var effectsTask:Task<Void,Never>?
    private var effectsRenderedPage:DomainPage?
    private var effectsDimension=0
    private var effectsSuspended=false
    private var effectsWideGamut=false
    private var effectsLiveMasks = false
    private var effectsSelected:UUID?
    private func refreshEffectsPreview(){
        effectsTask?.cancel();effectsTask=nil
        guard let p=effectsPage,!effectsSuspended,!pencilContact,!movingLayer else{effectsPreview.isHidden=true;effectsWarning.isHidden=true;return}
        let dimension=max(1024,min(2048,Int((max(p.width,p.height)*Double(scale)*Double(window?.screen.scale ?? traitCollection.displayScale)).rounded(.up))))
        if effectsRenderedPage==p,effectsDimension==dimension,effectsPreview.image != nil{effectsPreview.isHidden=false;effectsWarning.isHidden=true;return}
        effectsPreview.isHidden=true;effectsWarning.isHidden=true
        effectsTask=Task { @MainActor [weak self] in
            do {try await Task.sleep(nanoseconds:250_000_000);while !PencilPreviewActivity.isIdle {try await Task.sleep(nanoseconds:150_000_000)};try Task.checkCancellation()}catch{return}
            guard let self,self.effectsPage==p,!self.pencilContact,!self.effectsSuspended,!self.movingLayer else{return}
            if self.liveCompositor?.alpha == 1 {self.effectsPreview.isHidden=true;self.effectsWarning.isHidden=true;return}
            let interval = RenderingDiagnostics.signposter.beginInterval("Settled composition")
            // Notes and clips are live views above the page, so the settled picture leaves them out.
            let image=LayerEffectRendering.preview(p.withoutAttachments,maxDimension:dimension)
            RenderingDiagnostics.signposter.endInterval("Settled composition", interval)
            guard !Task.isCancelled else{return}
            self.effectsRenderedPage=p;self.effectsDimension=dimension;self.effectsPreview.image=image;self.effectsPreview.isHidden=image==nil;self.effectsWarning.isHidden=image != nil
        }
    }
    private var compositorPage:UUID?
    private var paperData:Data?
    private var referenceData:Data?
    private var writingWindow:WritingViewport?
    func setWritingWindow(_ next:WritingViewport?){guard next != writingWindow else{return};writingWindow=next;reset()}
    func configureWritingAdvance(_ advance: ((WritingViewport) -> Void)?, page: DomainPage, selected: UUID?) {
        guard let advance, let selected else {
            contactObserver.ended = nil
            return
        }
        let pageID = page.id, pageWidth = page.width, pageHeight = page.height, spacing = page.guideSpacing
        contactObserver.ended = { [weak self] point in
            guard let self, let current = self.writingWindow, self.bounds.contains(point),
                  let layer = self.views[selected], layer.isUserInteractionEnabled else { return }
            let location = self.paper.convert(point, from: self)
            guard self.paper.bounds.contains(location) else { return }
            let visibleWidth = Double(self.bounds.width / self.scale) / pageWidth
            let next = current.advancing(at: Double(location.x) / pageWidth, visibleWidth: visibleWidth,
                                         pageHeight: pageHeight, spacing: spacing)
            guard next != current else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.pageID == pageID, self.writingWindow == current, !self.pencilContact else { return }
                advance(next)
            }
        }
    }
    // Writing zoom is relative to page width, independent of the saved notes zoom.
    private func writingScale(for zoom: Double) -> CGFloat {
        min(8, bounds.width / paper.bounds.width * CGFloat(zoom))
    }

    func visibleWritingWidth(for zoom: Double) -> Double {
        guard bounds.width > 0, paper.bounds.width > 0 else { return 1 / max(1, zoom) }
        return Double(bounds.width / (writingScale(for: zoom) * paper.bounds.width))
    }

    private func applyWritingWindow() {
        guard let window = writingWindow else { return }
        scale = writingScale(for: window.zoom)
        angle = 0
        apply()
        let point = paper.convert(CGPoint(x: paper.bounds.width * CGFloat(window.x),
                                          y: paper.bounds.height * CGFloat(window.y)), to: self)
        paper.center = CGPoint(x: paper.center.x + bounds.midX - point.x,
                               y: paper.center.y + bounds.midY - point.y)
    }
    private var backgroundData:Data?
    private var previewBudget:PagePixels?
    private var previewIsShared=false
    private func interactiveTarget(_ full:PagePixels)->PagePixels {
        if previewIsShared {return full}
        return InteractivePreview.pixels(full:full,logicalWidth:Double(paper.bounds.width),logicalHeight:Double(paper.bounds.height),zoom:Double(scale),displayScale:Double(window?.screen.scale ?? traitCollection.displayScale))
    }
    private func refreshPreviewResolution(){
        viewportDidSettle()
        if effectsPage != nil{refreshEffectsPreview()}
        guard let full=previewBudget else{return}
        let px=interactiveTarget(full)
        for v in views.values {guard let metal=v as? MTKView,!metal.isHidden else{continue};var ancestor=metal.superview;var hidden=false;while let a=ancestor,a !== paper{if a.isHidden || a.alpha==0{hidden=true;break};ancestor=a.superview};if hidden{continue};let target=CGSize(width:px.width,height:px.height);if metal.drawableSize != target {metal.drawableSize=target;metal.setNeedsDisplay()}}
    }
    private var views: [UUID:UIView] = [:]
    private var payloads: [UUID:Data] = [:]
    private var viewKinds: [UUID:DomainLayerKind] = [:]
    private var maskPayloads: [UUID:Data] = [:]
    private var vectorMasks:[UUID:VectorLayerMask]=[:]
    private var pageID: UUID?
    private var callback: ((UUID,UUID,Data)->Void)?
    private var loading = false
    private var fittedLine: CGFloat?
    private lazy var pageDoubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTappedPage(_:)))

    @objc private func doubleTappedPage(_ gesture: UITapGestureRecognizer) {
        let location = gesture.location(in: paper)
        guard !embedded, writingWindow == nil, !pencilContact, !moveGesture.isEnabled,
              !pickGesture.isEnabled, paper.bounds.contains(location) else { return }
        if fittedLine != nil {
            reset()
        } else {
            fitPageWidth(line: location.y, screenY: gesture.location(in: self).y)
        }
    }

    private func fitPageWidth(line: CGFloat, screenY: CGFloat) {
        guard let fit = PageWidthFit.placement(pageWidth: Double(paper.bounds.width),
            pageHeight: Double(paper.bounds.height), width: Double(bounds.width), height: Double(bounds.height),
            pageY: Double(line), screenY: Double(screenY - bounds.minY)) else { return }
        previous = nil
        scale = CGFloat(fit.scale)
        angle = 0
        paper.center = CGPoint(x: bounds.midX, y: bounds.minY + CGFloat(fit.centerY))
        apply()
        fittedLine = paper.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: self).y
        refreshPreviewResolution()
    }

    private var lastFit = -1
    private var lastBounds = CGRect.zero
    private var hasCustomViewport = false
    private var scale: CGFloat = 1, angle: CGFloat = 0
    private var previous: (CGPoint,CGFloat,CGFloat)?
    private var embedded=false
    /// The page sits at the top of the view rather than in its middle, as in the narrow notes
    /// panel beside a book, where a page fitted by its width would float with space above it.
    var alignsPageToTop = false {
        didSet { if alignsPageToTop != oldValue && !hasCustomViewport { reset() } }
    }
    private lazy var viewportPan=UIPanGestureRecognizer(target:self,action:#selector(pan(_:)))
    func setEmbedded(_ value:Bool){
        if embedded != value {embedded=value;viewportPan.isEnabled = !value;reset()}
        if value { configureParentScroll() }
    }
    override func didMoveToWindow(){super.didMoveToWindow();if window == nil {curlLink?.invalidate();curlLink=nil};if window == nil {effectsTask?.cancel();latestHover=nil;squeezeHover=nil;if pencilContact {contactChanged(nil)}};if embedded {configureParentScroll()};if window != nil && effectsPage != nil {refreshEffectsPreview()};if window != nil && PenVerification.enabled {PenVerification.attach(self)}}
    /// Continuous scrolling: strokes written past the foot of the page go on to the next (KAN-21).
    var pageBreak: (gap: Double, scale: Double, carry: ([VectorInkStroke]) -> Void)?
    /// The ink view of the layer in use, for the simulator's pen check (KAN-99).
    var writingInk: VectorInkView? { transformID.flatMap { views[$0] as? VectorInkView } ?? views.values.compactMap { $0 as? VectorInkView }.first }
    private func configureParentScroll(){
        var ancestor=superview
        while let view=ancestor {
            if let scroll=view as? UIScrollView {
                scroll.panGestureRecognizer.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.direct.rawValue)]
                scroll.delaysContentTouches=false;return
            }
            ancestor=view.superview
        }
    }
    override init(frame: CGRect) {
        super.init(frame:frame); backgroundColor = ReleaseAppearance.desk; clipsToBounds=true
        paper.backgroundColor=UIColor(red:0.96,green:0.94,blue:0.89,alpha:1); paper.clipsToBounds=true; addSubview(paper); paper.configureShadow(); insertSubview(paper.shadow, belowSubview: paper); paper.shadow.layer.addSublayer(stackEdges); pdfPaper.contentMode = .scaleAspectFit;pdfPaper.isUserInteractionEnabled=false;paper.addSubview(pdfPaper);customPaper.isUserInteractionEnabled=false;customPaper.contentMode = .scaleToFill;paper.insertSubview(customPaper,belowSubview:pdfPaper);paper.addSubview(tracing);tracing.isUserInteractionEnabled=false;tracing.contentMode = .scaleAspectFit;tracing.layer.zPosition=9000;paper.layer.addSublayer(guides); effectsPreview.isUserInteractionEnabled=false;effectsPreview.contentMode = .scaleToFill;effectsPreview.layer.zPosition=7999;effectsPreview.isHidden=true;paper.addSubview(effectsPreview);effectsWarning.text="Layer effects preview unavailable";effectsWarning.font = .systemFont(ofSize:14,weight:.semibold);effectsWarning.textColor = .systemRed;effectsWarning.backgroundColor = .systemBackground;effectsWarning.textAlignment = .center;effectsWarning.layer.zPosition=7999.5;effectsWarning.isUserInteractionEnabled=false;effectsWarning.isHidden=true;paper.addSubview(effectsWarning); guides.strokeColor = UIColor.gray.withAlphaComponent(0.24).cgColor; guides.fillColor = nil; guides.lineWidth = 0.7
        addSubview(paper.decorations); paper.decorations.backgroundColor = .clear; paper.decorations.addSubview(tapAreasView); paper.decorations.addSubview(attachmentsView); paper.decorations.addSubview(ribbon); ribbon.isHidden = true
        fingerPan.minimumNumberOfTouches = 1; fingerPan.maximumNumberOfTouches = 1
        // The Pencil reaches it only while the companion pad's Move page is held (E20).
        fingerPan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue), NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        fingerPan.cancelsTouchesInView = false; fingerPan.delegate = self; addGestureRecognizer(fingerPan)
        NotificationCenter.default.addObserver(self, selector: #selector(padZoomed(_:)), name: Self.padZoom, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(fitRequested(_:)), name: Self.fitPage, object: nil)
        for guide in [rulingBaseline, rulingDetails] {
            guide.fillColor = nil
            guide.strokeColor = UIColor(red: 0.36, green: 0.23, blue: 0.41, alpha: 1).cgColor
            guide.lineWidth = guide === rulingBaseline ? 1 : 0.75
            guide.zPosition = 9500
            paper.layer.addSublayer(guide)
        }
        pageOnlyHold.numberOfTouchesRequired = 2
        pageOnlyHold.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        pageOnlyHold.cancelsTouchesInView = false
        pageOnlyHold.delegate = self
        pageOnlyHold.isEnabled = false
        addGestureRecognizer(pageOnlyHold)
        pageDoubleTap.numberOfTapsRequired = 2
        pageDoubleTap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        pageDoubleTap.cancelsTouchesInView = false
        pageDoubleTap.delaysTouchesEnded = false
        pageDoubleTap.delegate = self
        addGestureRecognizer(pageDoubleTap)
        for (gesture, touch) in [(areaTap, UITouch.TouchType.direct), (areaPencilTap, UITouch.TouchType.pencil)] {
            gesture.allowedTouchTypes = [NSNumber(value: touch.rawValue)]
            gesture.cancelsTouchesInView = false
            gesture.delaysTouchesEnded = false
            gesture.delegate = self
            gesture.isEnabled = false
            addGestureRecognizer(gesture)
        }
        areaTap.require(toFail: pageDoubleTap)
        let g=viewportPan; g.minimumNumberOfTouches=2; g.maximumNumberOfTouches=2; g.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.direct.rawValue)]; g.delegate=self; g.cancelsTouchesInView=false; addGestureRecognizer(g)
        for (gesture,count) in [(undoGesture,2),(redoGesture,3)] {gesture.numberOfTouchesRequired=count;gesture.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.direct.rawValue)];gesture.cancelsTouchesInView=false;gesture.delegate=self;addGestureRecognizer(gesture)}
        undoGesture.require(toFail:redoGesture);undoGesture.require(toFail:g)
        pickGesture.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.direct.rawValue),NSNumber(value:UITouch.TouchType.pencil.rawValue)];pickGesture.isEnabled=false;addGestureRecognizer(pickGesture)
        colorHold.numberOfTouchesRequired = 1
        colorHold.minimumPressDuration = 0.45
        colorHold.allowableMovement = 8
        colorHold.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        colorHold.cancelsTouchesInView = false
        colorHold.delegate = self
        colorHold.isEnabled = false
        addGestureRecognizer(colorHold)
        hoverGesture.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.pencil.rawValue)];hoverGesture.cancelsTouchesInView=false;hoverGesture.delaysTouchesBegan=false;hoverGesture.delaysTouchesEnded=false;hoverGesture.delegate=self;addGestureRecognizer(hoverGesture)
        contactObserver.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.pencil.rawValue)];contactObserver.cancelsTouchesInView=false;contactObserver.delaysTouchesBegan=false;contactObserver.delaysTouchesEnded=false;contactObserver.delegate=self;contactObserver.contact={[weak self] point in self?.contactChanged(point)};contactObserver.motion={ speed, pressure in WritingSound.shared.writing(speed: speed, pressure: pressure) };addGestureRecognizer(contactObserver)
        hoverRing.strokeColor=UIColor.darkGray.cgColor;hoverRing.fillColor=nil;hoverRing.zPosition=11000;hoverRing.isHidden=true;paper.layer.addSublayer(hoverRing)
        hoverTip.zPosition=10999;hoverTip.isHidden=true;hoverTip.mask=hoverTipMask;paper.layer.addSublayer(hoverTip)
        let pencil=UIPencilInteraction();pencil.delegate=self;addInteraction(pencil)
        moveGesture.minimumNumberOfTouches=1;moveGesture.maximumNumberOfTouches=1;moveGesture.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.direct.rawValue),NSNumber(value:UITouch.TouchType.pencil.rawValue)];moveGesture.isEnabled=false;addGestureRecognizer(moveGesture)
        lassoGesture.maximumNumberOfTouches=1;lassoGesture.allowedTouchTypes=[NSNumber(value:UITouch.TouchType.pencil.rawValue)];lassoGesture.isEnabled=false;addGestureRecognizer(lassoGesture)
        lassoOutline.fillColor=UIColor.systemBlue.withAlphaComponent(0.08).cgColor;lassoOutline.strokeColor=UIColor.systemBlue.cgColor;lassoOutline.lineDashPattern=[6,4];lassoOutline.zPosition=10000;paper.layer.addSublayer(lassoOutline)
        lassoHandles.fillColor = UIColor.white.cgColor; lassoHandles.strokeColor = UIColor.systemBlue.cgColor; lassoHandles.zPosition = 10001; paper.layer.addSublayer(lassoHandles)
        handleGesture.maximumNumberOfTouches = 1; handleGesture.delegate = self; handleGesture.isEnabled = false; addGestureRecognizer(handleGesture)
    }
    required init?(coder:NSCoder){fatalError()}
    override func layoutSubviews(){
        super.layoutSubviews()
        guard lastBounds != bounds, bounds.width > 0, bounds.height > 0 else { return }
        let oldCenter = CGPoint(x: lastBounds.midX, y: lastBounds.midY)
        let oldPageCenter = hasCustomViewport && !lastBounds.isEmpty
            ? paper.convert(oldCenter, from: self) : nil
        lastBounds = bounds
        if let line = fittedLine {
            fitPageWidth(line: line, screenY: bounds.midY)
        } else if let oldPageCenter, !embedded, writingWindow == nil {
            previous = nil
            centerPagePoint(oldPageCenter)
            refreshPreviewResolution()
        } else {
            reset()
        }
        revealObject(pendingObjectFocus)
        restoreReadingPosition()
    }
    private func reset(){fittedLine=nil;hasCustomViewport=false;viewportDidSettle();guard paper.bounds.width>0,paper.bounds.height>0,bounds.width>0,bounds.height>0 else{return};scale=fitScale;angle=0;paper.center=CGPoint(x:bounds.midX,y:alignsPageToTop ? min(bounds.midY,12+paper.bounds.height*scale/2) : bounds.midY)
        if alignsPageToTop { placeNotesPage() }
        apply();applyWritingWindow();previous=nil;refreshPreviewResolution()}
    /// The whole page in view.
    private var fitScale: CGFloat { min(bounds.width/paper.bounds.width,bounds.height/paper.bounds.height)*(embedded ? 1 : 0.96) }
    /// Notes fit the page's width, not the whole page: below a book in portrait the panel is
    /// wide and short, and the whole page would be too small to write on.
    private var notesFitScale: CGFloat { bounds.width/paper.bounds.width*(embedded ? 1 : 0.96) }
    /// Notes beside a book keep the zoom they were given, as a multiple of the whole page in
    /// view, across page turns, new pages and the panel's width; a page wider than the panel
    /// starts at its left edge, where writing starts.
    var notesBookID: UUID? {
        didSet { if oldValue != notesBookID && alignsPageToTop { reset() } }
    }
    var pairZoom: Double?
    var savePairZoom: ((Double) -> Void)?
    static let notesZoomKey = "grimoire.notes.zoom"
    private var notesZoom: CGFloat {
        get {
            let fallback = UserDefaults.standard.object(forKey: Self.notesZoomKey) as? Double ?? 1
            return CGFloat(max(1, min(6, pairZoom ?? fallback)))
        }
        set {
            let zoom = Double(max(1, min(6, newValue)))
            guard notesBookID != nil, pairZoom != zoom else { return }
            pairZoom = zoom
            savePairZoom?(zoom)
        }
    }
    private func placeNotesPage() {
        scale = notesFitScale * notesZoom
        let width = paper.bounds.width * scale, height = paper.bounds.height * scale
        let x = width > bounds.width ? bounds.minX + width / 2 : bounds.midX
        paper.center = CGPoint(x: x, y: min(bounds.midY, 12 + height / 2))
    }
    /// After a pinch or a zoom button in the notes panel, that zoom is the one kept.
    private func rememberNotesZoom() {
        guard alignsPageToTop, notesFitScale > 0 else { return }
        notesZoom = scale / notesFitScale
    }
    private func apply(){paper.transform=CGAffineTransform(rotationAngle:angle).scaledBy(x:scale,y:scale);for view in views.values{if let paint=view as? AdvancedPaintView{let unit=view.convert(CGPoint(x:1,y:0),to:self),origin=view.convert(CGPoint.zero,to:self);let localScale=hypot(unit.x-origin.x,unit.y-origin.y)/max(0.001,scale);paint.inputScreenScale=Float(max(0.08,scale*localScale))}}}
    func update(_ p:DomainPage,_ selected:UUID?,_ fit:Int,_ eraseInk:Bool,_ smudgeInk:Bool,_ liveSize:Double,_ liveOpacity:Double,_ liveColor:UIColor,_ liveBrush:NativeBrush?,_ transforming:Bool,_ onTap:@escaping()->Void,_ onSqueeze:@escaping(CGPoint?)->Void,_ onTransform:@escaping(UUID,LayerTransform)->Void,_ changed:@escaping(UUID,UUID,Data)->Void){
        showsNibDirection = !eraseInk && !smudgeInk
        configureHighlightErasing(page: p, erasing: eraseInk, diameter: liveSize)
        tipOffset = CGFloat(liveBrush?.settings.advanced?.fixedTipAngle ?? 0)
        tipUsesAzimuth = liveBrush?.settings.advanced?.shapeAzimuth == true
        configureHoverTip(page: p, diameter: liveSize, selected: selected, brush: liveBrush, ink: liveColor, erasing: eraseInk || smudgeInk)
        tapAction=onTap;squeezeAction=onSqueeze;transformAction=onTransform;moveGesture.isEnabled=transforming;transformID=selected; if !movingLayer {transformValue=LayerTree.find(p.layers,selected)?.transform ?? LayerTransform()};callback=changed; loading=true; defer { loading=false }
        let resized = pageID == p.id && paper.bounds.size != CGSize(width: CGFloat(p.width), height: CGFloat(p.height))
        let oldHeight = paper.bounds.height
        if pageID != p.id || resized {latestHover=nil;squeezeHover=nil;previewBudget=nil;views.values.forEach{$0.removeFromSuperview()};views.removeAll();viewKinds.removeAll();payloads.removeAll();maskPayloads.removeAll();vectorMasks.removeAll();effectsRenderedPage=nil;effectsPreview.image=nil;pageID=p.id;paper.bounds=CGRect(x:0,y:0,width:CGFloat(p.width),height:CGFloat(p.height))
            if resized {
                // An endless page grew at its foot: keep its top where it was on screen.
                let shift = CGPoint(x: 0, y: (CGFloat(p.height) - oldHeight) / 2).applying(paper.transform)
                paper.center = CGPoint(x: paper.center.x + shift.x, y: paper.center.y + shift.y)
            } else { reset() }
        }
        customPaper.frame=paper.bounds;tracing.frame=paper.bounds
        let finish = PaperFinish(stored: p.paperFinish)
        let grain = GrainStrength(stored: p.grainPercent)
        if finish != shownFinish || grain != shownGrain {
            shownFinish = finish
            shownGrain = grain
            paper.backgroundColor = PaperTexture.patternColor(finish, strength: grain)
        }
        if paperData != p.paperBackground {paperData=p.paperBackground;customPaper.image=paperData.flatMap{UIImage(data:$0)}}
        if referenceData != p.referenceImage {referenceData=p.referenceImage;tracing.image=referenceData.flatMap{UIImage(data:$0)}}
        customPaper.isHidden=p.paperBackground == nil;tracing.isHidden=p.referenceImage == nil;tracing.alpha=CGFloat(p.tracingOpacity)
        pdfPaper.frame=paper.bounds
        if backgroundData != p.pdfBackground {backgroundData=p.pdfBackground;pdfPaper.image=PDFNotebook.preview(p)}
        pdfPaper.isHidden = p.pdfBackground == nil
        let path = UIBezierPath()
        if p.paperStyle == "Ruled" || p.paperStyle == "Grid" { for y in stride(from: CGFloat(p.guideSpacing), to: paper.bounds.height, by: CGFloat(p.guideSpacing)) { path.move(to: CGPoint(x:0,y:y)); path.addLine(to:CGPoint(x:paper.bounds.width,y:y)) } }
        if p.paperStyle == "Grid" { for x in stride(from: CGFloat(p.guideSpacing), to: paper.bounds.width, by: CGFloat(p.guideSpacing)) { path.move(to:CGPoint(x:x,y:0)); path.addLine(to:CGPoint(x:x,y:paper.bounds.height)) } }
        if p.paperStyle == "Dotted" {for y in stride(from:CGFloat(p.guideSpacing),to:paper.bounds.height,by:CGFloat(p.guideSpacing)){for x in stride(from:CGFloat(p.guideSpacing),to:paper.bounds.width,by:CGFloat(p.guideSpacing)){path.append(UIBezierPath(ovalIn:CGRect(x:x,y:y,width:1,height:1)))}}}
        if let style = p.paperStyle, GridPaper.styles.contains(style),
           guidesStyle != GridPaperKey(style: style, spacing: p.guideSpacing, width: p.width, height: p.height) {
            guidesStyle = GridPaperKey(style: style, spacing: p.guideSpacing, width: p.width, height: p.height)
            let grid = UIBezierPath()
            for line in GridPaper.lines(style: style, spacing: p.guideSpacing, width: p.width, height: p.height) {
                guard let first = line.first else { continue }
                grid.move(to: first.cg)
                for point in line.dropFirst() { grid.addLine(to: point.cg) }
            }
            guidesGrid = grid
        }
        if let style = p.paperStyle, GridPaper.styles.contains(style), let grid = guidesGrid { path.append(grid) }
        updateRuling(p.ruling)
        guides.frame=paper.bounds; guides.path=path.cgPath
        let effectSource=LayerEffects.needsComposite(p.layers) ? p:nil
        let changedEffects=effectsPage != effectSource || effectsSuspended != transforming || effectsWideGamut != wideGamut || effectsLiveMasks != liveMasks || effectsSelected != selected
        effectsPage=effectSource;effectsSuspended=transforming;effectsWideGamut=wideGamut;effectsLiveMasks=liveMasks;effectsSelected=selected;effectsPreview.frame=paper.bounds;effectsWarning.frame=CGRect(x:0,y:0,width:paper.bounds.width,height:32)
        if changedEffects{refreshEffectsPreview()}
        let expanded = HybridCompositionPlan.supportsLiveMasks(page: p, selected: selected, enabled: liveMasks,
                                                               transforming: transforming)
        let visible = p.layers.filter { $0.visible && (!expanded || $0.opacity > 0) }
        let eligible = expanded || HybridCompositionPlan.eligible(page: p, selected: selected, enabled: wideGamut,
                                                                  transforming: transforming, allowEffects: true)
        let usesEffectPipeline = expanded || effectSource != nil
        let preview = p.previewPixels(rasterLayers:eligible ? visible.count:LayerTree.rows(p.layers).filter{$0.layer.kind == .raster && LayerTree.isVisible(p.layers,$0.id)}.count,workingSurfaces:2,widePreview:wideGamut || expanded,composite:eligible,extraCompositeSurface:eligible && usesEffectPipeline)
        previewBudget = p.printDPI != nil ? preview : nil;previewIsShared=eligible
        if !eligible || compositorPage != p.id {liveCompositor?.removeFromSuperview();liveCompositor=nil;compositorPage=nil}
        if eligible,let preview {
            if liveCompositor == nil {let c=LivePageCompositor();if c.available && (!usesEffectPipeline || c.supportsEffects) {c.alpha=0.01;c.layer.zPosition=8000;paper.addSubview(c);liveCompositor=c;compositorPage=p.id}}
            if usesEffectPipeline,liveCompositor?.supportsEffects==false {liveCompositor?.removeFromSuperview();liveCompositor=nil;compositorPage=nil}
            liveCompositor?.frame=paper.bounds
            liveCompositor?.configure(visible.map{ l in
                let base=LayerEffects.clippingBase(p.layers,id:l.id)
                let livePaint = expanded ? l.id == selected : HybridCompositionPlan.liveRaster(l)
                return LivePageCompositor.Entry(id: l.id, opacity: Float(l.opacity),
                                                mode: LayerBlend.resolve(l.blendMode)?.gpuIndex ?? 0,
                                                clip: base?.id, clipOpacity: Float(base?.opacity ?? 1),
                                                hasLiveMask: expanded && livePaint && (l.maskPNG != nil || l.vectorMask != nil),
                                                receivesLivePaint: livePaint)
            },pixels:preview)
        }
        let tree=LayerTree.rows(p.layers);let ids=Set(tree.map(\.id));for id in Array(views.keys) where !ids.contains(id){views.removeValue(forKey:id)?.removeFromSuperview();payloads.removeValue(forKey:id);maskPayloads.removeValue(forKey:id);vectorMasks.removeValue(forKey:id);viewKinds.removeValue(forKey:id)}
        // Traverse parents before children, and siblings back-to-front.
        func ordered(_ layers:[DomainLayer],parent:UUID?=nil)->[(DomainLayer,UUID?)]{layers.flatMap{l in [(l,parent)] + ordered(l.children,parent:l.id)}}
        for (l,parent) in ordered(p.layers) {
            let container=parent.flatMap{views[$0]} ?? paper
            let v:UIView
            // Upgrading an empty basic layer to an advanced brush requires a new view.
            if let existing=views[l.id], viewKinds[l.id] != l.kind || (l.kind == .raster && (existing is AdvancedPaintView) != (l.brushDefinition != nil)) {
                views.removeValue(forKey:l.id)?.removeFromSuperview();payloads.removeValue(forKey:l.id);maskPayloads.removeValue(forKey:l.id);vectorMasks.removeValue(forKey:l.id)
            }
            if let existing=views[l.id]{v=existing}else{
                switch l.kind {
                case .raster: if let definition=l.brushDefinition, let brush=try? NativeBrush.decode(definition) { let paint=AdvancedPaintView(); paint.configure(brush); paint.legacyBrush=brush; paint.isOpaque=false; paint.backgroundColor = .clear; paint.clearColor = MTLClearColorMake(0,0,0,0); if let c=l.inkRGBA,c.count==4 { paint.inkColor=SIMD4<Float>(c[0],c[1],c[2],c[3]) }; paint.legacyColor=paint.inkColor; paint.changed={ [weak self,weak paint] in if let paint=paint,let data=try? JSONEncoder().encode(paint.artwork()){self?.emit(l.id,data)} }; v=paint } else { let paint=PaintView();paint.textured=true;paint.changed={ [weak self,weak paint] in if let paint=paint,let data=try? JSONEncoder().encode(paint.dabs){self?.emit(l.id,data)} };v=paint }
                case .vectorInk: let vectorInk=VectorInkView(frame:paper.bounds);vectorInk.changed={[weak self] data in self?.emit(l.id,data)};vectorInk.circleSelected={[weak self] stroke,region in guard let self,let page=self.pageID else{return};self.onCircleSelect?(page,l.id,stroke,region)};vectorInk.allowsCircleSelect={[weak self] in self?.onCircleSelect != nil};v=vectorInk
                case .ink: let ink=PKCanvasView();ink.backgroundColor = .clear;ink.isOpaque=false;ink.isScrollEnabled=false;ink.overrideUserInterfaceStyle = .light;ink.drawingPolicy = .pencilOnly;ink.tool=PKInkingTool(.pen,color:.black,width:5);ink.delegate=self;v=ink
                case .vector: let vector=VectorView(frame:paper.bounds);vector.changed={ [weak self,weak vector] in if let vector=vector,let data=try? JSONEncoder().encode(vector.centerPoint){self?.emit(l.id,data)} };v=vector
                case .text: v=TextBoxView(frame:paper.bounds)
                case .geometry: v=GeometryDisplay(frame:.zero)
                case .image: let image=UIImageView();image.contentMode = .scaleAspectFit;v=image
                case .group: let group=UIView();group.isOpaque=false;group.backgroundColor = .clear;v=group
                };views[l.id]=v;viewKinds[l.id]=l.kind;container.addSubview(v)
            }
            if v.superview !== container{container.addSubview(v)}
            v.transform = .identity;v.frame=paper.bounds;
            if maskPayloads[l.id] != l.maskPNG || vectorMasks[l.id] != l.vectorMask || ((l.maskPNG != nil || l.vectorMask != nil) && v.layer.mask == nil) {
                maskPayloads[l.id]=l.maskPNG;vectorMasks[l.id]=l.vectorMask
                var root:CALayer?
                if let bytes=l.maskPNG,let cg=UIImage(data:bytes)?.cgImage {let mask=CALayer();mask.contents=cg;mask.contentsGravity = .resize;mask.frame=v.bounds;root=mask}
                if let m=l.vectorMask {let shape=CAShapeLayer();shape.frame=v.bounds;shape.path=m.path(in:v.bounds);shape.fillColor=UIColor.white.cgColor;if let root{root.mask=shape}else{root=shape}}
                v.layer.mask=root
            }
            v.layer.mask?.frame=v.bounds;applyLayer(v,l.transform ?? LayerTransform());container.bringSubviewToFront(v);v.alpha=CGFloat(l.opacity);v.layer.allowsGroupOpacity=true;v.isHidden = !l.visible;v.isUserInteractionEnabled = !transforming && LayerTree.isVisible(p.layers,l.id) && (l.kind == .group ? LayerTree.contains(l.children,selected) : l.id==selected && l.assetID == nil && l.kind != .image && (!smudgeInk || v is AdvancedPaintView))
            if let metal=v as? MTKView {
                if p.printDPI != nil, let preview {
                    let px=interactiveTarget(preview)
                    let target=LayerTree.isVisible(p.layers,l.id) ? CGSize(width:px.width,height:px.height) : CGSize(width:1,height:1)
                    metal.autoResizeDrawable=false
                    if metal.drawableSize != target { if !LayerTree.isVisible(p.layers,l.id), let paint=metal as? AdvancedPaintView {paint.discardPreview()};metal.drawableSize=target; metal.setNeedsDisplay() }
                } else { metal.autoResizeDrawable=true }
            }
            if let box=v as? TextBoxView {box.style=l.textBox}
            if let ink=v as? VectorInkView {ink.diameter=liveSize;ink.opacity=liveOpacity;ink.color=liveColor;ink.erasing=eraseInk;ink.brushProfile=l.vectorBrushProfile
                // Only the pen layer in use, unmoved, writes on across a page break (KAN-21).
                ink.pageBreak = l.id == selected && (l.transform ?? LayerTransform()) == LayerTransform() ? pageBreak : nil}
            if let ink=v as? PKCanvasView { if eraseInk { ink.tool = PKEraserTool(.vector) } else { ink.tool = PKInkingTool(.pen,color:liveColor.withAlphaComponent(CGFloat(liveOpacity)),width:CGFloat(liveSize)) } }
            if let paint=v as? PaintView{paint.brushSize=Float(l.id==selected ? liveSize : (l.brushSize ?? 24));paint.opacity=Float(liveOpacity)*0.8;paint.erasing=eraseInk}
            if let paint=v as? AdvancedPaintView{paint.setWideDisplay(wideGamut)
                if let compositor = liveCompositor, l.visible, !expanded || l.id == selected {
                    paint.surfaceReady = { [weak compositor] texture in compositor?.submitLive(texture, for: l.id) }
                    if !compositor.contains(l.id) { paint.setNeedsDisplay() }
                } else {
                    paint.surfaceReady = nil
                }
                let point=v.convert(CGPoint(x:1,y:0),to:self),origin=v.convert(CGPoint.zero,to:self);paint.inputScreenScale=Float(max(0.08,hypot(point.x-origin.x,point.y-origin.y)));paint.alphaLocked=l.alphaLocked == true;paint.predictedPreviewEnabled=UserDefaults.standard.object(forKey:"grimoire.predictivePreview") as? Bool ?? true;paint.erasing=eraseInk;paint.shapedEraser=shapedEraser;paint.smudging=smudgeInk && l.id==selected;if l.id==selected { if let brush=liveBrush,paint.currentBrush != brush {paint.configure(brush)};var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=1;if let space=CGColorSpace(name:wideGamut ? CGColorSpace.extendedSRGB : CGColorSpace.sRGB),let converted=liveColor.cgColor.converted(to:space,intent:.relativeColorimetric,options:nil),let values=converted.components,values.count==4 {r=values[0];g=values[1];b=values[2];a=values[3]} else {liveColor.getRed(&r,green:&g,blue:&b,alpha:&a)};paint.inkColor=SIMD4<Float>(Float(r),Float(g),Float(b),Float(a));paint.brushSize=Float(liveSize);paint.opacity=Float(liveOpacity) } else if let size=l.brushSize{paint.brushSize=Float(size)}}
            let data=l.payload ?? Data()
            if payloads[l.id] != data {payloads[l.id]=data
                if let ink=v as? VectorInkView{ink.restore(data)}
                if let paint=v as? AdvancedPaintView{paint.restoreArtwork(data)}
                if let paint=v as? PaintView{paint.restore((try? JSONDecoder().decode([Dab].self,from:data)) ?? [])}
                if let ink=v as? PKCanvasView{ink.drawing=(try? PKDrawing(data:data)) ?? PKDrawing();if !data.isEmpty {payloads[l.id]=data}}
                if let vector=v as? VectorView{vector.restore(data)}
                if let image=v as? UIImageView{image.image=UIImage(data:data)}
                if let box=v as? TextBoxView{box.text=String(data:data,encoding:.utf8) ?? ""}
                if let shape=v as? GeometryDisplay{shape.item=(try? JSONDecoder().decode(GeometryItem.self,from:data)) ?? GeometryItem();shape.setNeedsDisplay()}
            }
            if let compositor = liveCompositor, let preview, l.visible, parent == nil {
                if expanded && l.id == selected {
                    compositor.submitLiveMask(l, bounds: paper.bounds)
                } else if expanded || HybridCompositionPlan.staticLayer(l) {
                    compositor.submitStatic(l, page: p, bounds: paper.bounds, pixels: preview, exportEffects: expanded)
                }
            }
        };if let compositor=liveCompositor{paper.bringSubviewToFront(compositor)};if lastFit != fit {lastFit=fit;reset()}
    }
    func configureLasso(enabled:Bool,layer:UUID?,region:LassoRegion?,transform:LassoTransform,onSelect:@escaping(LassoRegion?)->Void,onMove:@escaping(LassoTransform)->Void){
        lassoLayer=layer;lassoRegion=region;lassoTransform=transform;lassoSelect=onSelect;lassoMove=onMove
        if lassoGesture.isEnabled != enabled {lassoGesture.isEnabled=enabled;lassoPoints=[];lassoMoving=false}
        areaPencilTap.isEnabled = enabled && !tapAreasView.areas.isEmpty
        handleGesture.isEnabled = enabled && region != nil
        if enabled {moveGesture.isEnabled=false;drawLasso(region?.points ?? [],transform:transform,center:region?.center,closed:true)}else{lassoOutline.path=nil;lassoHandles.path=nil}
    }
    private func drawLasso(_ points:[LassoPoint],transform:LassoTransform,center:LassoPoint?,closed:Bool){
        guard let id=lassoLayer,let v=views[id],!points.isEmpty else{lassoOutline.path=nil;lassoHandles.path=nil;return}
        drawHandles(closed ? lassoRegion : nil, transform: transform, in: v)
        let path=UIBezierPath();for (i,p) in points.enumerated(){let q=center.map{transform.point(p,around:$0)} ?? p;let location=v.convert(q.cg,to:paper);if i==0{path.move(to:location)}else{path.addLine(to:location)}}
        if closed{path.close()};CATransaction.begin();CATransaction.setDisableActions(true);lassoOutline.frame=paper.bounds;lassoOutline.lineWidth=2/max(0.08,scale);lassoOutline.path=path.cgPath;CATransaction.commit()
    }
    /// Handle positions in the layer view's coordinates.
    private func handlePoints(_ region: LassoRegion, transform t: LassoTransform) -> (scale: CGPoint, rotate: CGPoint, center: CGPoint) {
        let c = region.center, b = region.bounds
        let corner = t.point(LassoPoint(x: b.maxX, y: b.maxY), around: c)
        let top = t.point(LassoPoint(x: c.x, y: b.minY), around: c)
        let moved = t.point(c, around: c)
        let dx = top.x - moved.x, dy = top.y - moved.y, length = max(0.001, hypot(dx, dy))
        let reach = 28 / Double(max(0.08, scale))
        return (corner.cg, CGPoint(x: top.x + dx / length * reach, y: top.y + dy / length * reach), moved.cg)
    }
    private func drawHandles(_ region: LassoRegion?, transform: LassoTransform, in v: UIView) {
        guard let region else { lassoHandles.path = nil; return }
        let points = handlePoints(region, transform: transform)
        let radius = 7 / max(0.08, scale)
        let corner = v.convert(points.scale, to: paper), knob = v.convert(points.rotate, to: paper)
        let top = v.convert(transform.point(LassoPoint(x: region.center.x, y: region.bounds.minY), around: region.center).cg, to: paper)
        let path = UIBezierPath()
        path.move(to: top); path.addLine(to: knob)
        path.append(UIBezierPath(rect: CGRect(x: corner.x - radius, y: corner.y - radius, width: radius * 2, height: radius * 2)))
        path.append(UIBezierPath(ovalIn: CGRect(x: knob.x - radius, y: knob.y - radius, width: radius * 2, height: radius * 2)))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        lassoHandles.frame = paper.bounds; lassoHandles.lineWidth = 1.5 / max(0.08, scale); lassoHandles.path = path.cgPath
        CATransaction.commit()
    }
    /// Which handle a touch at this surface point lands on, if any.
    private func selectionHandle(at point: CGPoint) -> SelectionHandle? {
        guard lassoGesture.isEnabled, let region = lassoRegion, let id = lassoLayer, let v = views[id], !v.isHidden else { return nil }
        let points = handlePoints(region, transform: lassoTransform)
        let local = v.convert(point, from: self)
        let reach = 24 / max(0.08, scale)
        if hypot(local.x - points.rotate.x, local.y - points.rotate.y) <= reach { return .rotate }
        if hypot(local.x - points.scale.x, local.y - points.scale.y) <= reach { return .scale }
        return nil
    }
    @objc private func dragHandle(_ g: UIPanGestureRecognizer) {
        guard let region = lassoRegion, let id = lassoLayer, let v = views[id] else { return }
        let point = g.location(in: v)
        switch g.state {
        case .began:
            guard let handle = selectionHandle(at: g.location(in: self)) else { return }
            handleDrag = (handle, point); lassoStart = lassoTransform
            UISelectionFeedbackGenerator().selectionChanged()
        case .changed, .ended:
            guard let drag = handleDrag else { return }
            let center = handlePoints(region, transform: lassoStart).center
            var t = lassoStart
            switch drag.handle {
            case .scale:
                let before = hypot(drag.start.x - center.x, drag.start.y - center.y)
                let now = hypot(point.x - center.x, point.y - center.y)
                if before > 1 { t.scale = min(3, max(0.1, lassoStart.scale * Double(now / before))) }
            case .rotate:
                let before = atan2(drag.start.y - center.y, drag.start.x - center.x)
                let now = atan2(point.y - center.y, point.x - center.x)
                var degrees = lassoStart.rotation + Double(now - before) * 180 / .pi
                degrees = (degrees + 540).truncatingRemainder(dividingBy: 360) - 180
                // Settle on right angles when close.
                if let snap = [-180.0, -90, 0, 90, 180].first(where: { abs($0 - degrees) < 3 }) {
                    if lassoRotationSnap != snap { pencilSnapFeedback(at: g.location(in: self)) }
                    lassoRotationSnap = snap
                    degrees = snap
                } else { lassoRotationSnap = nil }
                t.rotation = degrees
            }
            lassoTransform = t
            drawLasso(region.points, transform: t, center: region.center, closed: true)
            if g.state == .ended { handleDrag = nil; lassoMove(t) }
        default:
            handleDrag = nil; lassoTransform = lassoStart
            drawLasso(region.points, transform: lassoStart, center: region.center, closed: true)
        }
    }
    @objc private func handleLasso(_ g:UIPanGestureRecognizer){
        guard let id=lassoLayer,let v=views[id],!v.isHidden else{return}
        let point=LassoPoint(g.location(in:v))
        switch g.state {
        case .began:lassoMoving=lassoRegion != nil;lassoStart=lassoTransform;lassoPoints=[point]
        case .changed:
            if lassoMoving,let region=lassoRegion{let d=g.translation(in:v);var t=lassoStart;t.x += Double(d.x);t.y += Double(d.y);lassoTransform=t;drawLasso(region.points,transform:t,center:region.center,closed:true)}
            else {if let last=lassoPoints.last,hypot(point.x-last.x,point.y-last.y)>2{lassoPoints.append(point)};if lassoPoints.count>512{lassoPoints=lassoPoints.enumerated().compactMap{$0.offset%2==0 ? $0.element:nil}};drawLasso(lassoPoints,transform:LassoTransform(),center:nil,closed:false)}
        case .ended:
            if lassoMoving{let d=g.translation(in:v);var t=lassoStart;t.x += Double(d.x);t.y += Double(d.y);lassoMove(t)}else{lassoPoints.append(point);lassoSelect(LassoRegion(lassoPoints))};lassoPoints=[];lassoMoving=false
        case .cancelled,.failed:lassoPoints=[];lassoMoving=false;drawLasso(lassoRegion?.points ?? [],transform:lassoStart,center:lassoRegion?.center,closed:true)
        default:break
        }
    }
    private func applyLayer(_ view:UIView,_ t:LayerTransform){view.center=CGPoint(x:paper.bounds.midX+CGFloat(t.x),y:paper.bounds.midY+CGFloat(t.y));view.transform=CGAffineTransform(rotationAngle:CGFloat(t.rotation * .pi/180)).scaledBy(x:CGFloat(t.scale),y:CGFloat(t.scale))}
    @objc private func moveLayer(_ g:UIPanGestureRecognizer){guard let id=transformID,let v=views[id] else{return};switch g.state{case .began:dragStart=transformValue;movingLayer=true;case .changed:let d=g.translation(in:v.superview ?? paper);transformValue.x=dragStart.x+Double(d.x);transformValue.y=dragStart.y+Double(d.y);applyLayer(v,transformValue);case .ended:movingLayer=false;transformAction(id,transformValue);case .cancelled,.failed:movingLayer=false;transformValue=dragStart;applyLayer(v,dragStart);default:break}}
    func pencilInteractionDidTap(_ interaction:UIPencilInteraction){tapAction()}
    @available(iOS 17.5, *) func pencilInteraction(_ interaction:UIPencilInteraction,didReceiveSqueeze squeeze:UIPencilInteraction.Squeeze){
        // Apple supplies a position in the interaction view's own coordinates.
        // Capture it during the squeeze as well, in case hover ends before release.
        // Held, the squeeze is a modifier: rolling turns a dial and a sideways sweep turns the page.
        switch squeeze.phase {
        case .began:
            squeezeHover=squeeze.hoverPose?.location ?? latestHover
            squeezeDial = PencilDial(); squeezeHeld = false
            if let pose = squeeze.hoverPose { _ = squeezeDial.update(roll: Double(pose.rollAngle)); flickStart = (pose.location, squeeze.timestamp) } else { flickStart = nil }
        case .changed:
            if let point=squeeze.hoverPose?.location ?? latestHover {squeezeHover=point}
            guard let onPencilHold, !pencilContact, let pose = squeeze.hoverPose else { break }
            if let start = flickStart, !squeezeHeld {
                let turn = PencilFlick.direction(dx: Double(pose.location.x - start.point.x), dy: Double(pose.location.y - start.point.y),
                                                 elapsed: squeeze.timestamp - start.time)
                if turn != 0 {
                    squeezeHeld = true; flickStart = nil
                    pencilSnapFeedback(at: pose.location)
                    onPencilHold(.flick(turn))
                    break
                }
                if squeeze.timestamp - start.time > PencilFlick.window { flickStart = (pose.location, squeeze.timestamp) }
            }
            let ticks = squeezeDial.update(roll: Double(pose.rollAngle))
            if ticks != 0 {
                squeezeHeld = true; flickStart = nil
                pencilSnapFeedback(at: pose.location)
                onPencilHold(.dial(ticks))
            }
        case .ended:
            let point=squeeze.hoverPose?.location ?? latestHover ?? squeezeHover
            squeezeHover=nil
            if squeezeHeld { squeezeHeld = false; onPencilHold?(.ended); return }
            guard !pencilContact,let window else{return}
            let anchor=point.flatMap{bounds.contains($0) ? convert($0,to:window) : nil}
            squeezeAction(anchor)
        case .cancelled:
            squeezeHover=nil
            if squeezeHeld { squeezeHeld = false; onPencilHold?(.ended) }
        @unknown default: squeezeHover=nil
        }
    }
    /// Squeeze-and-hold gestures for the workspace: dial ticks, page flicks and the release.
    var onPencilHold: ((PencilHoldGesture) -> Void)?
    private var squeezeDial = PencilDial()
    private var squeezeHeld = false
    private var flickStart: (point: CGPoint, time: TimeInterval)?
    private func emit(_ id:UUID,_ data:Data){guard !loading, let p=pageID,payloads[id] != data else{return};payloads[id]=data;callback?(p,id,data)}
    func canvasViewDrawingDidChange(_ canvasView:PKCanvasView){if let id=views.first(where:{$0.value === canvasView})?.key{emit(id,canvasView.drawing.dataRepresentation())}}
    func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool{true}
    private func configureHighlightErasing(page: DomainPage, erasing: Bool, diameter: Double) {
        let on = erasing && onEraseHighlights != nil && page.layers.contains { Highlighter.isHighlighter($0) && $0.visible }
        contactObserver.collecting = on
        guard on else { contactObserver.finishedPath = nil; return }
        let pageID = page.id, radius = max(0.1, diameter / 2)
        contactObserver.finishedPath = { [weak self] points in
            guard let self else { return }
            let path = points.map { p -> LassoPoint in
                let q = self.paper.convert(p, from: self)
                return LassoPoint(x: Double(q.x), y: Double(q.y))
            }
            // After the layer under the Pencil has saved its own erasing, so both make one undo step.
            DispatchQueue.main.async { [weak self] in self?.onEraseHighlights?(pageID, path, radius) }
        }
    }

    // MARK: Notebook feel: resting the hand, moving and turning pages with a finger, the ribbon.

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === fingerPan, touch.type == .pencil { return VectorInkView.pencilMovesPage }
        // Notes and clips handle their own touches; the page's taps and pans leave them alone.
        if let view = touch.view, view !== attachmentsView, view.isDescendant(of: attachmentsView) { return false }
        // A touch that starts on a selection handle belongs to the handle alone.
        if handleGesture.isEnabled {
            let onHandle = selectionHandle(at: touch.location(in: self)) != nil
            if gestureRecognizer === handleGesture { return onHandle }
            if onHandle { return false }
        } else if gestureRecognizer === handleGesture { return false }
        guard palmGuard, touch.type == .direct else { return true }
        // A resting palm is a large contact, and fingers never act while Apple Pencil writes.
        if touch.majorRadius > 38 || pencilContact { return false }
        if gestureRecognizer === viewportPan { return true }
        // Taps, holds and one-finger moves just after writing are the writing hand landing.
        return ProcessInfo.processInfo.systemUptime - lastPencilActivity > 0.6
    }

    func setRibbon(_ placement: RibbonView.Placement?) {
        guard let placement, !embedded, paper.bounds.width > 0 else { ribbon.isHidden = true; return }
        let wasHidden = ribbon.isHidden
        ribbon.isHidden = false
        ribbon.onAction = onRibbon
        ribbon.place(placement, pageWidth: paper.bounds.width, pageHeight: paper.bounds.height, animated: !wasHidden)
    }

    /// The sheets before and after this one, drawn as edges beside the page; nil hides them.
    func setPageStack(_ stack: (before: Int, after: Int)?) {
        guard let stack, !embedded, paper.bounds.width > 0 else { stackEdges.hide(); return }
        stackEdges.show(before: stack.before, after: stack.after, in: paper.bounds.size,
                        paper: PaperTexture.base(shownFinish ?? .smooth))
    }

    /// Sticky notes and clipped photos lying on this page; nil hides them.
    func setAttachments(_ items: [PageAttachment]?) {
        guard let items, paper.bounds.width > 0 else { attachmentsView.isHidden = true; attachmentsView.show([]); return }
        attachmentsView.isHidden = false
        attachmentsView.frame = paper.decorations.bounds
        attachmentsView.onAction = { [weak self] action in self?.onAttachment?(action) }
        attachmentsView.show(items)
    }

    /// The page's tap areas, with what VoiceOver calls each; empty when it has none.
    func setTapAreas(_ areas: [PageTapArea], names: [String], onTap: ((PageTapArea) -> Void)?) {
        let shown = onTap == nil ? [] : areas
        onTapArea = onTap
        tapAreasView.frame = paper.decorations.bounds
        tapAreasView.show(shown, names: shown.isEmpty ? [] : names) { [weak self] area in self?.onTapArea?(area) }
        areaTap.isEnabled = !shown.isEmpty
        areaPencilTap.isEnabled = !shown.isEmpty && lassoGesture.isEnabled
    }

    /// The area a tap means: the one touched, or for a finger the nearest within its width.
    private func tapArea(for gesture: UIGestureRecognizer) -> PageTapArea? {
        let point = gesture.location(in: paper)
        guard paper.bounds.contains(point) else { return nil }
        // The ribbon lies on top of the page and answers its own taps.
        guard ribbon.isHidden || !ribbon.point(inside: gesture.location(in: ribbon), with: nil) else { return nil }
        let slop = gesture === areaTap ? Double(14 / max(scale, 0.08)) : 0
        return TapAreas.area(x: Double(point.x), y: Double(point.y), in: tapAreasView.areas, slop: slop)
    }

    /// These taps mean something only on an area.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === areaTap || gestureRecognizer === areaPencilTap else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        // While a layer is moved by hand or a color is picked, a tap belongs to that.
        return !moveGesture.isEnabled && !pickGesture.isEnabled && tapArea(for: gestureRecognizer) != nil
    }

    @objc private func areaTapped(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended, let area = tapArea(for: gesture) else { return }
        tapAreasView.flash(area)
        onTapArea?(area)
    }

    /// Draws the pages either side ahead of time, so a page turn shows them at once.
    func prefetchNeighbors(attempt: Int = 0) {
        guard !prefetchScheduled || attempt > 0, attempt < 6 else { return }
        prefetchScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.window != nil else { return }
            guard PencilPreviewActivity.isIdle, self.curl == nil else { self.prefetchNeighbors(attempt: attempt + 1); return }
            for page in [self.neighborPages.next, self.neighborPages.previous].compactMap({ $0 }) {
                _ = PageThumbnailCache.image(page, maxDimension: 1024)
            }
        }
    }

    private var pageExceedsView: Bool {
        paper.frame.width > bounds.width + 2 || paper.frame.height > bounds.height + 2
    }

    private func curlCorner(at point: CGPoint) -> PageCurl.Corner? {
        guard abs(angle) < 0.01, !UIAccessibility.isReduceMotionEnabled else { return nil }
        let frame = paper.frame
        guard frame.width > 40, frame.height > 40, frame.minX >= bounds.minX - 2, frame.maxX <= bounds.maxX + 2,
              frame.minY >= bounds.minY - 2, frame.maxY <= bounds.maxY + 2,
              point.y >= frame.minY - 20, point.y <= frame.maxY + 20 else { return nil }
        let zone = min(64, frame.width * 0.15)
        let top = point.y < frame.midY
        if point.x >= frame.maxX - zone && point.x <= frame.maxX + 28 { return top ? .topRight : .bottomRight }
        if point.x <= frame.minX + zone && point.x >= frame.minX - 28 { return top ? .topLeft : .bottomLeft }
        return nil
    }

    private func clampedCenter(_ proposed: CGPoint) -> CGPoint {
        // Keep at least a hand's width of the page on screen.
        let frame = paper.frame, margin: CGFloat = 120
        let x = min(bounds.maxX - margin + frame.width / 2, max(bounds.minX + margin - frame.width / 2, proposed.x))
        let y = min(bounds.maxY - margin + frame.height / 2, max(bounds.minY + margin - frame.height / 2, proposed.y))
        return CGPoint(x: x, y: y)
    }

    /// The companion pad's dial (E20) zooms the page in the key window about its middle; the
    /// notification's object is the factor.
    static let padZoom = Notification.Name("grimoire.pad.zoom")
    /// Fits the page in the key window back to the view, as the notes panel's page button does.
    static let fitPage = Notification.Name("grimoire.page.fit")
    @objc private func fitRequested(_ note: Notification) {
        guard window?.isKeyWindow == true, writingWindow == nil else { return }
        if alignsPageToTop { notesZoom = 1 }
        reset()
    }
    @objc private func padZoomed(_ note: Notification) {
        guard window?.isKeyWindow == true, writingWindow == nil, let factor = note.object as? Double, factor > 0 else { return }
        let centre = CGPoint(x: bounds.midX, y: bounds.midY)
        let anchor = paper.convert(centre, from: self)
        fittedLine = nil
        hasCustomViewport = true
        scale = max(0.08, min(8, scale * CGFloat(factor)))
        apply()
        let moved = paper.convert(anchor, to: self)
        paper.center = CGPoint(x: paper.center.x + centre.x - moved.x, y: paper.center.y + centre.y - moved.y)
        rememberNotesZoom()
        refreshPreviewResolution()
    }

    @objc private func fingerPanned(_ g: UIPanGestureRecognizer) {
        let location = g.location(in: self)
        let translation = g.translation(in: self)
        switch g.state {
        case .began:
            fingerMode = .none
            let start = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
            let onRibbon = (!ribbon.isHidden && ribbon.point(inside: ribbon.convert(start, from: self), with: nil))
                || (!attachmentsView.isHidden && attachmentsView.contains(attachmentsView.convert(start, from: self)))
            guard fingerMovesPage || VectorInkView.pencilMovesPage, !embedded, writingWindow == nil, previous == nil, curlLink == nil, curl == nil, !onRibbon,
                  !moveGesture.isEnabled, !pickGesture.isEnabled, !lassoGesture.isEnabled else { return }
            if riffleStarts(at: start, moving: translation) {
                fingerMode = .riffle
                updateRiffle(at: location)
            } else if let corner = curlCorner(at: start) {
                beginCurl(corner, grab: start)
                fingerMode = .curl
                updateCurl(to: location)
            } else if pageExceedsView {
                panOrigin = paper.center
                fingerMode = .move
            } else {
                fingerMode = .flick
            }
        case .changed:
            if previous != nil {
                // A second finger arrived: pinching takes over.
                if fingerMode == .curl { animateCurl(complete: false) }
                if fingerMode == .riffle { endRiffle(open: false) }
                fingerMode = .none
                return
            }
            switch fingerMode {
            case .curl: updateCurl(to: location)
            case .riffle: updateRiffle(at: location)
            case .move:
                guard let origin = panOrigin else { return }
                fittedLine = nil
                hasCustomViewport = true
                paper.center = clampedCenter(CGPoint(x: origin.x + translation.x, y: origin.y + translation.y))
            case .flick, .none: break
            }
        case .ended:
            let velocity = g.velocity(in: self)
            switch fingerMode {
            case .curl: releaseCurl(velocity: velocity)
            case .riffle: endRiffle(open: true)
            case .move: refreshPreviewResolution(); viewportDidSettle()
            case .flick:
                if abs(velocity.x) > 700, abs(velocity.x) > abs(velocity.y) * 2, abs(translation.x) > 30 {
                    flickTurn(velocity.x < 0 ? 1 : -1)
                }
            case .none: break
            }
            fingerMode = .none
        case .cancelled, .failed:
            if fingerMode == .curl { animateCurl(complete: false) }
            if fingerMode == .riffle { endRiffle(open: false) }
            fingerMode = .none
        default: break
        }
    }

    private func beginCurl(_ corner: PageCurl.Corner, grab: CGPoint) {
        hideCursor()
        let frame = paper.frame
        let neighbor = corner.forward ? neighborPages.next : neighborPages.previous
        let format = UIGraphicsImageRendererFormat()
        format.scale = window?.screen.scale ?? traitCollection.displayScale
        let snapshot = UIGraphicsImageRenderer(bounds: frame, format: format).image { _ in
            drawHierarchy(in: bounds, afterScreenUpdates: false)
        }
        let beneath = neighbor.flatMap { PageThumbnailCache.image($0, maxDimension: 1024) }
        let finish = shownFinish ?? .smooth
        let endpaper = UIColor(red: 0.30, green: 0.24, blue: 0.29, alpha: 1)
        let beneathColor = neighbor.map { PaperTexture.base(PaperFinish(stored: $0.paperFinish)) } ?? endpaper
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        let base = PaperTexture.base(finish)
        _ = base.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let back = UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.94, alpha: 1)
        let view = PageCurlView(frame: frame, corner: corner, current: snapshot, beneath: beneath,
                                beneathColor: beneathColor, backColor: back)
        addSubview(view)
        curl = view
        curlNeighbor = neighbor
        curlDirection = corner.forward ? 1 : -1
        curlGrab = grab
    }

    private func updateCurl(to location: CGPoint) {
        guard let curl else { return }
        let width = Double(curl.bounds.width), height = Double(curl.bounds.height)
        let corner = PageCurl.cornerPoint(curl.corner, width: width, height: height)
        // The corner follows the finger from where it was picked up.
        var pointer = PageCurl.Point(x: corner.x + Double(location.x - curlGrab.x), y: corner.y + Double(location.y - curlGrab.y))
        if curlNeighbor == nil {
            // First or last page: the sheet lifts a little and resists.
            pointer = PageCurl.Point(x: corner.x + (pointer.x - corner.x) * 0.2, y: corner.y + (pointer.y - corner.y) * 0.2)
        }
        curl.update(pointer: pointer)
    }

    private func releaseCurl(velocity: CGPoint) {
        guard let curl else { return }
        let progress = PageCurl.progress(curl.pointer, corner: curl.corner, width: Double(curl.bounds.width))
        let flicked = curl.corner.forward ? velocity.x < -650 : velocity.x > 650
        animateCurl(complete: curlNeighbor != nil && (progress > 0.3 || flicked))
    }

    private func animateCurl(complete: Bool) {
        guard let curl else { return }
        let width = Double(curl.bounds.width), height = Double(curl.bounds.height)
        let corner = PageCurl.cornerPoint(curl.corner, width: width, height: height)
        curlFrom = curl.pointer
        curlTo = complete ? PageCurl.Point(x: curl.corner.forward ? -width : 2 * width, y: corner.y) : corner
        curlDuration = complete ? 0.34 : 0.22
        curlCompletes = complete
        curlStarted = CACurrentMediaTime()
        curlLink?.invalidate()
        let link = CADisplayLink(target: self, selector: #selector(curlFrame))
        link.add(to: .main, forMode: .common)
        curlLink = link
    }

    @objc private func curlFrame() {
        guard let curl else { curlLink?.invalidate(); curlLink = nil; return }
        let t = min(1, (CACurrentMediaTime() - curlStarted) / curlDuration)
        let eased = 1 - pow(1 - t, 3)
        // A turning sheet rises in a gentle arc before it settles on the other side.
        let lift = curlCompletes ? sin(eased * Double.pi) * Double(curl.bounds.height) * 0.08 : 0
        let x = curlFrom.x + (curlTo.x - curlFrom.x) * eased
        let y = curlFrom.y + (curlTo.y - curlFrom.y) * eased + (curl.corner.top ? lift : -lift)
        curl.update(pointer: PageCurl.Point(x: x, y: y))
        guard t >= 1 else { return }
        curlLink?.invalidate()
        curlLink = nil
        if curlCompletes {
            Haptics.tap()
            WritingSound.shared.pageTurn(); onTurnPage?(curlDirection)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in self?.removeCurl(fade: true) }
        } else {
            removeCurl(fade: false)
        }
    }

    private func removeCurl(fade: Bool) {
        guard let view = curl else { return }
        curl = nil
        curlNeighbor = nil
        guard fade else { view.removeFromSuperview(); return }
        UIView.animate(withDuration: 0.15, animations: { view.alpha = 0 }, completion: { _ in view.removeFromSuperview() })
    }

    // MARK: Riffling through the pages along the edge

    /// A mostly vertical slide that starts on the page's outer edge thumbs through the notebook.
    private func riffleStarts(at start: CGPoint, moving translation: CGPoint) -> Bool {
        guard riffleList.count > 2, abs(angle) < 0.01, abs(translation.y) > abs(translation.x) * 1.5 else { return false }
        let frame = paper.frame
        guard frame.maxX <= bounds.maxX + 2, frame.height > 120 else { return false }
        return start.x >= frame.maxX - 36 && start.x <= frame.maxX + 40 && start.y >= frame.minY && start.y <= frame.maxY
    }

    private func updateRiffle(at location: CGPoint) {
        let frame = paper.frame
        let fraction = min(1, max(0, (location.y - frame.minY) / max(1, frame.height)))
        let index = Riffle.index(at: Double(fraction), count: riffleList.count)
        let overlay: RiffleOverlay
        if let existing = riffleOverlay {
            overlay = existing
        } else {
            overlay = RiffleOverlay(frame: bounds)
            overlay.alpha = 0
            addSubview(overlay)
            riffleOverlay = overlay
            hideCursor()
            UIView.animate(withDuration: 0.15) { overlay.alpha = 1 }
        }
        overlay.frame = bounds
        guard riffleList.indices.contains(index) else { return }
        if index != riffleIndex {
            if riffleIndex != nil { Haptics.selection() }
            riffleIndex = index
        }
        let page = riffleList[index]
        let image = PageThumbnailCache.cached(page, maxDimension: 256)
        overlay.show(page: page, index: index, count: riffleList.count, fraction: fraction, edge: frame, image: image)
        riffleRender += 1
        guard image == nil else { return }
        // Drawn once the finger pauses on a page, so a fast riffle never stalls.
        let request = riffleRender
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.riffleRender == request, self.riffleIndex == index, let overlay = self.riffleOverlay else { return }
            let drawn = PageThumbnailCache.image(page, maxDimension: 256)
            overlay.show(page: page, index: index, count: self.riffleList.count, fraction: fraction, edge: self.paper.frame, image: drawn)
        }
    }

    private func endRiffle(open: Bool) {
        riffleRender += 1
        let chosen = riffleIndex
        riffleIndex = nil
        if let overlay = riffleOverlay {
            riffleOverlay = nil
            UIView.animate(withDuration: 0.18, animations: { overlay.alpha = 0 }) { _ in overlay.removeFromSuperview() }
        }
        guard open, let chosen, riffleList.indices.contains(chosen), riffleList[chosen].id != pageID else { return }
        Haptics.tap()
        onRiffle?(chosen)
    }

    private func flickTurn(_ direction: Int) {
        let neighbor = direction > 0 ? neighborPages.next : neighborPages.previous
        guard neighbor != nil else { return }
        guard !UIAccessibility.isReduceMotionEnabled, abs(angle) < 0.01, curl == nil else {
            Haptics.tap()
            WritingSound.shared.pageTurn(); onTurnPage?(direction)
            return
        }
        let corner: PageCurl.Corner = direction > 0 ? .bottomRight : .bottomLeft
        let frame = paper.frame
        beginCurl(corner, grab: CGPoint(x: direction > 0 ? frame.maxX : frame.minX, y: frame.maxY))
        animateCurl(complete: true)
    }

    @objc private func pan(_ g:UIPanGestureRecognizer){guard g.state == .began || g.state == .changed,g.numberOfTouches==2 else{if previous != nil {rememberNotesZoom()};previous=nil;refreshPreviewResolution();return};let a=g.location(ofTouch:0,in:self),b=g.location(ofTouch:1,in:self);let m=CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2),d=hypot(b.x-a.x,b.y-a.y),r=atan2(b.y-a.y,b.x-a.x);guard d>8 else{return};if let old=previous{fittedLine=nil;hasCustomViewport=true;let anchor=paper.convert(old.0,from:self);scale=max(0.08,min(8,scale*d/old.1));angle += atan2(sin(r-old.2),cos(r-old.2));apply();let q=paper.convert(anchor,to:self);paper.center=CGPoint(x:paper.center.x+m.x-q.x,y:paper.center.y+m.y-q.y)};previous=(m,d,r)}
}

final class GeometryDisplay: UIView {
    var item = GeometryItem()
    override init(frame: CGRect) { super.init(frame:frame); backgroundColor = .clear; isOpaque=false }
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ rect:CGRect){
        let r=CGRect(x:CGFloat(item.x-item.width/2),y:CGFloat(item.y-item.height/2),width:CGFloat(item.width),height:CGFloat(item.height))
        let p:UIBezierPath
        switch item.shape {
        case "Rectangle": p=UIBezierPath(rect:r)
        case "Line": p=UIBezierPath();p.move(to:CGPoint(x:r.minX,y:r.minY));p.addLine(to:CGPoint(x:r.maxX,y:r.maxY))
        case "Triangle": p=UIBezierPath();p.move(to:CGPoint(x:r.midX,y:r.minY));p.addLine(to:CGPoint(x:r.maxX,y:r.maxY));p.addLine(to:CGPoint(x:r.minX,y:r.maxY));p.close()
        default: p=UIBezierPath(ovalIn:r)
        }
        UIColor.black.setStroke();p.lineWidth=3;p.stroke()
    }
}
