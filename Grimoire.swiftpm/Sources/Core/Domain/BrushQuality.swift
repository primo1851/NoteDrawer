import Foundation

// Native, explicit brush models. These are not claims about Procreate's internal algorithms.
enum BrushAccumulation: String, Codable, CaseIterable {
    case legacy, spacingCompensated, uniformStroke, glazeStroke
    /// Procreate's intense glaze (KAN-84): the strongest coverage wins, at full flow,
    /// over grain stretched so its densest part lays full color.
    case intense
    var usesStrokeMask: Bool { self == .uniformStroke || self == .glazeStroke || self == .intense }
    /// Within a stroke, the strongest dab wins instead of dabs glazing over each other.
    var keepsStrongest: Bool { self == .uniformStroke || self == .intense }
}
enum BrushQuality {
    static func unit(_ x: Float) -> Float { min(1,max(0,x)) }
    static func exposure(interval: Float, diameter: Float, mode: BrushAccumulation) -> Float {
        guard mode == .spacingCompensated || mode == .glazeStroke else { return 1 }
        return max(0.001, min(8, interval / max(0.001,diameter * 0.12)))
    }
    static func deposit(alpha: Float, interval: Float, diameter: Float, mode: BrushAccumulation) -> Float {
        let a = unit(alpha)
        guard mode == .spacingCompensated || mode == .glazeStroke, a > 0, a < 1 else { return a }
        // Reference deposition at 12% of actual diameter. Equal travel produces equal transmission.
        let ratio = exposure(interval:interval,diameter:diameter,mode:mode)
        return unit(-expm1(log1p(-a) * ratio))
    }
    // Reference equations for the GPU mask blend and final opacity cap.
    static func strokeCoverage(_ previous: Float, _ incoming: Float, mode: BrushAccumulation) -> Float {
        let a = unit(previous), b = unit(incoming)
        return mode.keepsStrongest ? max(a,b) : 1 - (1-a)*(1-b)
    }
    static func strokeOpacity(_ coverage: Float, limit: Float) -> Float { unit(coverage) * unit(limit) }
    static func speedScale(_ speed: Float, response: Float) -> Float {
        max(0.15, min(2, 1 - min(1,max(0,speed)/1200) * min(1,max(-1,response))))
    }
    static func opacity(_ base: Float, tilt: Float, tiltResponse: Float, speed: Float, speedResponse: Float) -> Float {
        unit(base * (1 - unit(tilt) * unit(tiltResponse)) * speedScale(speed,response:speedResponse))
    }
}

// Fine-line placement uses the same nominal diameter as the stamp generator.
// Random per-dab jitter is deliberately excluded from interval prediction.
enum FineStroke {
    static let minimumInterval: Float = 0.125
    static func diameter(size: Float, calibration: Float, pressure: Float, travel: Float, startTaper: Float, tilt: Float, tiltResponse: Float, speedScale: Float, taperStrength: Float = 1) -> Float {
        let taper: Float = startTaper > 0 ? max(0.05,min(1,travel/startTaper)) : 1
        return max(0.2,size*calibration*pressure*BrushFinishing.strength(taper,taperStrength)*(1+tilt*tiltResponse)*speedScale)
    }
    static func interval(diameter: Float, spacing: Float) -> Float { max(minimumInterval,diameter*max(0,spacing)) }
}
