import UIKit
import PencilKit

/// Draws sticky notes and clipped photos, for the live page and for export alike.
/// Each attachment is drawn in its own frame, (0, 0, width, visibleHeight); the paper clip
/// rises above the top edge by up to `margin`.
enum AttachmentRenderer {
    static let margin: CGFloat = 18

    static func noteColor(_ name: String?) -> UIColor {
        let rgb = PageAttachment.noteRGB(name)
        return UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }

    static func noteFont(size: CGFloat) -> UIFont {
        UIFont(name: "Noteworthy-Light", size: size) ?? UIFont.systemFont(ofSize: size)
    }

    /// Draws every attachment onto a page, in page points, the last on top.
    static func draw(_ items: [PageAttachment], in context: CGContext) {
        for item in items where item.valid {
            context.saveGState()
            context.translateBy(x: item.x, y: item.y)
            context.rotate(by: item.rotation * .pi / 180)
            context.translateBy(x: -item.width / 2, y: -item.visibleHeight / 2)
            drawShadowed(item, in: context)
            context.restoreGState()
        }
    }

    static func drawShadowed(_ item: PageAttachment, in context: CGContext) {
        let width = CGFloat(item.width), height = CGFloat(item.visibleHeight)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 1.5, height: 3), blur: 7, color: UIColor.black.withAlphaComponent(0.22).cgColor)
        context.setFillColor((item.kind == .note ? noteColor(item.color) : UIColor.white).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.restoreGState()
        draw(item, in: context)
    }

    /// The attachment without its drop shadow.
    static func draw(_ item: PageAttachment, in context: CGContext) {
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        let width = CGFloat(item.width), height = CGFloat(item.visibleHeight)
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        switch item.kind {
        case .note:
            let base = noteColor(item.color)
            base.setFill()
            context.fill(rect)
            // The gummed strip along the top, and a little light falling across the paper.
            base.withAlphaComponent(1).mixed(with: .black, amount: 0.06).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: min(height, 26)))
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [UIColor.white.withAlphaComponent(0.0).cgColor,
                                                  UIColor.black.withAlphaComponent(0.05).cgColor] as CFArray,
                                         locations: [0, 1]) {
                context.saveGState()
                context.clip(to: rect)
                context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height * 0.4), end: CGPoint(x: width, y: height), options: [])
                context.restoreGState()
            }
            let text = (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if item.folded == true {
                // A folded note shows its first line and a crease.
                UIColor.black.withAlphaComponent(0.12).setFill()
                context.fill(CGRect(x: 0, y: height - 1.5, width: width, height: 1.5))
                let first = text.split(separator: "\n").first.map(String.init) ?? ""
                drawText(first.isEmpty ? "Note" : first, in: rect.insetBy(dx: 12, dy: 7), size: 15, lines: 1)
            } else {
                if !text.isEmpty {
                    drawText(text, in: CGRect(x: 14, y: 30, width: width - 28, height: height - 40), size: 17, lines: 0)
                }
                drawInk(item, in: rect, context: context)
            }
        case .clip:
            UIColor.white.setFill()
            context.fill(rect)
            let photoRect = rect.insetBy(dx: 7, dy: 7)
            if let data = item.image, let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 {
                context.saveGState()
                context.clip(to: photoRect)
                let scale = max(photoRect.width / image.size.width, photoRect.height / image.size.height)
                let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                image.draw(in: CGRect(x: photoRect.midX - size.width / 2, y: photoRect.midY - size.height / 2,
                                      width: size.width, height: size.height))
                context.restoreGState()
            } else {
                UIColor(white: 0.9, alpha: 1).setFill()
                context.fill(photoRect)
            }
            drawPaperClip(at: CGPoint(x: min(width - 20, max(20, width * 0.22)), y: 0), in: context)
        }
    }

    /// Handwriting on a note, drawn in light appearance so ink keeps its colour in Dark Mode.
    private static func drawInk(_ item: PageAttachment, in rect: CGRect, context: CGContext) {
        guard let data = item.ink, let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty else { return }
        let space = item.inkSize
        let source = CGRect(x: 0, y: 0, width: space.width, height: space.height)
        let device = context.userSpaceToDeviceSpaceTransform
        let pixelScale = max(1, min(4, hypot(device.a, device.b) * rect.width / CGFloat(space.width)))
        var image: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: source, scale: pixelScale)
        }
        image?.draw(in: rect)
    }

    private static func drawText(_ text: String, in rect: CGRect, size: CGFloat, lines: Int) {
        guard rect.width > 4, rect.height > 4 else { return }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: noteFont(size: size),
            .foregroundColor: UIColor(red: 0.16, green: 0.14, blue: 0.2, alpha: 0.92),
            .paragraphStyle: style
        ]
        NSAttributedString(string: text, attributes: attributes)
            .draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }

    /// A wire clip gripping the top edge, its loop standing above the photo.
    private static func drawPaperClip(at top: CGPoint, in context: CGContext) {
        let x = top.x, y = top.y
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x - 4, y: y + 22))
        path.addLine(to: CGPoint(x: x - 4, y: y - 6))
        path.addArc(withCenter: CGPoint(x: x + 1, y: y - 6), radius: 5, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: x + 6, y: y + 30))
        path.addArc(withCenter: CGPoint(x: x - 1, y: y + 30), radius: 7, startAngle: 0, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: x - 8, y: y - 10))
        path.addArc(withCenter: CGPoint(x: x + 1.5, y: y - 10), radius: 9.5, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: x + 11, y: y + 12))
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0.8, height: 1.2), blur: 1.5, color: UIColor.black.withAlphaComponent(0.3).cgColor)
        UIColor(red: 0.56, green: 0.58, blue: 0.62, alpha: 1).setStroke()
        path.lineWidth = 2.4
        path.stroke()
        context.restoreGState()
        UIColor.white.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 0.8
        path.stroke()
    }

    /// The attachment as an image, margin included, for the live page.
    static func image(_ item: PageAttachment, scale: CGFloat) -> UIImage {
        let size = CGSize(width: CGFloat(item.width) + margin * 2, height: CGFloat(item.visibleHeight) + margin * 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.translateBy(x: margin, y: margin)
            draw(item, in: context.cgContext)
        }
    }
}

private extension UIColor {
    func mixed(with other: UIColor, amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        _ = getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        _ = other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = min(1, max(0, amount))
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }
}

/// What a finger did to a note or clip on the page.
enum AttachmentAction {
    case edit(UUID)
    case move(UUID, Double, Double)
    case fold(UUID)
    case color(UUID, String)
    case front(UUID)
    case remove(UUID)
}

/// Sticky notes and clipped photos lying on the page, in page points. Fingers move, open
/// and arrange them; Apple Pencil passes through to the page.
final class PageAttachmentsView: UIView {
    var onAction: ((AttachmentAction) -> Void)?
    private var views: [UUID: AttachmentItemView] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ items: [PageAttachment]) {
        let ids = Set(items.map(\.id))
        for (id, view) in views where !ids.contains(id) {
            view.removeFromSuperview()
            views[id] = nil
        }
        for item in items {
            let view = views[item.id] ?? AttachmentItemView(item: item)
            views[item.id] = view
            view.onAction = { [weak self] action in self?.onAction?(action) }
            view.show(item)
            addSubview(view)
        }
    }

    func contains(_ point: CGPoint) -> Bool {
        views.values.contains { !$0.isHidden && $0.point(inside: $0.convert(point, from: self), with: nil) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

final class AttachmentItemView: UIView {
    var onAction: ((AttachmentAction) -> Void)?
    private(set) var item: PageAttachment
    private var drawn: PageAttachment?
    private var dragStart: CGPoint?
    private let body = CALayer()

    init(item: PageAttachment) {
        self.item = item
        super.init(frame: .zero)
        layer.addSublayer(body)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 1.5, height: 3)
        isAccessibilityElement = true
        accessibilityTraits = .button
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(dragged(_:)))
        pan.maximumNumberOfTouches = 1
        for gesture in [tap, pan] as [UIGestureRecognizer] {
            gesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            addGestureRecognizer(gesture)
        }
        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ next: PageAttachment) {
        item = next
        let width = CGFloat(next.width), height = CGFloat(next.visibleHeight)
        transform = .identity
        bounds = CGRect(x: 0, y: 0, width: width, height: height)
        center = CGPoint(x: next.x, y: next.y)
        transform = CGAffineTransform(rotationAngle: next.rotation * .pi / 180)
        layer.shadowPath = UIBezierPath(rect: bounds).cgPath
        var look = next
        look.x = 0; look.y = 0; look.rotation = 0
        if drawn != look {
            drawn = look
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let m = AttachmentRenderer.margin
            body.frame = CGRect(x: -m, y: -m, width: width + m * 2, height: height + m * 2)
            // Rendered sharp enough for a closer look; zooming further softens it slightly.
            body.contents = AttachmentRenderer.image(look, scale: 3).cgImage
            body.contentsScale = 3
            CATransaction.commit()
        }
        switch next.kind {
        case .note:
            accessibilityLabel = next.folded == true ? "Folded sticky note" : "Sticky note"
            let text = next.text ?? ""
            accessibilityValue = text.isEmpty ? "Empty" : text
            accessibilityHint = "Double-tap to edit."
        case .clip:
            accessibilityLabel = "Clipped photo"
            accessibilityValue = nil
            accessibilityHint = "Double-tap for options."
        }
        accessibilityCustomActions = menuActions().map { title, _, action in
            UIAccessibilityCustomAction(name: title) { [weak self] _ in self?.onAction?(action); return true }
        }
    }

    private func menuActions() -> [(String, String, AttachmentAction)] {
        var list: [(String, String, AttachmentAction)] = []
        if item.kind == .note {
            list.append(("Edit note", "pencil", .edit(item.id)))
            list.append((item.folded == true ? "Unfold" : "Fold", "rectangle.compress.vertical", .fold(item.id)))
        } else {
            list.append(("Options", "slider.horizontal.3", .edit(item.id)))
        }
        list.append(("Bring to front", "square.3.layers.3d.top.filled", .front(item.id)))
        list.append(("Delete", "trash", .remove(item.id)))
        return list
    }

    @objc private func tapped() {
        Haptics.selection()
        onAction?(.edit(item.id))
    }

    @objc private func dragged(_ gesture: UIPanGestureRecognizer) {
        guard let container = superview else { return }
        let translation = gesture.translation(in: container)
        switch gesture.state {
        case .began:
            dragStart = center
            container.bringSubviewToFront(self)
            UIView.animate(withDuration: 0.15) { self.layer.shadowRadius = 9; self.layer.shadowOpacity = 0.3 }
        case .changed:
            guard let start = dragStart else { return }
            center = CGPoint(x: start.x + translation.x, y: start.y + translation.y)
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.2) { self.layer.shadowRadius = 4; self.layer.shadowOpacity = 0.22 }
            dragStart = nil
            if gesture.state == .ended, hypot(translation.x, translation.y) > 1 {
                onAction?(.move(item.id, Double(translation.x), Double(translation.y)))
            } else {
                show(item)
            }
        default: break
        }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -6, dy: item.kind == .clip ? -16 : -6).contains(point)
    }
}

extension AttachmentItemView: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        let actions = menuActions()
        let id = item.id, kind = item.kind, current = item.color ?? "Yellow"
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            var children: [UIMenuElement] = actions.map { title, symbol, action in
                let destructive: Bool
                if case .remove = action { destructive = true } else { destructive = false }
                return UIAction(title: title, image: UIImage(systemName: symbol),
                                attributes: destructive ? .destructive : []) { _ in self?.onAction?(action) }
            }
            if kind == .note {
                let colors = PageAttachment.noteColors.map { name in
                    UIAction(title: name, image: UIImage(systemName: "circle.fill")?
                        .withTintColor(AttachmentRenderer.noteColor(name), renderingMode: .alwaysOriginal),
                             state: name == current ? .on : .off) { _ in self?.onAction?(.color(id, name)) }
                }
                children.insert(UIMenu(title: "Colour", image: UIImage(systemName: "paintpalette"), children: colors), at: 2)
            }
            return UIMenu(children: children)
        }
    }
}
