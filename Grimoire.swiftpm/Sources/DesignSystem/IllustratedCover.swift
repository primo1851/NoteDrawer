import UIKit

// Original cover artwork, drawn in code so the app ships no third-party images.
// Each cover is deterministic: the same case always produces the same picture.
enum IllustratedCover: String, CaseIterable, Identifiable {
    case botanical, alpine, woodland, celestial
    var id: Self { self }
    var title: String { rawValue.capitalized }

    static let size = CGSize(width: 768, height: 512)

    /// JPEG data for the cover, stored in the notebook when chosen.
    func data() -> Data? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: Self.size, format: format).image { context in
            let cg = context.cgContext
            let rect = CGRect(origin: .zero, size: Self.size)
            switch self {
            case .botanical: Self.drawBotanical(cg, rect)
            case .alpine: Self.drawAlpine(cg, rect)
            case .woodland: Self.drawWoodland(cg, rect)
            case .celestial: Self.drawCelestial(cg, rect)
            }
        }
        return image.jpegData(compressionQuality: 0.9)
    }

    // MARK: Drawing

    private static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    private static func gradient(_ cg: CGContext, _ rect: CGRect, _ top: UInt32, _ bottom: UInt32) {
        let colors = [color(top).cgColor, color(bottom).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])
        else { return }
        cg.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY),
                              end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
    }

    /// A small fixed-seed generator so scattered details never change between launches.
    private struct Seeded {
        var state: UInt64
        mutating func next() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double(z ^ (z >> 31)) / Double(UInt64.max)
        }
        mutating func between(_ low: CGFloat, _ high: CGFloat) -> CGFloat { low + CGFloat(next()) * (high - low) }
    }

    private static func frame(_ cg: CGContext, _ rect: CGRect, _ ink: UInt32) {
        cg.setStrokeColor(color(ink, 0.55).cgColor)
        cg.setLineWidth(3)
        cg.stroke(rect.insetBy(dx: 22, dy: 22))
        cg.setLineWidth(1)
        cg.stroke(rect.insetBy(dx: 30, dy: 30))
    }

    private static func leaf(_ cg: CGContext, at point: CGPoint, length: CGFloat, angle: CGFloat, fill: UIColor) {
        cg.saveGState()
        cg.translateBy(x: point.x, y: point.y)
        cg.rotate(by: angle)
        let path = UIBezierPath()
        path.move(to: .zero)
        path.addQuadCurve(to: CGPoint(x: length, y: 0), controlPoint: CGPoint(x: length / 2, y: -length * 0.42))
        path.addQuadCurve(to: .zero, controlPoint: CGPoint(x: length / 2, y: length * 0.42))
        cg.setFillColor(fill.cgColor)
        cg.addPath(path.cgPath)
        cg.fillPath()
        cg.setStrokeColor(color(0x0F2A1C, 0.35).cgColor)
        cg.setLineWidth(1)
        cg.move(to: .zero)
        cg.addLine(to: CGPoint(x: length * 0.92, y: 0))
        cg.strokePath()
        cg.restoreGState()
    }

    private static func drawBotanical(_ cg: CGContext, _ rect: CGRect) {
        gradient(cg, rect, 0x1F4A35, 0x123024)
        var random = Seeded(state: 11)
        let greens: [UInt32] = [0x6FA37A, 0x8DBF8B, 0x4E8A61, 0xA9CF9C]
        // Stems sweep up from the lower corners; leaves alternate along each.
        for (startX, bend) in [(CGFloat(90), CGFloat(1)), (CGFloat(680), CGFloat(-1)), (CGFloat(250), CGFloat(0.6)), (CGFloat(520), CGFloat(-0.6))] {
            let start = CGPoint(x: startX, y: rect.maxY + 10)
            let end = CGPoint(x: startX + bend * 150, y: random.between(70, 160))
            let control = CGPoint(x: startX + bend * 20, y: rect.midY)
            cg.setStrokeColor(color(0x9CC79A, 0.9).cgColor)
            cg.setLineWidth(3)
            cg.move(to: start)
            cg.addQuadCurve(to: end, control: control)
            cg.strokePath()
            for step in 1..<11 {
                let t = CGFloat(step) / 11
                let x = (1 - t) * (1 - t) * start.x + 2 * (1 - t) * t * control.x + t * t * end.x
                let y = (1 - t) * (1 - t) * start.y + 2 * (1 - t) * t * control.y + t * t * end.y
                let side: CGFloat = step % 2 == 0 ? 1 : -1
                let fill = color(greens[Int(random.next() * Double(greens.count)) % greens.count], 0.95)
                leaf(cg, at: CGPoint(x: x, y: y), length: random.between(38, 62) * (1.1 - t * 0.4),
                     angle: -.pi / 2 + side * random.between(0.7, 1.1), fill: fill)
            }
            // A bloom at the tip.
            for petal in 0..<6 {
                let angle = CGFloat(petal) * .pi / 3
                let centre = CGPoint(x: end.x + cos(angle) * 11, y: end.y + sin(angle) * 11)
                cg.setFillColor(color(0xF2D7A6).cgColor)
                cg.fillEllipse(in: CGRect(x: centre.x - 9, y: centre.y - 9, width: 18, height: 18))
            }
            cg.setFillColor(color(0xD08C3E).cgColor)
            cg.fillEllipse(in: CGRect(x: end.x - 7, y: end.y - 7, width: 14, height: 14))
        }
        frame(cg, rect, 0xE8DDBF)
    }

    private static func mountain(_ cg: CGContext, peaks: [CGPoint], base: CGFloat, width: CGFloat, fill: UInt32, snow: UInt32?) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: base))
        for peak in peaks { path.addLine(to: peak) }
        path.addLine(to: CGPoint(x: width, y: base))
        path.close()
        cg.setFillColor(color(fill).cgColor)
        cg.addPath(path.cgPath)
        cg.fillPath()
        guard let snow else { return }
        cg.setFillColor(color(snow).cgColor)
        for peak in peaks {
            let cap = UIBezierPath()
            cap.move(to: peak)
            cap.addLine(to: CGPoint(x: peak.x + 34, y: peak.y + 42))
            cap.addLine(to: CGPoint(x: peak.x + 12, y: peak.y + 34))
            cap.addLine(to: CGPoint(x: peak.x - 4, y: peak.y + 46))
            cap.addLine(to: CGPoint(x: peak.x - 18, y: peak.y + 32))
            cap.addLine(to: CGPoint(x: peak.x - 34, y: peak.y + 42))
            cap.close()
            cg.addPath(cap.cgPath)
            cg.fillPath()
        }
    }

    private static func pine(_ cg: CGContext, x: CGFloat, base: CGFloat, height: CGFloat, fill: UIColor) {
        cg.setFillColor(fill.cgColor)
        for tier in 0..<3 {
            let top = base - height + CGFloat(tier) * height * 0.24
            let half = height * (0.16 + CGFloat(tier) * 0.08)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: x, y: top))
            path.addLine(to: CGPoint(x: x + half, y: top + height * 0.42))
            path.addLine(to: CGPoint(x: x - half, y: top + height * 0.42))
            path.close()
            cg.addPath(path.cgPath)
            cg.fillPath()
        }
        cg.fill(CGRect(x: x - height * 0.03, y: base - height * 0.1, width: height * 0.06, height: height * 0.1))
    }

    private static func drawAlpine(_ cg: CGContext, _ rect: CGRect) {
        gradient(cg, rect, 0x9CC4E4, 0xE9F1F5)
        cg.setFillColor(color(0xFFF6DC, 0.9).cgColor)
        cg.fillEllipse(in: CGRect(x: 560, y: 70, width: 70, height: 70))
        let w = rect.width
        mountain(cg, peaks: [CGPoint(x: 150, y: 170), CGPoint(x: 330, y: 110), CGPoint(x: 520, y: 180), CGPoint(x: 690, y: 130)],
                 base: rect.maxY, width: w, fill: 0x7F95AD, snow: 0xF7FAFC)
        mountain(cg, peaks: [CGPoint(x: 60, y: 300), CGPoint(x: 260, y: 240), CGPoint(x: 470, y: 290), CGPoint(x: 640, y: 250)],
                 base: rect.maxY, width: w, fill: 0x56708A, snow: 0xE4ECF2)
        cg.setFillColor(color(0x3E6B4F).cgColor)
        cg.fill(CGRect(x: 0, y: 420, width: w, height: rect.maxY - 420))
        var random = Seeded(state: 23)
        for index in 0..<16 {
            let x = CGFloat(index) * 50 + random.between(0, 30)
            pine(cg, x: x, base: random.between(440, 500), height: random.between(70, 120), fill: color(0x23402F))
        }
        frame(cg, rect, 0xFFFFFF)
    }

    private static func drawWoodland(_ cg: CGContext, _ rect: CGRect) {
        gradient(cg, rect, 0xC9B98C, 0x6E5B3A)
        var random = Seeded(state: 37)
        // Three depths of conifers, lighter and smaller towards the back.
        for (count, low, high, tone) in [(14, CGFloat(120), CGFloat(170), UInt32(0x8C8A5E)),
                                         (11, CGFloat(170), CGFloat(240), UInt32(0x5D6B43)),
                                         (8, CGFloat(250), CGFloat(340), UInt32(0x2F3F28))] {
            for index in 0..<count {
                let x = CGFloat(index) * rect.width / CGFloat(count - 1) + random.between(-20, 20)
                pine(cg, x: x, base: rect.maxY - random.between(10, 40), height: random.between(low, high), fill: color(tone))
            }
        }
        // Mushrooms on the forest floor.
        for x in [CGFloat(210), 260, 560] {
            let base = rect.maxY - 40
            cg.setFillColor(color(0xF1E6CF).cgColor)
            cg.fill(CGRect(x: x - 5, y: base - 26, width: 10, height: 26))
            cg.setFillColor(color(0xB5452F).cgColor)
            cg.addEllipse(in: CGRect(x: x - 22, y: base - 44, width: 44, height: 28))
            cg.fillPath()
            cg.setFillColor(color(0xF8F1E0).cgColor)
            for (dx, dy) in [(-9.0, -36.0), (5.0, -39.0), (12.0, -31.0)] {
                cg.fillEllipse(in: CGRect(x: x + dx - 3, y: base + dy - 3, width: 6, height: 6))
            }
        }
        frame(cg, rect, 0xF3E9CF)
    }

    private static func drawCelestial(_ cg: CGContext, _ rect: CGRect) {
        gradient(cg, rect, 0x0F1A3A, 0x2A2556)
        var random = Seeded(state: 53)
        for _ in 0..<180 {
            let r = random.between(0.6, 2.2)
            cg.setFillColor(color(0xFFFFFF, random.between(0.35, 0.95)).cgColor)
            cg.fillEllipse(in: CGRect(x: random.between(0, rect.width), y: random.between(0, rect.height), width: r * 2, height: r * 2))
        }
        // A crescent: a full disc with a background-coloured disc offset over it.
        let moon = CGRect(x: 520, y: 90, width: 140, height: 140)
        cg.setFillColor(color(0xF6E7B4).cgColor)
        cg.fillEllipse(in: moon)
        cg.setFillColor(color(0x15204A).cgColor)
        cg.fillEllipse(in: moon.offsetBy(dx: 38, dy: -18))
        // A made-up constellation.
        let points = [CGPoint(x: 110, y: 330), CGPoint(x: 180, y: 270), CGPoint(x: 260, y: 300),
                      CGPoint(x: 320, y: 220), CGPoint(x: 400, y: 250), CGPoint(x: 360, y: 340)]
        cg.setStrokeColor(color(0xBFD2FF, 0.6).cgColor)
        cg.setLineWidth(1.5)
        cg.addLines(between: points)
        cg.strokePath()
        for point in points {
            cg.setFillColor(color(0xFFF8E1).cgColor)
            cg.fillEllipse(in: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
        }
        frame(cg, rect, 0xF6E7B4)
    }
}
