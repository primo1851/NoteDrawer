import Foundation

// Archive limits are relative; 120 document points remains a provisional
// reference diameter, not a measured Procreate pixel conversion.
struct BrushControlRange {
    let lower: Double
    let upper: Double
    init(minimum: Double?, maximum: Double?, reference: Double = 120, floor: Double = 0.5) {
        let lo = minimum.flatMap { $0.isFinite ? $0 : nil } ?? 0
        let hi = maximum.flatMap { $0.isFinite ? $0 : nil } ?? 1
        lower = max(floor, reference * min(8, max(0, lo)))
        upper = max(lower + 0.001, reference * min(8, max(lo, hi)))
    }
    func value(_ fraction: Double) -> Double { lower + (upper-lower) * min(1,max(0,fraction)) }
    func fraction(_ value: Double) -> Double { min(1,max(0,(value-lower)/(upper-lower))) }
}
