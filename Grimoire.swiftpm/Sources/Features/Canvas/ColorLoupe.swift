import UIKit

/// Procreate-style colour loupe: the ring's top half shows the colour under the finger,
/// the bottom half the current ink, so the change is visible before letting go.
final class ColorLoupeView: UIView {
    private let top = CAShapeLayer()
    private let bottom = CAShapeLayer()
    private let outer = CAShapeLayer()
    private let inner = CAShapeLayer()
    static let diameter: CGFloat = 96

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: Self.diameter, height: Self.diameter))
        isUserInteractionEnabled = false
        isHidden = true
        let bounds = self.bounds
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = Self.diameter / 2 - 12
        for (shape, start, end) in [(top, CGFloat.pi, 2 * CGFloat.pi), (bottom, 0, CGFloat.pi)] {
            shape.path = UIBezierPath(arcCenter: center, radius: radius, startAngle: start, endAngle: end, clockwise: true).cgPath
            shape.fillColor = nil
            shape.lineWidth = 20
            layer.addSublayer(shape)
        }
        outer.path = UIBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).cgPath
        inner.path = UIBezierPath(ovalIn: bounds.insetBy(dx: 23, dy: 23)).cgPath
        for ring in [outer, inner] {
            ring.fillColor = nil
            ring.strokeColor = UIColor.white.cgColor
            ring.lineWidth = 2
            ring.shadowColor = UIColor.black.cgColor
            ring.shadowOpacity = 0.35
            ring.shadowRadius = 2
            ring.shadowOffset = .zero
            layer.addSublayer(ring)
        }
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(sampled: UIColor, current: UIColor, at point: CGPoint, in container: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        top.strokeColor = sampled.cgColor
        bottom.strokeColor = current.cgColor
        CATransaction.commit()
        // Above the finger so it is not hidden under it; below when there is no room at the top.
        let half = Self.diameter / 2
        var y = point.y - half - 44
        if y - half < container.minY { y = point.y + half + 44 }
        let x = min(container.maxX - half, max(container.minX + half, point.x))
        center = CGPoint(x: x, y: y)
        isHidden = false
    }

    func hide() { isHidden = true }
}

enum ColorSampler {
    /// The sRGB colour at a point given as fractions (0...1) of the image's width and height.
    static func color(in image: CGImage, at fraction: CGPoint) -> UIColor? {
        let x = min(image.width - 1, max(0, Int(fraction.x * CGFloat(image.width))))
        let y = min(image.height - 1, max(0, Int(fraction.y * CGFloat(image.height))))
        guard let pixel = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var rgba = [UInt8](repeating: 0, count: 4)
        let drawn = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                          bytesPerRow: 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return nil }
        return UIColor(red: CGFloat(rgba[0]) / 255, green: CGFloat(rgba[1]) / 255, blue: CGFloat(rgba[2]) / 255, alpha: 1)
    }
}
