import Foundation

// Reference equations use premultiplied RGBA, matching the Metal wet fragment.
enum WetPaint {
    static func transport(_ delta: SIMD2<Float>, radius: Float) -> SIMD2<Float> {
        let length = sqrt(delta.x*delta.x+delta.y*delta.y)
        guard length.isFinite, length > 0, radius.isFinite, radius > 0 else {return .zero}
        return delta * min(1,radius/length)
    }
    static func smudge(_ dst: SIMD4<Float>, _ source: SIMD4<Float>, coverage: Float, strength: Float) -> SIMD4<Float> {
        let t=BrushQuality.unit(coverage)*BrushQuality.unit(strength)
        return dst*(1-t)+source*t
    }
    static func wet(_ dst: SIMD4<Float>, _ source: SIMD4<Float>, color: SIMD3<Float>, coverage: Float, strength: Float, deposit: Float) -> SIMD4<Float> {
        let dragged=smudge(dst,source,coverage:coverage,strength:strength)
        let sample=source.w>0.0001 ? SIMD3<Float>(source.x,source.y,source.z)/source.w : color
        let t=BrushQuality.unit(strength*source.w)
        let pigment=color*(1-t)+sample*t
        let a=BrushQuality.unit(coverage*deposit)
        return SIMD4<Float>(pigment.x*a,pigment.y*a,pigment.z*a,a)+dragged*(1-a)
    }
}
