import Foundation

/// Page coordinates are PDF points (1/72 inch). Physical units are derived from them, never stored.
enum PhysicalLength {
    static let pointsPerMillimetre = 72 / 25.4
    static func points(millimetres: Double) -> Double { millimetres * pointsPerMillimetre }
    static func millimetres(points: Double) -> Double { points / pointsPerMillimetre }
    /// "12.5 mm", with a fixed decimal separator so exported labels and tests agree.
    static func label(points: Double) -> String {
        String(format: "%.1f mm", locale: Locale(identifier: "en_US_POSIX"), millimetres(points: points))
    }
}

extension GeometryItem {
    /// The measured dimension: a line's length or a circle's diameter, in millimetres.
    var measuredMillimetres: Double {
        PhysicalLength.millimetres(points: shape == "Line" ? hypot(width, height) : width)
    }
}

extension DomainLayer {
    /// A measured line or circle centred on the page. A line points along `angle` degrees;
    /// the length is the line's length or the circle's diameter. The result is an ordinary
    /// geometry layer: it can be edited, undone, saved and exported like any other.
    static func measured(circle: Bool, millimetres: Double, angle: Double, on page: DomainPage) -> DomainLayer {
        let length = PhysicalLength.points(millimetres: max(0, millimetres))
        var item = GeometryItem()
        item.shape = circle ? "Circle" : "Line"
        item.x = page.width / 2
        item.y = page.height / 2
        item.width = length
        item.height = circle ? length : 0
        var layer = DomainLayer(name: circle ? "Measured circle" : "Measured line", kind: .geometry)
        layer.payload = try? JSONEncoder().encode(item)
        if !circle { layer.transform = LayerTransform(rotation: angle) }
        return layer
    }

    /// The geometry of a geometry layer, or nil for any other kind of layer.
    var geometryItem: GeometryItem? {
        guard kind == .geometry else { return nil }
        return payload.flatMap { try? JSONDecoder().decode(GeometryItem.self, from: $0) } ?? GeometryItem()
    }

    /// Sets a measured line's length or circle's diameter, keeping its centre and direction.
    mutating func setMeasured(millimetres: Double) {
        guard var item = geometryItem else { return }
        let length = PhysicalLength.points(millimetres: max(0, millimetres))
        if item.shape == "Line" {
            let current = hypot(item.width, item.height)
            if current > 0 {
                item.width *= length / current
                item.height *= length / current
            } else {
                item.width = length
            }
        } else {
            let ratio = item.width > 0 ? item.height / item.width : 1
            item.width = length
            item.height = length * ratio
        }
        payload = try? JSONEncoder().encode(item)
    }
}
