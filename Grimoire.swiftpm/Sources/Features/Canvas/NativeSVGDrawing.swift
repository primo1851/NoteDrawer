import UIKit

extension SVGShape {
    var path:CGPath {
        let p=CGMutablePath()
        for c in commands {
            let v=c.values
            func point(_ i:Int)->CGPoint{CGPoint(x:v[i],y:v[i+1])}
            switch c.op {
            case "M":p.move(to:point(0))
            case "L":p.addLine(to:point(0))
            case "C":p.addCurve(to:point(4),control1:point(0),control2:point(2))
            case "Q":p.addQuadCurve(to:point(2),control:point(0))
            case "Z":p.closeSubpath()
            default:break
            }
        }
        return p
    }
    static func cgColor(_ rgba:[Double]?)->CGColor?{guard let c=rgba,c.count==4 else{return nil};return UIColor(red:CGFloat(c[0]),green:CGFloat(c[1]),blue:CGFloat(c[2]),alpha:CGFloat(c[3])).cgColor}
    func draw(in context:CGContext){
        if let color=Self.cgColor(fill){context.setFillColor(color);context.addPath(path);context.drawPath(using:evenOdd ? .eoFill:.fill)}
        if let color=Self.cgColor(stroke),strokeWidth>0{context.setStrokeColor(color);context.setLineWidth(CGFloat(strokeWidth));context.setLineCap(.butt);context.setLineJoin(.miter);context.setMiterLimit(4);context.addPath(path);context.strokePath()}
    }
    func displayLayer()->CAShapeLayer {
        let layer=CAShapeLayer();layer.path=path;layer.fillColor=Self.cgColor(fill);layer.strokeColor=strokeWidth>0 ? Self.cgColor(stroke):nil;layer.lineWidth=CGFloat(strokeWidth);layer.lineJoin = .miter;layer.lineCap = .butt;layer.miterLimit=4;layer.fillRule=evenOdd ? .evenOdd:.nonZero;return layer
    }
}
