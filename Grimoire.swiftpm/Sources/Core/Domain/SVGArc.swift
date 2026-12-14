import Foundation

// SVG endpoint arcs are represented as cubic segments of at most 90 degrees.
// This is an approximation of elliptical arcs, not a bitmap conversion.
enum SVGArc {
    static func cubics(from start:LassoPoint,values v:[Double])throws->[SVGCommand]{
        guard v.count==7, v[3]==0 || v[3]==1, v[4]==0 || v[4]==1 else{throw DomainError.invalid}
        let end=LassoPoint(x:v[5],y:v[6]);if start==end{return []}
        var rx=abs(v[0]),ry=abs(v[1]);if rx==0 || ry==0{return [SVGCommand(op:"L",values:[end.x,end.y])]}
        let phi=v[2].truncatingRemainder(dividingBy:360) * .pi/180,cp=cos(phi),sp=sin(phi),dx=(start.x-end.x)/2,dy=(start.y-end.y)/2
        let x=cp*dx+sp*dy,y = -sp*dx+cp*dy
        let lambda=pow(x/rx,2)+pow(y/ry,2);guard lambda.isFinite else{throw DomainError.invalid};if lambda>1{let factor=sqrt(lambda);rx*=factor;ry*=factor}
        let xx=x/rx,yy=y/ry,n=xx*xx+yy*yy;guard n>0,n.isFinite else{throw DomainError.invalid}
        let factor=(v[3]==v[4] ? -1.0:1.0)*sqrt(max(0,(1-n)/n)),cxp=factor*rx*yy,cyp = -factor*ry*xx
        let cx=cp*cxp-sp*cyp+(start.x+end.x)/2,cy=sp*cxp+cp*cyp+(start.y+end.y)/2
        let a=atan2((y-cyp)/ry,(x-cxp)/rx),b=atan2((-y-cyp)/ry,(-x-cxp)/rx)
        var sweep=b-a;if v[4]==0 && sweep>0{sweep-=2 * .pi};if v[4]==1 && sweep<0{sweep+=2 * .pi}
        guard sweep.isFinite else{throw DomainError.invalid};let count=max(1,Int(ceil(abs(sweep)/(.pi/2)))),step=sweep/Double(count)
        func point(_ x:Double,_ y:Double)->LassoPoint{LassoPoint(x:cx+cp*rx*x-sp*ry*y,y:cy+sp*rx*x+cp*ry*y)}
        var out:[SVGCommand]=[]
        for i in 0..<count{
            let s=a+Double(i)*step,e=s+step,k=4.0/3*tan(step/4)
            let c1=point(cos(s)-k*sin(s),sin(s)+k*cos(s)),c2=point(cos(e)+k*sin(e),sin(e)-k*cos(e)),p=i==count-1 ? end:point(cos(e),sin(e))
            let c=SVGCommand(op:"C",values:[c1.x,c1.y,c2.x,c2.y,p.x,p.y]);guard c.valid else{throw DomainError.invalid};out.append(c)
        };return out
    }
}
