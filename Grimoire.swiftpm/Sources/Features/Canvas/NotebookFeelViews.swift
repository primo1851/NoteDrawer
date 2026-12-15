import UIKit

/// A page lifted by one corner: the flat part, the page beneath where it has lifted, and
/// the back of the sheet folded over, with soft shading along the fold.
final class PageCurlView: UIView {
    let corner: PageCurl.Corner
    private(set) var pointer: PageCurl.Point
    private let beneath = CALayer()
    private let beneathMask = CAShapeLayer()
    private let foldShadow = CAGradientLayer()
    private let foldShadowMask = CAShapeLayer()
    private let current = CALayer()
    private let currentMask = CAShapeLayer()
    private let flapShadow = CALayer()
    private let flap = CAShapeLayer()
    private let flapShade = CAGradientLayer()
    private let flapShadeMask = CAShapeLayer()

    init(frame: CGRect, corner: PageCurl.Corner, current image: UIImage?, beneath next: UIImage?,
         beneathColor: UIColor, backColor: UIColor) {
        self.corner = corner
        pointer = PageCurl.cornerPoint(corner, width: Double(frame.width), height: Double(frame.height))
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = false
        for layer in [beneath, foldShadow, current, flapShade] { layer.frame = bounds }
        beneath.backgroundColor = beneathColor.cgColor
        beneath.contents = next?.cgImage
        beneath.contentsGravity = .resize
        beneath.mask = beneathMask
        foldShadow.colors = [UIColor.black.withAlphaComponent(0.28).cgColor, UIColor.black.withAlphaComponent(0).cgColor]
        foldShadow.mask = foldShadowMask
        current.contents = image?.cgImage
        current.contentsGravity = .resize
        current.mask = currentMask
        flapShadow.shadowColor = UIColor.black.cgColor
        flapShadow.shadowOpacity = 0.32
        flapShadow.shadowRadius = 9
        flapShadow.shadowOffset = .zero
        flap.fillColor = backColor.cgColor
        flapShade.colors = [UIColor.black.withAlphaComponent(0.16).cgColor, UIColor.white.withAlphaComponent(0.16).cgColor,
                            UIColor.black.withAlphaComponent(0.05).cgColor]
        flapShade.locations = [0, 0.35, 1]
        flapShade.mask = flapShadeMask
        for layer in [beneath, foldShadow, current, flapShadow, flap, flapShade] { self.layer.addSublayer(layer) }
        update(pointer: pointer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func path(_ points: [PageCurl.Point]) -> CGPath? {
        guard points.count > 2 else { return nil }
        let path = UIBezierPath()
        path.move(to: CGPoint(x: points[0].x, y: points[0].y))
        for point in points.dropFirst() { path.addLine(to: CGPoint(x: point.x, y: point.y)) }
        path.close()
        return path.cgPath
    }

    func update(pointer next: PageCurl.Point) {
        let width = Double(bounds.width), height = Double(bounds.height)
        pointer = PageCurl.clamp(next, corner: corner, width: width, height: height)
        let shape = PageCurl.shape(width: width, height: height, corner: corner, pointer: pointer)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        currentMask.path = path(shape.kept)
        beneathMask.path = path(shape.revealed)
        foldShadowMask.path = beneathMask.path
        flap.path = path(shape.flap)
        flapShadow.shadowPath = flap.path
        flapShadeMask.path = flap.path
        // Shading runs across the fold: from the fold line towards the lifted corner and the pointer.
        let c = PageCurl.cornerPoint(corner, width: width, height: height)
        let dx = c.x - pointer.x, dy = c.y - pointer.y, length = max(0.001, sqrt(dx * dx + dy * dy))
        let midX = (c.x + pointer.x) / 2, midY = (c.y + pointer.y) / 2
        func unit(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x / max(1, width), y: y / max(1, height)) }
        let reach = min(48, length / 2)
        foldShadow.startPoint = unit(midX, midY)
        foldShadow.endPoint = unit(midX + dx / length * reach, midY + dy / length * reach)
        flapShade.startPoint = unit(midX, midY)
        flapShade.endPoint = unit(pointer.x, pointer.y)
        let visible = length > 0.5
        flap.isHidden = !visible; flapShade.isHidden = !visible; flapShadow.isHidden = !visible; foldShadow.isHidden = !visible
    }
}

/// The ribbon bookmark sewn into the head of the notebook. It lies down the page it marks
/// and shows only its end at the top of other pages.
final class RibbonView: UIView {
    enum Placement: Equatable { case here, elsewhere, loose }
    enum Action { case goToMarked, placeHere, remove }

    var onAction: ((Action) -> Void)?
    private(set) var placement: Placement = .loose
    private let satin = CAGradientLayer()
    private let notch = CAShapeLayer()
    static let width: CGFloat = 13
    static let above: CGFloat = 10

    override init(frame: CGRect) {
        super.init(frame: frame)
        let red = UIColor(red: 0.50, green: 0.10, blue: 0.15, alpha: 1)
        satin.colors = [red.cgColor, UIColor(red: 0.68, green: 0.20, blue: 0.24, alpha: 1).cgColor, red.cgColor,
                        UIColor(red: 0.40, green: 0.07, blue: 0.11, alpha: 1).cgColor]
        satin.locations = [0, 0.38, 0.7, 1]
        satin.startPoint = CGPoint(x: 0, y: 0.5)
        satin.endPoint = CGPoint(x: 1, y: 0.5)
        satin.mask = notch
        layer.addSublayer(satin)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.28
        layer.shadowRadius = 2.5
        layer.shadowOffset = CGSize(width: 1, height: 1.5)
        isAccessibilityElement = true
        accessibilityLabel = "Ribbon bookmark"
        accessibilityTraits = .button
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        let pull = UIPanGestureRecognizer(target: self, action: #selector(pulled(_:)))
        for gesture in [tap, pull] as [UIGestureRecognizer] {
            gesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            addGestureRecognizer(gesture)
        }
        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Length on the page, in page points, for each placement.
    private func length(_ placement: Placement, pageHeight: CGFloat) -> CGFloat {
        switch placement {
        case .here: return min(220, pageHeight * 0.3)
        case .elsewhere: return 18
        case .loose: return 8
        }
    }

    func place(_ next: Placement, pageWidth: CGFloat, pageHeight: CGFloat, animated: Bool) {
        let changed = next != placement
        placement = next
        let height = Self.above + length(next, pageHeight: pageHeight)
        let target = CGRect(x: pageWidth * 0.8, y: -Self.above, width: Self.width, height: height)
        let layout = {
            self.frame = target
            self.alpha = next == .loose ? 0.55 : 1
            self.layoutRibbon()
        }
        if animated && changed && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.2,
                           options: [.beginFromCurrentState], animations: layout)
        } else {
            layout()
        }
        switch next {
        case .here: accessibilityValue = "Marks this page"; accessibilityHint = "Swipe up to remove it from this page."
        case .elsewhere: accessibilityValue = "Marks another page"; accessibilityHint = "Double-tap to go to the marked page."
        case .loose: accessibilityValue = "Not placed"; accessibilityHint = "Double-tap to mark this page."
        }
        accessibilityCustomActions = actions().map { title, action in
            UIAccessibilityCustomAction(name: title) { [weak self] _ in self?.onAction?(action); return true }
        }
    }

    private func actions() -> [(String, Action)] {
        switch placement {
        case .here: return [("Remove ribbon", .remove)]
        case .elsewhere: return [("Go to marked page", .goToMarked), ("Move ribbon to this page", .placeHere), ("Remove ribbon", .remove)]
        case .loose: return [("Mark this page with the ribbon", .placeHere)]
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutRibbon()
    }

    private func layoutRibbon() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        satin.frame = bounds
        let w = bounds.width, h = bounds.height, cut = min(w * 0.6, h * 0.3)
        let path = UIBezierPath()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: w, y: 0))
        path.addLine(to: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: w / 2, y: h - cut))
        path.addLine(to: CGPoint(x: 0, y: h))
        path.close()
        notch.path = path.cgPath
        layer.shadowPath = path.cgPath
        CATransaction.commit()
    }

    override func accessibilityActivate() -> Bool { tapped(); return true }

    @objc private func tapped() {
        switch placement {
        case .here: break
        case .elsewhere: onAction?(.goToMarked)
        case .loose: onAction?(.placeHere)
        }
    }

    @objc private func pulled(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let drag = gesture.translation(in: superview)
        if drag.y > 24, placement != .here { onAction?(.placeHere) }
        else if drag.y < -24, placement == .here { onAction?(.remove) }
    }

    // A larger touch area than the narrow ribbon itself.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -14, dy: -8).contains(point)
    }
}

extension RibbonView: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        let items = actions()
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: items.map { title, action in
                UIAction(title: title, attributes: action == .remove ? .destructive : []) { [weak self] _ in self?.onAction?(action) }
            })
        }
    }
}

/// Above the page, moving and zooming with it, for things laid on the paper such as the
/// ribbon. Only its subviews take touches, and never Apple Pencil, which keeps writing.
final class PageDecorationView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if event?.allTouches?.contains(where: { $0.type == .pencil && $0.phase == .began }) == true { return nil }
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}
