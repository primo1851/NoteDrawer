import SwiftUI
import UIKit

/// A sheet on its way across the desk, until it is put down.
struct DeskCarry: Equatable {
    let address: PageAddress
    var translation: CGSize
}

/// Lies over the desk and takes every contact a card's header does not. The Pencil on paper
/// belongs to that sheet until it lifts, one finger carries a sheet or opens it, and two fingers
/// move and zoom the desk.
struct DeskContacts: UIViewRepresentable {
    /// The desk exactly as it is drawn now, so a contact is looked up where the eye sees the paper.
    let desk: PersonalDesk
    let pages: [PageAddress: CGSize]
    /// The sheet being written on. The Pencil goes straight to its page, and fingers leave every
    /// page alone, so that a resting hand moves and opens nothing.
    let writing: PageAddress?
    let open: (PageAddress) -> Void
    /// Nil puts the sheet back where it was; `done` leaves it where it is.
    let carry: (_ carried: DeskCarry?, _ done: Bool) -> Void
    let navigate: (_ pan: CGSize, _ zoom: CGFloat, _ done: Bool) -> Void

    func makeUIView(context: Context) -> DeskContactView { DeskContactView(frame: .zero) }

    func updateUIView(_ view: DeskContactView, context: Context) {
        view.desk = desk
        view.pages = pages
        view.writing = writing
        view.open = open
        view.carry = carry
        view.navigate = navigate
    }
}

final class DeskContactView: UIView, UIGestureRecognizerDelegate {
    var desk = PersonalDesk(name: "")
    var pages: [PageAddress: CGSize] = [:]
    var writing: PageAddress?
    var open: ((PageAddress) -> Void)?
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
        let touch: UITouch
        let sheet: DeskPaper
        let start: CGPoint
        var moved = false
    }
    private var contact: Contact?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        // The palm often lands first; the Pencil must still arrive.
        isMultipleTouchEnabled = true
        // Everything here can also be reached through the cards beneath.
        accessibilityElementsHidden = true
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

    private func touch(at point: CGPoint) -> DeskTouch { deskTouch(point, in: bounds.size, desk: desk, pages: pages) }

    // MARK: Whose contact is it

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // Looking without touching, as hover and VoiceOver do, goes to what is drawn beneath.
        guard bounds.contains(point), let event, event.type != .hover else { return nil }
        switch touch(at: point) {
        case .header: return nil
        case .paper(let sheet, _) where sheet.address == writing:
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
        contact = Contact(touch: pencil, sheet: sheet, start: point)
        report(point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let contact, touches.contains(contact.touch) else { return }
        let point = contact.touch.preciseLocation(in: self)
        if hypot(point.x - contact.start.x, point.y - contact.start.y) > 10 { self.contact?.moved = true }
        report(point)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let contact, touches.contains(contact.touch) else { return }
        if !contact.moved { open?(contact.sheet.address) }
        self.contact = nil
        wakeFingers()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let contact, touches.contains(contact.touch) else { return }
        self.contact = nil
        wakeFingers()
    }

    // MARK: Fingers

    /// The Pencil has landed: whatever a finger or the palm was moving stays where it has got to,
    /// so the paper is under the Pencil where the eye saw it.
    private func restFingers() {
        if let held { finish(held) }
        if let travel { finish(travel) }
        for finger in fingers { finger.isEnabled = false }
    }

    private func wakeFingers() {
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
        return writing == nil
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
