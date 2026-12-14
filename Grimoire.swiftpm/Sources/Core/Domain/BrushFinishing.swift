import Foundation

enum BrushFinishing {
    static func archiveTaperLength(_ normalized:Float,diameter:Float)->Float {min(100,2*max(0,diameter)*BrushQuality.unit(normalized))}
    static func strength(_ t:Float,_ amount:Float)->Float {let a=BrushQuality.unit(amount),v=BrushQuality.unit(t);return a==1 ? v : (a==0 ? 1 : 1-a*(1-v))}
    static func wetPressure(_ base:Float,pressure:Float,response:Float)->Float {BrushQuality.unit(base)*strength(pressure,response)}
    static func taper(_ t:Float)->Float {let x=max(0,min(1,t));return max(0.05,x*x*(3-2*x))}
    static func pickup(_ center:SIMD4<Float>,_ neighbors:[SIMD4<Float>])->SIMD4<Float> {
        guard neighbors.count==4 else{return center};return center*0.5+neighbors.reduce(.zero,+)*0.125
    }
    static func signedDecode(_ x:Float)->Float {let a=abs(x);let y=a<=0.04045 ? a/12.92 : pow((a+0.055)/1.055,2.4);return x<0 ? -y:y}
    static func signedEncode(_ x:Float)->Float {let a=abs(x);let y=a<=0.0031308 ? 12.92*a : 1.055*pow(a,1/2.4)-0.055;return x<0 ? -y:y}
    static func linearP3(_ x:SIMD3<Float>)->SIMD3<Float> {SIMD3(0.8225929*x.x+0.1775340*x.y,0.0331995*x.x+0.9667835*x.y,0.0170853*x.x+0.0723957*x.y+0.9103015*x.z)}
    static func sourceOver(_ source:SIMD4<Float>,_ destination:SIMD4<Float>)->SIMD4<Float> {source+destination*(1-source.w)}
}
