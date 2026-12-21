import SwiftUI
import UIKit

// Editing takes place in a separate draft. Cancel never changes the document.
struct VectorHandleEditor:View {
    let original:DomainLayer
    let indices:[Int]
    let onApply:(Data)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var ink:VectorInkArtwork?
    @State private var svg:NativeSVGArtwork?
    @State private var object=0
    @State private var segment=0
    @State private var error=""
    init(layer:DomainLayer,indices:[Int],onApply:@escaping(Data)->Void){
        original=layer;self.indices=indices;self.onApply=onApply
        _ink=State(initialValue:layer.kind == .vectorInk ? try? VectorInkArtwork.decode(layer.payload):nil)
        _svg=State(initialValue:layer.kind == .vector ? layer.payload.flatMap{try? NativeSVGArtwork.decode($0)}:nil)
    }
    private var selected:Int?{indices.indices.contains(object) ? indices[object]:nil}
    private var count:Int{guard let i=selected else{return 0};if let ink{return max(0,ink.strokes[i].samples.count-1)};return svg?.shapes[i].commands.count ?? 0}
    private var points:[LassoPoint]{guard let i=selected else{return []};if let ink,segment<count{let c=ink.strokes[i].fittedCubic(at:segment);return [c.c1,c.c2]};if let svg,segment<count{let v=svg.shapes[i].commands[segment].values;return stride(from:0,to:v.count,by:2).map{LassoPoint(x:v[$0],y:v[$0+1])}};return []}
    private var drawing:CGPath?{guard let i=selected else{return nil};if let ink{return ink.strokes[i].outline};return svg?.shapes[i].path}
    @State private var viewport:CGRect? // freeze scale while dragging a handle
    private func update(_ p:LassoPoint,index:Int){guard let i=selected else{return};do{if ink != nil{try ink?.strokes[i].editHandle(segment:segment,second:index==1,point:p)}else{try svg?.shapes[i].editPoint(command:segment,pair:index,point:p)}}catch{self.error=error.localizedDescription}}
    var body:some View {NavigationStack{VStack(alignment:.leading,spacing:12){
        Text("Drag the control handles to adjust the curve. Original input samples remain stored for ink.").manuscriptNote(.caption)
        if indices.count>1{Stepper("Object \(object+1) of \(indices.count)",value:$object,in:0...max(0,indices.count-1)).onChange(of:object){_,_ in segment=0;viewport=nil}}
        if count>0 {Stepper("\(ink != nil ? "Curve":"Command") \(segment+1) of \(count)",value:$segment,in:0...max(0,count-1)).onChange(of:segment){_,_ in viewport=nil}}
        GeometryReader{geo in
            if let path=drawing,!path.isEmpty {
                let bounds=viewport ?? points.reduce(path.boundingBoxOfPath){$0.union(CGRect(x:$1.x,y:$1.y,width:1,height:1))}
                let scale=max(0.0001,min(max(1,geo.size.width-64)/max(1,bounds.width),max(1,geo.size.height-64)/max(1,bounds.height)))
                let tx=geo.size.width/2-bounds.midX*scale,ty=geo.size.height/2-bounds.midY*scale
                ZStack{ReleaseAppearance.tile
                    if ink != nil{Path(path).applying(CGAffineTransform(a:scale,b:0,c:0,d:scale,tx:tx,ty:ty)).fill(ReleaseAppearance.ink)}else{Path(path).applying(CGAffineTransform(a:scale,b:0,c:0,d:scale,tx:tx,ty:ty)).stroke(ReleaseAppearance.ink,lineWidth:1.5)}
                    ForEach(Array(points.indices),id:\.self){j in
                        let p=points[j]
                        Circle().fill(ReleaseAppearance.accent).overlay{Circle().stroke(.white,lineWidth:2)}.frame(width:15,height:15).frame(width:44,height:44).contentShape(Rectangle()).position(x:CGFloat(p.x)*scale+tx,y:CGFloat(p.y)*scale+ty).gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("handles")).onChanged{v in if viewport==nil{viewport=bounds};update(LassoPoint(x:Double((v.location.x-tx)/scale),y:Double((v.location.y-ty)/scale)),index:j)})
                    }
                }.coordinateSpace(name:"handles").clipShape(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.card))
            }else{Text("No editable path").frame(maxWidth:.infinity,maxHeight:.infinity)}
        }
        if points.isEmpty{Text("This command has no control handles.").manuscriptText(.caption)}
        if !error.isEmpty{Text(error).foregroundStyle(ReleaseAppearance.accent).manuscriptText(.caption)}
    }.padding(ReleaseAppearance.Spacing.inset).manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).grimoireSheetSurface().tint(ReleaseAppearance.accent).navigationTitle("Edit vector handles").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("Apply"){do{if let ink{let d=try JSONEncoder().encode(ink);_ = try VectorInkArtwork.decode(d);onApply(d)}else if let svg{let d=try JSONEncoder().encode(svg);_ = try NativeSVGArtwork.decode(d);onApply(d)};dismiss()}catch{self.error=error.localizedDescription}}.disabled(ink==nil && svg==nil)}}}}
}
