import Foundation
// Reference semantics for the documented endpoints; interpolation is a native approximation.
enum BrushCompatibility {
    static func importedGrainDepth(_ property: String?, hasGrain: Bool) -> Double {
        guard hasGrain else { return 0 }
        // Legacy archives can omit depth while still supplying a grain texture.
        // Preserve the texture's range when no usable depth is specified.
        guard let value = property.flatMap(Double.init), value.isFinite else { return 1 }
        return min(1, max(0, value))
    }

    static func grainContrast(base: Float, pressure: Float, lightTouch: Float) -> Float {
        let lift = min(1, max(0, lightTouch)) * (1 - min(1, max(0, pressure)))
        return min(4, max(0.25, base) * (1 + 3 * lift))
    }

    static func grainPeriodScale(radius: Float, zoom: Float) -> Float {
        let z = min(1,max(0,zoom)); return max(0.05,radius/12)*(1-z)+z
    }
    static func grainCoordinate(dragged: SIMD2<Float>, stationary: SIMD2<Float>, movement: Float) -> SIMD2<Float> {
        let m = min(1,max(0,movement)); return dragged*(1-m)+stationary*m
    }
    static func directionalRotation(direction: Float, response: Float) -> Float { direction*min(1,max(-1,response)) }
}
