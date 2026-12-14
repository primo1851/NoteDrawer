import Foundation

// Independent sensor conditioning: time constants in milliseconds, not event counts.
// Position stabilization remains separate, so pressure smoothing need not add position lag.
enum BrushSensors {
    static func globalPressure(_ force:Float,gamma:Float)->Float {
        let g = gamma.isFinite ? max(0.5,min(2,gamma)) : 1
        return pow(BrushQuality.unit(force),g)
    }
    static func filtered(previous: Float, sample: Float, elapsed: Double, milliseconds: Double) -> Float {
        guard previous.isFinite, sample.isFinite else { return 0 }
        guard milliseconds.isFinite, milliseconds > 0 else { return sample }
        guard elapsed.isFinite, elapsed > 0 else { return previous }
        let weight = Float(-expm1(-elapsed * 1000 / milliseconds))
        return previous + (sample-previous)*weight
    }
    static func pressure(_ force: Float, gamma: Float, curve: [BrushPressurePoint]?, response: Float, enabled: Bool) -> Float {
        guard enabled else { return 1 }
        let f = pow(BrushQuality.unit(force),max(0.25,min(4,gamma)))
        let r = BrushQuality.unit(response)
        return max(0.04,1-r+r*BrushPressure.evaluate(f,curve))
    }
    static func terminalPressure(reported: Float, previous: Float) -> Float {
        // Pencil lift-off may report zero despite the final location having been drawn in contact.
        reported <= 0 ? BrushQuality.unit(previous) : BrushQuality.unit(reported)
    }
}
