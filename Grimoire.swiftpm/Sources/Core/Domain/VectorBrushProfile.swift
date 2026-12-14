import Foundation

enum BrushRenderingMethod:String,Codable,CaseIterable {case automatic,solidVector}
// Explicit solid-ink approximation; not a conversion of shape/grain textures.
struct VectorBrushProfile:Codable,Equatable {
    var name:String
    var size:Double,opacity:Double,pressureGamma:Double,response:Double
    var pressureEnabled:Bool
    var curve:[BrushPressurePoint]?
    func radius(diameter:Double,pressure:Double,globalGamma:Double)->Double{
        let force=BrushSensors.globalPressure(Float(pressure),gamma:Float(globalGamma))
        let response=BrushSensors.pressure(force,gamma:Float(pressureGamma),curve:curve,response:Float(response),enabled:pressureEnabled)
        return max(0.05,diameter/2*Double(response))
    }
}
