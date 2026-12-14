import Foundation

// SVG similarity transforms can be baked into path coordinates while retaining
// uniform stroke width. Nonuniform/sheared strokes require a richer model.
struct SVGSimilarity: Equatable {
    var a=1.0,b=0.0,tx=0.0,ty=0.0
    var scale:Double{hypot(a,b)}
    func point(_ x:Double,_ y:Double)->LassoPoint{LassoPoint(x:a*x-b*y+tx,y:b*x+a*y+ty)}
    func composed(_ inner:Self)->Self{let p=point(inner.tx,inner.ty);return Self(a:a*inner.a-b*inner.b,b:b*inner.a+a*inner.b,tx:p.x,ty:p.y)}
    static func parse(_ text:String)throws->Self {
        let regex=try NSRegularExpression(pattern:"([A-Za-z]+)\\s*\\(([^()]*)\\)")
        let ns=text as NSString;var pos=0,result=Self()
        for match in regex.matches(in:text,range:NSRange(location:0,length:ns.length)){
            guard ns.substring(with:NSRange(location:pos,length:match.range.location-pos)).allSatisfy({$0.isWhitespace || $0==","}) else{throw DomainError.invalid};pos=match.range.location+match.range.length
            let name=ns.substring(with:match.range(at:1)),raw=ns.substring(with:match.range(at:2))
            let numbers=raw.split(whereSeparator:{$0.isWhitespace || $0==","}).compactMap{Double($0)}
            guard numbers.count==raw.split(whereSeparator:{$0.isWhitespace || $0==","}).count,numbers.allSatisfy({$0.isFinite && abs($0)<=1e7}) else{throw DomainError.invalid}
            let t:Self
            switch name {
            case "translate" where (1...2).contains(numbers.count):t=Self(tx:numbers[0],ty:numbers.count==2 ? numbers[1]:0)
            case "scale" where (1...2).contains(numbers.count) && (numbers.count==1 || numbers[0]==numbers[1]) && numbers[0] != 0:t=Self(a:numbers[0])
            case "rotate" where numbers.count==1 || numbers.count==3:
                let r=numbers[0] * .pi/180,rot=Self(a:cos(r),b:sin(r));if numbers.count==3{t=Self(tx:numbers[1],ty:numbers[2]).composed(rot).composed(Self(tx:-numbers[1],ty:-numbers[2]))}else{t=rot}
            case "matrix" where numbers.count==6 && abs(numbers[0]-numbers[3])<1e-8 && abs(numbers[1]+numbers[2])<1e-8:t=Self(a:numbers[0],b:numbers[1],tx:numbers[4],ty:numbers[5])
            default:throw SVGImportFailure.unsupported("Nonuniform or unsupported transform: \(name)")
            }
            result=result.composed(t)
            guard result.scale.isFinite,result.scale>1e-12,[result.a,result.b,result.tx,result.ty].allSatisfy({$0.isFinite && abs($0)<=1e9}) else{throw DomainError.invalid}
        }
        guard ns.substring(from:pos).allSatisfy({$0.isWhitespace || $0==","}) else{throw DomainError.invalid};return result
    }
    func apply(_ shape:SVGShape)->SVGShape{var s=shape;s.strokeWidth*=scale;s.commands=s.commands.map{c in var c=c;for i in stride(from:0,to:c.values.count,by:2){let p=point(c.values[i],c.values[i+1]);c.values[i]=p.x;c.values[i+1]=p.y};return c};return s}
}
