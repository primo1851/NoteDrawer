import Foundation

// Reference smoothing coefficient expressed at 120 Hz, not per event.
// Elapsed-time conversion makes the response independent of input delivery rate.
enum BrushInput {
    static func retention(_ amount: Float, elapsed: Double) -> Float {
        guard amount.isFinite, elapsed.isFinite else { return 0 }
        let a = min(0.999, max(0, amount))
        if elapsed <= 0 { return 1 }
        if a == 0 { return 0 }
        return Float(pow(Double(a), elapsed * 120))
    }
    static func speed(from: SIMD2<Float>, to: SIMD2<Float>, elapsed: Double) -> Float {
        guard elapsed.isFinite, elapsed > 0 else { return 0 }
        let delta = to - from
        return min(3000, sqrt(delta.x*delta.x+delta.y*delta.y)/Float(elapsed))
    }
    // Bound spatial lag without changing a brush's pressure or grain response.
    static func limitLag(_ filtered:SIMD2<Float>,raw:SIMD2<Float>,diameter:Float)->SIMD2<Float> {
        let d=raw-filtered;let distance=sqrt(d.x*d.x+d.y*d.y)
        let limit=max(2,min(12,diameter*0.5))
        guard distance.isFinite,distance>limit else{return filtered}
        return raw-d*(limit/distance)
    }
    // Bound visible lag in screen points, independent of canvas zoom.
    static func limitScreenLag(_ filtered:SIMD2<Float>,raw:SIMD2<Float>,diameter:Float,screenScale:Float)->SIMD2<Float> {
        let zoom=max(0.08,screenScale.isFinite ? screenScale : 1)
        let limit=max(1,min(4,diameter*zoom*0.35))/zoom
        let d=raw-filtered;let distance=sqrt(d.x*d.x+d.y*d.y)
        guard distance.isFinite,distance>limit else{return filtered}
        return raw-d*(limit/distance)
    }
    static func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a+(b-a)*t }
    static func angle(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + atan2(sin(b-a),cos(b-a))*t
    }
}
