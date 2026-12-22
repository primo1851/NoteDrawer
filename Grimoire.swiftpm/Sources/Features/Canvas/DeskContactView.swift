import Combine
import SwiftUI
import UIKit

/// What the desk has to know about a page to look up a contact on it and draw ink ahead of it.
struct DeskSheetInfo: Equatable {
    let size: CGSize
    let penWidth: CGFloat
    /// Why the page has to be opened to be written on; nil when it takes ink where it lies.
    let refusal: String?

    init(_ page: DomainPage) {
        size = CGSize(width: page.width, height: page.height)
        let layer = LayerTree.find(page.layers, DeskPageSupport.layer(on: page))
        // The usual width of a line in the middle of the pen's range.
        penWidth = CGFloat(layer?.brushSize ?? 3) * 0.7
        refusal = DeskPageSupport.refusal(for: page)
    }
}

/// A sheet on its way across the desk, until it is put down.
struct DeskCarry: Equatable {
    let address: PageAddress
    var translation: CGSize
}

/// Lies over the desk and takes every contact a card's header does not. The Pencil on paper
/// writes on that sheet until it lifts, one finger carries a sheet or opens it, and two fingers
/// move and zoom the desk.
struct DeskContacts: UIViewRepresentable {
    /// The desk exactly as it is drawn now, so a contact is looked up where the eye sees the paper.
    let desk: PersonalDesk
    let sheets: [PageAddress: DeskSheetInfo]
    let ink: DeskInk
    let erasing: Bool
    let color: UIColor
    /// The Pencil landing and lifting, on this layer or on the live canvas itself.
    let contact: PassthroughSubject<Bool, Never>
    /// The sheet with the live canvas. The Pencil goes straight to it, and fingers leave every
    /// page alone, so that a resting hand moves and opens nothing.
    let live: PageAddress?
    let open: (PageAddress) -> Void
    /// The Pencil drew on a page that has to be opened first.
    let refuse: (String) -> Void
    /// Nil puts the sheet back where it was; `done` leaves it where it is.
    let carry: (_ carried: DeskCarry?, _ done: Bool) -> Void
    let navigate: (_ pan: CGSize, _ zoom: CGFloat, _ done: Bool) -> Void

    func makeUIView(context: Context) -> DeskContactView { DeskContactView(frame: .zero) }

    func updateUIView(_ view: DeskContactView, context: Context) {
        view.desk = desk
        view.sheets = sheets
        view.ink = ink
        ink.waitingChanged = { [weak view] in view?.drawWaiting() }
        view.erasing = erasing
        view.color = color
        view.follow(contact)
        view.live = live
        view.open = open
        view.refuse = refuse
        view.carry = carry
        view.navigate = navigate
        view.drawWaiting()
    }
}

final class DeskContactView: UIView, UIGestureRecognizerDelegate {
    var desk = PersonalDesk(name: "")
    var sheets: [PageAddress: DeskSheetInfo] = [:]
    var ink: DeskInk?
    var erasing = false
    var color = UIColor.black
    var live: PageAddress?
    var open: ((PageAddress) -> Void)?
    var refuse: ((String) -> Void)?
    var carry: ((DeskCarry?, Bool) -> Void)?
    var navigate: ((CGSize, CGFloat, Bool) -> Void)?

    private lazy var oneFinger = UIPanGestureRecognizer(target: self, action: #selector(fingerMoved(_:)))
    private lazy var twoFingers = UIPanGestureRecognizer(target: self, action: #selector(deskMoved(_:)))
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(deskMoved(_:)))
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
    private var fingers: [UIGestureRecognizer] { [oneFinger, twoFingers, pinch, tap] }

    /// The sheet under one finger, and how far it has come. Nil address is the bare desk.
    private var held: (address: PageAddress?, moved: CGSize)?
    private var travel: (pan: CGSize, zoom: CGFloat)?

    /// The Pencil contact under way. Its sheet, and the way from the screen to that page, are fixed
    /// when it lands: crossing another sheet, or the desk moving, changes neither.
    private struct Contact {
        let id: Int
        let touch: UITouch
        let sheet: DeskPaper
        let start: CGPoint
        var moved = false
        /// Whether it leaves ink. A page that cannot take any is opened by a tap instead.
        var writes = false
    }
    private var contact: Contact?
    private var contacts = 0
    private var following: AnyCancellable?
    private let waitingInk = CALayer()
    private var laidOut = CGSize.zero
    private var lastLift = -TimeInterval.infinity

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        // The palm often lands first; the Pencil must still arrive.
        isMultipleTouchEnabled = true
        // Everything here can also be reached through the cards beneath.
        accessibilityElementsHidden = true
        layer.addSublayer(waitingInk)
        oneFinger.maximumNumberOfTouches = 1
        twoFingers.minimumNumberOfTouches = 2
        twoFingers.maximumNumberOfTouches = 2
        for finger in fingers {
            finger.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue),
                                        NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
            finger.delegate = self
            addGestureRecognizer(finger)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func touch(at point: CGPoint) -> DeskTouch { deskTouch(point, in: bounds.size, desk: desk, pages: sheets.mapValues(\.size)) }

    // MARK: Whose contact is it

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // Looking without touching, as hover and VoiceOver do, goes to what is drawn beneath.
        guard bounds.contains(point), let event, event.type != .hover else { return nil }
        switch touch(at: point) {
        case .header: return nil
        case .paper(let sheet, _) where sheet.address == live && ink?.canvasTakesPencil(on: sheet.address) == true:
            // Straight to the live canvas. Should the Pencil arrive here all the same, its stroke
            // is handed to that canvas instead.
            let pencil = event.allTouches?.contains { $0.type == .pencil && $0.phase == .began } == true
            return pencil ? nil : self
        case .paper, .margin, .desk: return self
        }
    }

    // MARK: Pencil

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard contact == nil, let pencil = touches.first(where: { $0.type == .pencil }) else { return }
        let point = pencil.preciseLocation(in: self)
        guard case .paper(let sheet, _) = touch(at: point) else { return }
        restFingers()
        contacts += 1
        var next = Contact(id: contacts, touch: pencil, sheet: sheet, start: point)
        let page = sheets[sheet.address]
        if let ink, page?.refusal == nil {
            let look = DeskInk.Look(color: color, width: page?.penWidth ?? 2)
            next.writes = ink.begin(next.id, on: sheet.address, erasing: erasing, look: look, reading(pencil, on: sheet))
        }
        contact = next
        report(point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let contact, touches.contains(contact.touch) else { return }
        let point = contact.touch.preciseLocation(in: self)
        if hypot(point.x - contact.start.x, point.y - contact.start.y) > 10 { self.contact?.moved = true }
        if contact.writes { ink?.add(contact.id, coalesced(contact, event), predicted: predicted(contact, event)) }
        report(point)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let contact, touches.contains(contact.touch) else { return }
        self.contact = nil
        wakeFingers()
        if contact.writes {
            ink?.add(contact.id, coalesced(contact, event), predicted: [])
            ink?.lift(contact.id)
        } else if !contact.moved {
            open?(contact.sheet.address)
        } else if let reason = sheets[contact.sheet.address]?.refusal {
            refuse?(reason)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let contact, touches.contains(contact.touch) else { return }
        self.contact = nil
        wakeFingers()
        if contact.writes { ink?.cancel(contact.id) }
    }

    override func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {
        guard let contact, contact.writes else { return }
        ink?.correct(contact.id, touches, force: Self.force, roll: Self.roll)
    }

    private static func force(_ touch: UITouch) -> Double {
        Double(max(0, min(1, touch.maximumPossibleForce > 0 ? touch.force / touch.maximumPossibleForce : 1)))
    }

    private static func roll(_ touch: UITouch) -> Double? {
        if #available(iOS 17.5, *) { return Double(touch.rollAngle) }
        return nil
    }

    /// A reading in the page's own points. The sheet may be tilted, and the Pencil's direction turns with it.
    private func reading(_ touch: UITouch, on sheet: DeskPaper) -> DeskReading {
        let point = sheet.pagePoint(for: touch.preciseLocation(in: self))
        let sample = DeskSample(x: Double(point.x), y: Double(point.y), time: touch.timestamp, force: Self.force(touch),
                                altitude: Double(touch.altitudeAngle),
                                azimuth: Double(touch.azimuthAngle(in: self)) - Double(sheet.angle),
                                roll: Self.roll(touch))
        return DeskReading(sample: sample, key: touch.estimationUpdateIndex, pending: touch.estimatedPropertiesExpectingUpdates)
    }

    private func coalesced(_ contact: Contact, _ event: UIEvent?) -> [DeskReading] {
        (event?.coalescedTouches(for: contact.touch) ?? [contact.touch]).map { reading($0, on: contact.sheet) }
    }

    private func predicted(_ contact: Contact, _ event: UIEvent?) -> [DeskReading] {
        (event?.predictedTouches(for: contact.touch) ?? []).map { reading($0, on: contact.sheet) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard laidOut != bounds.size else { return }
        laidOut = bounds.size
        waitingInk.frame = bounds
        // The iPad was turned under the Pencil. What is written so far is the stroke: carrying on
        // would draw a line across the page to where the glass is now.
        if let contact, contact.moved || contact.writes {
            self.contact = nil
            wakeFingers()
            if contact.writes { ink?.lift(contact.id) }
        }
        drawWaiting()
    }

    // MARK: Ink on its way

    /// The strokes the live canvas does not have yet, over the sheets they belong to.
    func drawWaiting() {
        let waiting = ink?.waiting ?? []
        guard !waiting.isEmpty || waitingInk.sublayers != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        waitingInk.sublayers = nil
        let plain = DomainPage()
        for (stroke, look) in waiting where !stroke.erasing {
            let page = sheets[stroke.address]?.size ?? CGSize(width: plain.width, height: plain.height)
            guard let item = desk.items.first(where: { $0.id == stroke.address }),
                  let sheet = DeskPaper(item, on: desk, in: bounds.size, page: page) else { continue }
            let points = (stroke.samples + stroke.predicted).map { sheet.deskPoint(for: CGPoint(x: $0.x, y: $0.y)) }
            guard let first = points.first else { continue }
            let path = CGMutablePath()
            path.move(to: first)
            // A single point still leaves a dot.
            for point in points.dropFirst().isEmpty ? [first] : Array(points.dropFirst()) { path.addLine(to: point) }
            let line = CAShapeLayer()
            line.path = path
            line.fillColor = nil
            line.strokeColor = look.color.cgColor
            line.lineWidth = max(0.5, look.width * sheet.scale)
            line.lineCap = .round
            line.lineJoin = .round
            waitingInk.addSublayer(line)
        }
    }

    // MARK: Fingers

    /// The Pencil may be writing on the live canvas, where this layer never sees it. The hand
    /// that holds it must move nothing here either.
    func follow(_ contact: PassthroughSubject<Bool, Never>) {
        guard following == nil else { return }
        following = contact.sink { [weak self] down in
            if down { self?.restFingers() } else { self?.wakeFingers() }
        }
    }

    /// The Pencil has landed: whatever a finger or the palm was moving stays where it has got to,
    /// so the paper is under the Pencil where the eye saw it.
    private func restFingers() {
        if let held { finish(held) }
        if let travel { finish(travel) }
        for finger in fingers { finger.isEnabled = false }
    }

    private func wakeFingers() {
        lastLift = ProcessInfo.processInfo.systemUptime
        for finger in fingers { finger.isEnabled = true }
    }

    private func finish(_ held: (address: PageAddress?, moved: CGSize)) {
        self.held = nil
        if let address = held.address { carry?(DeskCarry(address: address, translation: held.moved), true) }
        else { navigate?(held.moved, 1, true) }
    }

    private func finish(_ travel: (pan: CGSize, zoom: CGFloat)) {
        self.travel = nil
        navigate?(travel.pan, travel.zoom, true)
    }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard gesture === oneFinger || gesture === tap else { return true }
        return live == nil
    }

    /// The rule the page itself follows: a palm is a large contact, and one finger on the glass
    /// just after writing is the writing hand.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let guarded = UserDefaults.standard.object(forKey: "grimoire.touch.palmGuard") as? Bool ?? true
        guard guarded, touch.type == .direct else { return true }
        if touch.majorRadius > 38 { return false }
        if gesture === twoFingers || gesture === pinch { return true }
        return ProcessInfo.processInfo.systemUptime - lastLift > 0.6
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        (gesture === twoFingers && other === pinch) || (gesture === pinch && other === twoFingers)
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        switch touch(at: gesture.location(in: self)) {
        case .paper(let sheet, _): open?(sheet.address)
        case .margin(let address): open?(address)
        case .header, .desk: break
        }
    }

    @objc private func fingerMoved(_ gesture: UIPanGestureRecognizer) {
        let distance = gesture.translation(in: self)
        let moved = CGSize(width: distance.x, height: distance.y)
        switch gesture.state {
        case .began:
            let point = gesture.location(in: self)
            switch touch(at: CGPoint(x: point.x - distance.x, y: point.y - distance.y)) {
            case .paper(let sheet, _): held = (sheet.address, moved)
            case .header(let address), .margin(let address): held = (address, moved)
            case .desk: held = (nil, moved)
            }
            showHeld()
        case .changed:
            guard held != nil else { return }
            held?.moved = moved
            showHeld()
        case .ended:
            if let held { finish(held) }
        default:
            // Already put down when the Pencil landed; otherwise the system took the touch away.
            guard let held else { return }
            self.held = nil
            if held.address == nil { navigate?(.zero, 1, true) } else { carry?(nil, false) }
        }
    }

    private func showHeld() {
        guard let held else { return }
        if let address = held.address { carry?(DeskCarry(address: address, translation: held.moved), false) }
        else { navigate?(held.moved, 1, false) }
    }

    /// Two fingers pan and pinch together, and the desk is saved once, after both have ended.
    @objc private func deskMoved(_ gesture: UIGestureRecognizer) {
        let under = { (g: UIGestureRecognizer) in g.state == .began || g.state == .changed }
        guard travel != nil || under(gesture) else { return }
        var next: (pan: CGSize, zoom: CGFloat) = travel ?? (pan: .zero, zoom: 1)
        if gesture === twoFingers, under(gesture) || gesture.state == .ended {
            let distance = twoFingers.translation(in: self)
            next.pan = CGSize(width: distance.x, height: distance.y)
        }
        if gesture === pinch, under(gesture) || gesture.state == .ended, pinch.scale.isFinite, pinch.scale > 0 {
            next.zoom = pinch.scale
        }
        if under(twoFingers) || under(pinch) {
            travel = next
            navigate?(next.pan, next.zoom, false)
        } else {
            finish(next)
        }
    }

    // MARK: Development builds

    #if DEBUG
    static let showsContactsKey = "grimoire.desk.showsContacts"
    private lazy var readout: UILabel = {
        let label = UILabel()
        label.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        label.numberOfLines = 0
        label.textColor = .label
        label.backgroundColor = .systemBackground
        addSubview(label)
        return label
    }()
    private lazy var ring: CAShapeLayer = {
        let ring = CAShapeLayer()
        ring.fillColor = nil
        ring.strokeColor = UIColor.systemRed.cgColor
        layer.addSublayer(ring)
        return ring
    }()
    #endif

    /// The page a contact resolved to and the point on it, with a ring drawn at that page point
    /// taken back to the desk. Off by default, and only in development builds.
    private func report(_ point: CGPoint) {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: Self.showsContactsKey), let sheet = contact?.sheet else { return }
        let onPage = sheet.pagePoint(for: point), back = sheet.deskPoint(for: onPage)
        readout.text = "page \(sheet.address.pageID.uuidString.prefix(8))\n"
            + String(format: "x %.2f  y %.2f", Double(onPage.x), Double(onPage.y))
        readout.frame = CGRect(origin: CGPoint(x: 16, y: 16), size: readout.intrinsicContentSize)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.path = UIBezierPath(arcCenter: back, radius: 8, startAngle: 0, endAngle: 2 * .pi, clockwise: true).cgPath
        CATransaction.commit()
        #endif
    }
}
