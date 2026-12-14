import Foundation

// CPU reference for the Metal source-atop alpha-lock pipeline. Both colors
// use premultiplied RGB; source alpha determines deposition strength.
enum LayerCompositing {
    static func sourceAtop(_ source: SIMD4<Float>, _ destination: SIMD4<Float>) -> SIMD4<Float> {
        let result=source*destination.w + destination*(1-source.w)
        return SIMD4<Float>(result.x,result.y,result.z,destination.w)
    }
    static func luminanceMask(red:UInt8,green:UInt8,blue:UInt8)->UInt8 {
        UInt8(min(255,max(0,(0.2126*Double(red)+0.7152*Double(green)+0.0722*Double(blue)).rounded())))
    }
}
