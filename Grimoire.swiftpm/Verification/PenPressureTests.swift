import Foundation

/// KAN-80: each pen's own pressure curve, and pressure smoothed by distance moved.
func penPressureTest() {
    let defaults = UserDefaults(suiteName: "grimoire.penPressureTest")!
    for pen in PenKind.allCases { defaults.removeObject(forKey: PenPressure.key(pen)) }

    // No curve: exactly Settings › Pressure.
    for p in [0.0, 0.2, 0.5, 0.9, 1.0] {
        let general = Double(BrushSensors.globalPressure(Float(p), gamma: 1.3))
        precondition(abs(PenPressure.felt(p, gamma: 1.3, curve: nil) - general) < 1e-6, "no curve must change nothing")
    }

    // A soft curve reaches more width from a light touch, and stays in order.
    let soft = [BrushPressurePoint(x: 0, y: 0), BrushPressurePoint(x: 0.3, y: 0.6), BrushPressurePoint(x: 1, y: 1)]
    precondition(PenPressure.felt(0.3, gamma: 1, curve: soft) > PenPressure.felt(0.3, gamma: 1, curve: nil) + 0.2)
    var last = -1.0
    for i in 0...20 {
        let value = PenPressure.felt(Double(i) / 20, gamma: 1, curve: soft)
        precondition(value >= last - 1e-9, "a curve must not reverse pressure")
        last = value
    }

    // Saved per pen, read back exactly; other pens keep none; a straight line or nil clears it.
    PenPressure.save(soft, for: .fountain, in: defaults)
    precondition(PenPressure.curve(for: .fountain, in: defaults) == soft, "curve must round-trip")
    precondition(PenPressure.curve(for: .fineliner, in: defaults) == nil, "other pens keep no curve")
    PenPressure.save([BrushPressurePoint(x: 0, y: 0), BrushPressurePoint(x: 1, y: 1)], for: .fountain, in: defaults)
    precondition(PenPressure.curve(for: .fountain, in: defaults) == nil, "a straight line clears the curve")
    PenPressure.save(soft, for: .dip, in: defaults)
    PenPressure.save(nil, for: .dip, in: defaults)
    precondition(PenPressure.curve(for: .dip, in: defaults) == nil, "nil clears the curve")
    precondition(PenPressure.encode([BrushPressurePoint(x: 0.5, y: 0), BrushPressurePoint(x: 0.2, y: 1)]) == nil,
                 "out-of-order points are refused")
    defaults.set("not a curve", forKey: PenPressure.key(.pencil))
    precondition(PenPressure.curve(for: .pencil, in: defaults) == nil, "a damaged setting reads as no curve")

    // Smoothing by distance: held still, a pressure jump settles slowly; moving, it shows at once.
    func step(moving: Double, byDistance: Bool) -> Double {
        var filter = InkStabilizer(minimumCutoff: 1000, speedResponse: 0)
        filter.pressureByDistance = byDistance
        _ = filter.filter(x: 0, y: 0, pressure: 0.2, time: 0)
        return filter.filter(x: moving, y: 0, pressure: 0.8, time: 1.0 / 120).pressure
    }
    let still = step(moving: 0, byDistance: true)
    let travelled = step(moving: 6, byDistance: true)
    precondition(still < 0.35, "held still, pressure jitter is calmed (\(still))")
    precondition(travelled > 0.7, "moving, a real swell shows at once (\(travelled))")
    // Off by default: the time filter is untouched.
    precondition(abs(step(moving: 0, byDistance: false) - step(moving: 6, byDistance: false)) < 1e-9,
                 "by time, distance must not matter")
    // The default follows Natural strokes; the writer's own choice wins either way.
    defaults.removeObject(forKey: PenPressure.byDistanceKey)
    precondition(PenPressure.smoothsByDistance(natural: true, in: defaults))
    precondition(!PenPressure.smoothsByDistance(natural: false, in: defaults))
    defaults.set(false, forKey: PenPressure.byDistanceKey)
    precondition(!PenPressure.smoothsByDistance(natural: true, in: defaults))
    defaults.set(true, forKey: PenPressure.byDistanceKey)
    precondition(PenPressure.smoothsByDistance(natural: false, in: defaults))
    print("PASS: each pen keeps its own pressure curve, and pressure can be smoothed by distance")
}
