import SwiftUI
import UIKit
import PencilKit
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit

struct PersistSurface: UIViewRepresentable {
    var page:Page;var active:Int;var fit:Int;var onPaint:(UUID,[Dab])->Void;var onInk:(UUID,Data)->Void;var onVector:(UUID,CGPoint)->Void
    final class Coordinator:NSObject,PKCanvasViewDelegate { var owner:PersistSurface; var loading=false; var inkData=Data();init(_ o:PersistSurface){owner=o};func canvasViewDrawingDidChange(_ canvasView:PKCanvasView){let d=canvasView.drawing.dataRepresentation();if !loading && d != inkData {inkData=d;owner.onInk(owner.page.id,d)}} }
    func makeCoordinator()->Coordinator{Coordinator(self)}
    func makeUIView(context:Context)->CompositionSurface { let v=CompositionSurface();let c=context.coordinator;c.loading=true;v.paint.restore(page.dabs);v.vector.centerPoint=page.vector;v.vector.refresh();v.ink.drawing=(try? PKDrawing(data:page.ink)) ?? PKDrawing();c.inkData=v.ink.drawing.dataRepresentation();v.ink.delegate=c;c.loading=false;v.paint.changed={ [weak v,weak c] in if let v=v,let c=c {c.owner.onPaint(c.owner.page.id,v.paint.dabs)} };v.vector.changed={ [weak v,weak c] in if let v=v,let c=c {c.owner.onVector(c.owner.page.id,v.vector.centerPoint)} };return v }
    func updateUIView(_ v:CompositionSurface,context:Context){context.coordinator.owner=self;v.alphas=page.opacity.map{CGFloat($0)};v.configure(active,page.visible,page.opacity[active],page.order,page.image.flatMap{UIImage(data:$0)},page.size,page.multiply);if v.lastFit != fit {v.lastFit=fit;v.fit()} }
}
