import Foundation

/// Settings for a layer's colour adjustment. Neutral values change nothing.
struct ColorAdjustment: Equatable {
    var hue = 0.0
    var saturation = 1.0
    var brightness = 0.0
    var contrast = 1.0
    var exposure = 0.0
    var shadows = 0.0
    var midtones = 0.0
    var highlights = 0.0
    var gradientMap = false
    var gradientStrength = 1.0
    var blur = 0.0
    var sharpness = 0.0

    var curved: Bool { shadows != 0 || midtones != 0 || highlights != 0 }
    var changed: Bool { self != ColorAdjustment() && (self.withoutInactiveGradient != ColorAdjustment()) }
    private var withoutInactiveGradient: ColorAdjustment {
        var copy = self
        if !gradientMap { copy.gradientStrength = 1 }
        return copy
    }

    /// Five points for a tone curve, from black to white. Each slider lifts or lowers its part of
    /// the range; the curve never turns back on itself, so tones keep their order.
    var curvePoints: [(x: Double, y: Double)] {
        func clamp(_ v: Double) -> Double { min(1, max(0, v.isFinite ? v : 0)) }
        let raw = [
            (0.0, clamp(shadows * 0.4)),
            (0.25, clamp(0.25 + shadows * 0.6 + midtones * 0.3)),
            (0.5, clamp(0.5 + midtones * 0.6)),
            (0.75, clamp(0.75 + highlights * 0.6 + midtones * 0.3)),
            (1.0, clamp(1 + highlights * 0.4)),
        ]
        var points: [(x: Double, y: Double)] = []
        var floor = 0.0
        for (x, y) in raw {
            floor = max(floor, y)
            points.append((x: x, y: floor))
        }
        return points
    }
}
