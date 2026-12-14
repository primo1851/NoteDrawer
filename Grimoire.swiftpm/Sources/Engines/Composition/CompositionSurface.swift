import SwiftUI
import UIKit
import PencilKit
import PhotosUI

final class CompositionSurface: UIView, UIGestureRecognizerDelegate {
    let page = UIView(frame: CGRect(x:0,y:0,width:768,height:1024))
    let paint = PaintView()
    let vector = VectorView(frame: CGRect(x:0,y:0,width:768,height:1024))
    let ink = PKCanvasView(frame: CGRect(x:0,y:0,width:768,height:1024))
    let photo = UIImageView(frame: CGRect(x:120,y:120,width:528,height:784))
    var lastFit = 0, lastClear = 0
    private var scale: CGFloat = 1, angle: CGFloat = 0
    private var previous: (CGPoint,CGFloat,CGFloat)?
    private var lastBounds = CGSize.zero
    var alphas: [CGFloat] = [1,1,1,1]
    private var lastActive = -1
    private var lastOpacity = 1.0
    override init(frame: CGRect) {
        super.init(frame: frame); backgroundColor = UIColor(white:0.12,alpha:1); clipsToBounds = true
        page.backgroundColor = UIColor(red:0.96,green:0.94,blue:0.89,alpha:1); page.clipsToBounds = true; addSubview(page)
        paint.frame = page.bounds; paint.textured = true
        ink.backgroundColor = .clear; ink.isOpaque = false; ink.isScrollEnabled = false; ink.overrideUserInterfaceStyle = .light; ink.drawingPolicy = .pencilOnly; ink.tool = PKInkingTool(.pen,color:.black,width:5)
        photo.contentMode = .scaleAspectFit
        for v in [photo,vector,paint,ink] as [UIView] { page.addSubview(v) }
        let g = UIPanGestureRecognizer(target:self,action:#selector(handleCanvasPan(_:))); g.minimumNumberOfTouches = 2; g.maximumNumberOfTouches = 2; g.allowedTouchTypes = [NSNumber(value:UITouch.TouchType.direct.rawValue)]; g.cancelsTouchesInView = false; g.delegate = self; addGestureRecognizer(g)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); if bounds.size != lastBounds { lastBounds = bounds.size; fit() } }
    func fit() { guard bounds.width > 0,bounds.height > 0 else { return }; scale = min(bounds.width/768,bounds.height/1024)*0.9; angle = 0; page.center = CGPoint(x:bounds.midX,y:bounds.midY); apply(); previous = nil }
    private func apply() { page.transform = CGAffineTransform(rotationAngle:angle).scaledBy(x:scale,y:scale) }
    func configure(_ active:Int,_ visible:[Bool],_ opacity:Double,_ order:[Int],_ image:UIImage?,_ size:Double,_ multiply:Bool) {
        let views: [UIView] = [paint,vector,ink,photo]
        lastActive = active
        for i in order { let v = views[i]; page.bringSubviewToFront(v); v.isHidden = !visible[i]; v.alpha = alphas[i]; v.isUserInteractionEnabled = i == active && i != 3 }
        photo.image = image; paint.brushSize = Float(size); vector.layer.compositingFilter = multiply ? "multiplyBlendMode" : nil
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    @objc private func handleCanvasPan(_ g:UIPanGestureRecognizer) {
        guard g.state == .began || g.state == .changed, g.numberOfTouches == 2 else { previous = nil; return }
        let a = g.location(ofTouch:0,in:self), b = g.location(ofTouch:1,in:self)
        let mid = CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2), distance = hypot(b.x-a.x,b.y-a.y), direction = atan2(b.y-a.y,b.x-a.x)
        guard distance > 8 else { previous = nil; return }
        if let old = previous { let anchor = page.convert(old.0,from:self); scale = max(0.08,min(8,scale*distance/old.1)); let delta = direction-old.2; angle += atan2(sin(delta),cos(delta)); apply(); let projected = page.convert(anchor,to:self); page.center = CGPoint(x:page.center.x+mid.x-projected.x,y:page.center.y+mid.y-projected.y) }; previous = (mid,distance,direction)
    }
}
