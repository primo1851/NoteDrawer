import Foundation

// Standard transfer curve shared by sRGB and Display P3. Linear compositing
// happens before this final output encoding; alpha is never gamma encoded.
enum ProfessionalColor {
    static func encode(_ linear: Float) -> Float {
        let x = linear.isFinite ? max(0,min(1,linear)) : 0
        return x <= 0.0031308 ? 12.92*x : 1.055*pow(x,1/2.4)-0.055
    }
    static func decode(_ encoded: Float) -> Float {
        let x = encoded.isFinite ? max(0,min(1,encoded)) : 0
        return x <= 0.04045 ? x/12.92 : pow((x+0.055)/1.055,2.4)
    }
    static func output16(_ linear: Float) -> UInt16 {
        UInt16((max(0,min(1,encode(linear)))*65535).rounded())
    }
    // PNG's IHDR has a fixed layout. Reject an encoder that silently reduces depth.
    static func is16BitPNG(_ data: Data) -> Bool {
        let bytes = Array(data.prefix(29))
        return bytes.count == 29 && Array(bytes.prefix(8)) == [137,80,78,71,13,10,26,10] && Array(bytes[12..<16]) == [73,72,68,82] && bytes[24] == 16
    }

    static func matchesPNG(_ data: Data, pixels: PagePixels, depth: UInt8) -> Bool {
        let bytes = Array(data.prefix(33))
        guard bytes.count == 33, Array(bytes.prefix(8)) == [137, 80, 78, 71, 13, 10, 26, 10],
              Array(bytes[8..<16]) == [0, 0, 0, 13, 73, 72, 68, 82], bytes[24] == depth else { return false }
        func number(at index: Int) -> Int {
            bytes[index..<index + 4].reduce(0) { ($0 << 8) | Int($1) }
        }
        return number(at: 16) == pixels.width && number(at: 20) == pixels.height
    }
}
extension WetPaint {
    // Bilinear interpolation operates on premultiplied samples, not straight RGB.
    static func bilinear(_ a: SIMD4<Float>,_ b: SIMD4<Float>,_ c: SIMD4<Float>,_ d: SIMD4<Float>, x:Float,y:Float)->SIMD4<Float> {
        let u=BrushQuality.unit(x),v=BrushQuality.unit(y)
        return (a*(1-u)+b*u)*(1-v)+(c*(1-u)+d*u)*v
    }
}

extension WetPaint {
    static func preserveAlpha(_ result: SIMD4<Float>, destination: SIMD4<Float>) -> SIMD4<Float> {
        guard destination.w > 0.000001 else{return .zero}
        guard result.w > 0.000001 else{return destination}
        let rgb=SIMD3<Float>(result.x,result.y,result.z)/result.w
        return SIMD4<Float>(BrushQuality.unit(rgb.x)*destination.w,BrushQuality.unit(rgb.y)*destination.w,BrushQuality.unit(rgb.z)*destination.w,destination.w)
    }
}
