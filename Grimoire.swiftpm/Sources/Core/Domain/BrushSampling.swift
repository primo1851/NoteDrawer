import Foundation

// Distance to the next stamp is tracked as a fraction of the current interval.
// A stroke starts with an explicit initial dab; subsequent segments never repeat it.
struct BrushSampling {
    private(set) var phase: Double = 0
    mutating func reset() { phase = 0 }
    mutating func offsets(distance: Float, interval: Float, minimum: Float = 0.25) -> [Float] {
        guard distance.isFinite, interval.isFinite, distance > 0, interval > 0 else { return [] }
        let step = max(Double(max(0.0625,minimum)), Double(interval))
        let length = Double(distance)
        let epsilon = step * 1e-9
        var next = (1 - phase) * step
        var positions: [Float] = []
        while next <= length + epsilon {
            positions.append(Float(min(next, length)))
            next += step
        }
        phase = min(0.999999, max(0, 1 - (next-length)/step))
        return positions
    }
    // Integrate reciprocal spacing along a segment with linearly varying interval.
    // This preserves phase when coalesced samples split the same pressure ramp.
    mutating func adaptiveOffsets(distance: Float, startInterval: Float, endInterval: Float, minimum: Float = 0.25) -> [Float] {
        guard distance.isFinite, startInterval.isFinite, endInterval.isFinite,
              distance > 0, startInterval > 0, endInterval > 0 else { return [] }
        let floor = Double(max(0.0625,minimum))
        let length = Double(distance), a = max(floor, Double(startInterval)), b = max(floor, Double(endInterval))
        let k = (b-a)/length
        if abs(b-a) <= a*1e-6 { return offsets(distance: distance, interval: Float(a), minimum: minimum) }
        let cycles = log1p((b-a)/a)/k
        guard cycles.isFinite, cycles >= 0 else { return [] }
        var next = 1-phase
        var result: [Float] = []
        while next <= cycles + 1e-9 {
            let position = a*expm1(k*next)/k
            result.append(Float(min(length,max(0,position))))
            next += 1
        }
        phase = min(0.999999,max(0,1-(next-cycles)))
        return result
    }

}

struct BrushCalibrationRandom {
    private var state: UInt64
    init(seed:UInt64 = 0xD1B54A32D192ED03){state=seed}
    mutating func next() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float(state >> 40) / 16777216
    }
}
