import Foundation
struct BrushPressurePoint: Codable, Equatable {
    var x: Double
    var y: Double
}
enum BrushPressure {
    static func parse(_ raw: String) -> [BrushPressurePoint]? {
        let points = raw.split(separator: ";").compactMap { item -> BrushPressurePoint? in
            let values = item.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            guard values.count == 2, values.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return nil }
            return BrushPressurePoint(x:values[0],y:values[1])
        }.sorted { $0.x < $1.x }
        guard points.count >= 2, points.count == raw.split(separator: ";").count, zip(points,points.dropFirst()).allSatisfy({ $0.0.x < $0.1.x }) else { return nil }
        return points
    }
    static func evaluate(_ input: Float, _ curve: [BrushPressurePoint]?) -> Float {
        let x = Double(min(1,max(0,input)))
        guard let curve, let first = curve.first, let last = curve.last else { return Float(x) }
        if x <= first.x { return Float(first.y) }; if x >= last.x { return Float(last.y) }
        for (a,b) in zip(curve,curve.dropFirst()) where x >= a.x && x <= b.x && b.x > a.x {
            return Float(a.y + (b.y-a.y)*(x-a.x)/(b.x-a.x))
        }
        return Float(x)
    }
}
