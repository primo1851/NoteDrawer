import Foundation

// Confirmed samples only. Exact replay still uses the stored resolved dabs,
// because the importer and sampling algorithm may change across versions.
struct RecordedBrushSample: Codable, Equatable {
    var x:Double,y:Double,pressure:Double,altitude:Double,azimuth:Double,roll:Double,time:Double
    var valid:Bool {[x,y,pressure,altitude,azimuth,roll,time].allSatisfy(\.isFinite) && (0...1).contains(pressure) && abs(x)<=1e7 && abs(y)<=1e7}
    func transformed(_ t:LassoTransform,around c:LassoPoint)->Self{var s=self;let p=t.point(LassoPoint(x:x,y:y),around:c);s.x=p.x;s.y=p.y;s.azimuth+=t.rotation * .pi/180;return s}
}
struct RecordedBrushStroke: Codable, Equatable {
    var id:UUID, styleID:UUID?, seed:UInt64
    var size:Double, opacity:Double, pressureGamma:Double, inputScale:Double
    var responsive:Bool, erasing:Bool, smudging:Bool, alphaLocked:Bool
    var samples:[RecordedBrushSample]=[]
    var truncated=false
    mutating func append(_ s:RecordedBrushSample){guard s.valid else{return};if samples.last==s{return};guard samples.count<200000 else{truncated=true;return};samples.append(s)}
    mutating func transform(_ t:LassoTransform,around c:LassoPoint){samples=samples.map{$0.transformed(t,around:c)};size *= t.scale}
}
