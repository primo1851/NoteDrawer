import SwiftUI
import UIKit
import PencilKit
import PhotosUI

final class VectorView: UIView {
    var changed: (() -> Void)?
    private let shape = CAShapeLayer()
    private let imported = CALayer()
    private(set) var svgArtwork:NativeSVGArtwork?
    var centerPoint = CGPoint(x: 384,y: 480)
    override init(frame: CGRect) { super.init(frame: frame); backgroundColor = .clear; shape.fillColor = UIColor.systemTeal.withAlphaComponent(0.45).cgColor; shape.strokeColor = UIColor.systemTeal.cgColor; shape.lineWidth = 4; layer.addSublayer(shape); layer.addSublayer(imported); refresh() }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews(){super.layoutSubviews();imported.frame=bounds;for item in imported.sublayers ?? []{item.frame=bounds}}
    func restore(_ data:Data){
        svgArtwork=try? NativeSVGArtwork.decode(data)
        CATransaction.begin();CATransaction.setDisableActions(true)
        shape.isHidden=svgArtwork != nil || (!data.isEmpty && (try? JSONDecoder().decode(CGPoint.self,from:data)) == nil)
        imported.frame=bounds;imported.sublayers=svgArtwork?.shapes.map{let item=$0.displayLayer();item.frame=bounds;return item} ?? []
        centerPoint=(try? JSONDecoder().decode(CGPoint.self,from:data)) ?? CGPoint(x:384,y:480)
        refresh();CATransaction.commit()
    }
    func refresh() { shape.path = UIBezierPath(roundedRect: CGRect(x: centerPoint.x-100,y: centerPoint.y-70,width: 200,height: 140),cornerRadius: 18).cgPath }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches) }
    private func update(_ touches: Set<UITouch>) { if svgArtwork == nil, !shape.isHidden, let t = touches.first(where: {$0.type == .pencil}) { centerPoint = t.location(in: self); refresh(); changed?() } }
}
