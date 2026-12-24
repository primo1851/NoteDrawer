import SwiftUI
import UIKit

/// The ticks on a page's checkbox areas, on screen and in prints and exports (KAN-163).
enum TapAreaTicks {
    /// The writing ink new pages start with, with a light edge so a tick shows on dark planners too.
    private static let ink = UIColor(red: 0.12, green: 0.09, blue: 0.18, alpha: 1)  // content color
    private static let edge = UIColor(white: 1, alpha: 0.75)  // content color

    /// The ticks of every checked area as filled outlines in page points, or nil when none is checked.
    static func paths(_ areas: [PageTapArea]) -> (edge: CGPath, ink: CGPath)? {
        let checked = areas.filter { $0.action == .checkbox(done: true) }
        guard !checked.isEmpty else { return nil }
        let edge = CGMutablePath(), ink = CGMutablePath()
        for area in checked {
            let points = TapAreas.tickPath(for: area).map { CGPoint(x: $0.x, y: $0.y) }
            let line = CGMutablePath()
            line.addLines(between: points)
            let width = max(0.8, CGFloat(min(area.width, area.height)) * 0.12)
            edge.addPath(line.copy(strokingWithWidth: width * 1.9, lineCap: .round, lineJoin: .round, miterLimit: 10))
            ink.addPath(line.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10))
        }
        return (edge, ink)
    }

    static func draw(_ areas: [PageTapArea], in context: CGContext) {
        guard let paths = paths(areas) else { return }
        context.saveGState()
        context.setFillColor(edge.cgColor)
        context.addPath(paths.edge)
        context.fillPath()
        context.setFillColor(ink.cgColor)
        context.addPath(paths.ink)
        context.fillPath()
        context.restoreGState()
    }

    static func layers() -> (edge: CAShapeLayer, ink: CAShapeLayer) {
        let light = CAShapeLayer(), dark = CAShapeLayer()
        light.fillColor = edge.cgColor
        dark.fillColor = ink.cgColor
        return (light, dark)
    }
}

/// The page's tap areas (KAN-163), in page points: the ticks, the outline of the area under
/// Apple Pencil, a short flash on a tap, and a button for each area for VoiceOver. Touches go
/// through to the page, which decides what a tap means.
final class TapAreasView: UIView {
    private(set) var areas: [PageTapArea] = []
    private var names: [String] = []
    private var onTap: ((PageTapArea) -> Void)?
    private var buttons: [UUID: TapAreaButton] = [:]
    private let ticks = TapAreaTicks.layers()
    private let outline = CAShapeLayer()
    private let glow = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isHidden = true
        let accent = UIColor(ReleaseAppearance.accent)
        outline.fillColor = nil
        outline.strokeColor = accent.withAlphaComponent(0.4).cgColor
        glow.fillColor = accent.withAlphaComponent(0.3).cgColor
        glow.opacity = 0
        for layer in [ticks.edge, ticks.ink, outline, glow] { self.layer.addSublayer(layer) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ next: [PageTapArea], names nextNames: [String], onTap: @escaping (PageTapArea) -> Void) {
        self.onTap = onTap
        isHidden = next.isEmpty
        guard next != areas || nextNames != names else { return }
        areas = next
        names = nextNames
        let paths = TapAreaTicks.paths(next)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ticks.edge.path = paths?.edge
        ticks.ink.path = paths?.ink
        outline.path = nil
        CATransaction.commit()
        // A button is kept while its area stays, so VoiceOver does not lose its place on a tick.
        var kept: [UUID: TapAreaButton] = [:]
        accessibilityElements = zip(next, nextNames).map { area, name -> TapAreaButton in
            let button = buttons[area.id] ?? TapAreaButton(accessibilityContainer: self)
            button.accessibilityLabel = name
            button.accessibilityTraits = .button
            button.accessibilityFrameInContainerSpace = Self.rect(area)
            button.activate = { [weak self] in self?.onTap?(area) }
            kept[area.id] = button
            return button
        }
        buttons = kept
    }

    /// Outlines the area under Apple Pencil; nil hides the outline.
    func outline(at point: CGPoint?, scale: CGFloat) {
        let area = point.flatMap { TapAreas.area(x: Double($0.x), y: Double($0.y), in: areas) }
        guard area != nil || outline.path != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.lineWidth = 1 / max(scale, 0.08)
        outline.path = area.map { CGPath(rect: Self.rect($0), transform: nil) }
        CATransaction.commit()
    }

    func flash(_ area: PageTapArea) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.path = CGPath(rect: Self.rect(area), transform: nil)
        CATransaction.commit()
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = 0.2
        glow.add(fade, forKey: "flash")
    }

    static func rect(_ area: PageTapArea) -> CGRect {
        CGRect(x: area.x, y: area.y, width: area.width, height: area.height)
    }
}

private final class TapAreaButton: UIAccessibilityElement {
    var activate: (() -> Void)?
    override func accessibilityActivate() -> Bool {
        guard let activate else { return false }
        activate()
        return true
    }
}
