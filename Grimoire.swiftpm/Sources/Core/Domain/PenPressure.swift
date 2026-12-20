import Foundation

/// Each built-in pen's own pressure curve (KAN-80), applied after Settings › Pressure, so a
/// fountain pen can swell from a light touch while the fineliner stays even. Saved per pen kind
/// on this iPad; strokes keep the widths they were written with.
enum PenPressure {
    static func key(_ pen: PenKind) -> String { "grimoire.pen.\(pen.rawValue).pressureCurve" }

    static func curve(for pen: PenKind, in defaults: UserDefaults = .standard) -> [BrushPressurePoint]? {
        defaults.string(forKey: key(pen)).flatMap(BrushPressure.parse)
    }

    /// Saves a curve for a pen; nil, or a straight line, goes back to no curve.
    static func save(_ curve: [BrushPressurePoint]?, for pen: PenKind, in defaults: UserDefaults = .standard) {
        if let curve, !isLinear(curve), let text = encode(curve) {
            defaults.set(text, forKey: key(pen))
        } else {
            defaults.removeObject(forKey: key(pen))
        }
    }

    /// The text `BrushPressure.parse` reads back; nil for a curve it would refuse.
    static func encode(_ curve: [BrushPressurePoint]) -> String? {
        guard zip(curve, curve.dropFirst()).allSatisfy({ $0.0.x < $0.1.x }) else { return nil }
        let text = curve.map { String(format: "%.4f,%.4f", $0.x, $0.y) }.joined(separator: ";")
        return BrushPressure.parse(text) == nil ? nil : text
    }

    static func isLinear(_ curve: [BrushPressurePoint]) -> Bool {
        curve.allSatisfy { abs($0.x - $0.y) < 0.0005 }
    }

    /// The pressure a pen works with: the Pencil's reading through Settings › Pressure, then the pen's curve.
    static func felt(_ pressure: Double, gamma: Double, curve: [BrushPressurePoint]?) -> Double {
        let general = BrushSensors.globalPressure(Float(pressure), gamma: Float(gamma))
        return Double(BrushPressure.evaluate(general, curve))
    }

    /// Pen and brushes: smooth pressure by how far the nib moved rather than by time.
    static let byDistanceKey = "grimoire.ink.pressureByDistance"

    /// Whether pressure is smoothed by distance: on with Natural strokes, unless the writer chose.
    static func smoothsByDistance(natural: Bool, in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: byDistanceKey) as? Bool ?? natural
    }
}
